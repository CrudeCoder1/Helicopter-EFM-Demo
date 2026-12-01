"""Generate local import metadata and exact-build ABI headers; never load DCS."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]


class PE:
    """Read the x64 PE export directory as data, without executing the image."""
    def __init__(self, path):
        self.path = Path(path)
        self.data = self.path.read_bytes()
        start = struct.unpack_from('<I', self.data, 0x3c)[0]
        if self.data[start:start+4] != b'PE\0\0':
            raise ValueError('Invalid PE image: '+self.path.name)
        machine, count = struct.unpack_from('<HH', self.data, start+4)
        optional_size = struct.unpack_from('<H', self.data, start+20)[0]
        optional = start+24
        if machine != 0x8664 or struct.unpack_from('<H', self.data, optional)[0] != 0x20b:
            raise ValueError('Expected an x64 PE image: '+self.path.name)
        export, export_size = struct.unpack_from('<II', self.data, optional+112)
        self.sections = []
        for i in range(count):
            offset = optional+optional_size+40*i
            virtual_size, address, size, raw = struct.unpack_from('<IIII', self.data, offset+8)
            flags = struct.unpack_from('<I', self.data, offset+36)[0]
            self.sections.append((address, max(virtual_size, size), raw, size, flags))
        self.exports = {}
        if export:
            base, _, count, functions, names, ordinals = struct.unpack_from('<IIIIII', self.data, self.offset(export)+16)
            for i in range(count):
                name = self.string(self.u32(names+4*i))
                index = struct.unpack_from('<H', self.data, self.offset(ordinals+2*i))[0]
                rva = self.u32(functions+4*index)
                flags = next(s[4] for s in self.sections if s[0] <= rva < s[0]+s[1])
                self.exports[name] = dict(rva=rva, ordinal=base+index,
                    data=not bool(flags & 0x20000000), forwarded=export <= rva < export+export_size)

    def offset(self, rva):
        for address, _, raw, size, _ in self.sections:
            if address <= rva < address+size:
                return raw+rva-address
        raise ValueError('PE address has no file data')

    def u32(self, rva):
        return struct.unpack_from('<I', self.data, self.offset(rva))[0]

    def string(self, rva):
        offset = self.offset(rva)
        return self.data[offset:self.data.index(b'\0', offset)].decode('ascii')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def prepare(dcs, output, librarian):
    spec = json.loads((ROOT/'Build/compatibility.json').read_text())
    radio = json.loads((ROOT/'Source/Radio/native_probe_pins.json').read_text())
    ops = json.loads((ROOT/'Source/Radio/native_ops_pins.json').read_text())
    adf = json.loads((ROOT/'Source/ADF/stock_pins.json').read_text())
    expected = dict(spec['tgp'], wRadio=adf['wRadio_sha256'])
    images = {}
    # Validate the complete reviewed host set before creating any output.
    for name, pin in expected.items():
        image = PE(dcs/'bin'/(name+'.dll'))
        if sha(image.data) != pin:
            raise ValueError('Unsupported DCS binary: '+name+'.dll; use the supported DCS build. Do not bypass this gate.')
        images[name] = image
    if expected['CockpitBase'] != radio['CockpitBase_sha256'] or expected['lua'] != radio['lua_sha256']:
        raise ValueError('Radio/TGP compatibility declarations disagree')
    output.mkdir(parents=True, exist_ok=True)

    def write(name, text):
        path = output/name
        path.parent.mkdir(parents=True, exist_ok=True)
        content = text.encode('utf-8')
        if not path.exists() or path.read_bytes() != content:
            path.write_bytes(content)

    def symbol(field, name, image, rva=None):
        entry = image.exports[name]
        if entry['forwarded'] or (rva is not None and entry['rva'] != int(rva, 0)):
            raise ValueError('Unreviewed native export: '+name)
        offset = image.offset(entry['rva'])
        prefix = ','.join(hex(b) for b in image.data[offset:offset+16])
        return 'inline constexpr probe_pins::Symbol '+field+'{'+json.dumps(name)+','+hex(entry['rva'])+', {'+prefix+'}};'

    header = ['#pragma once', '#include <cstdint>', 'namespace probe_pins {',
              'struct Symbol { const char* name; std::uint32_t rva; unsigned char prefix[16]; };',
              'inline constexpr char cockpit_sha256[]='+json.dumps(expected['CockpitBase'])+';',
              'inline constexpr char lua_sha256[]='+json.dumps(expected['lua'])+';']
    for field, (name, rva) in radio['functions'].items():
        header.append(symbol(field, name, images['CockpitBase'], rva).replace('probe_pins::Symbol', 'Symbol'))
    for field, (name, rva) in radio['vtables'].items():
        entry = images['CockpitBase'].exports[name]
        if entry['rva'] != int(rva, 0):
            raise ValueError('Unreviewed vtable: '+field)
        header.append('inline constexpr std::uint32_t '+field+'_vtable='+rva+';')
    write('NativeProbeBuild.h', '\n'.join(header+['}', '']))
    header = ['#pragma once', 'namespace ops_pins {']
    header += [symbol(field, name, images['CockpitBase']) for field, name in ops['symbols'].items()]
    write('NativeOpsBuild.h', '\n'.join(header+['}', '']))
    header = ['#pragma once', 'namespace adf_pins {',
              'inline constexpr char wradio_sha256[]='+json.dumps(expected['wRadio'])+';']
    for group in ('CockpitBase', 'wRadio'):
        header += [symbol(field, name, images[group], rva) for field, (name, rva) in adf[group].items()]
    write('StockADFBuild.h', '\n'.join(header+['}', '']))
    header = ['#pragma once', '#define AH6LCOCKPIT_MFD 1', '#define AH6LNATIVE_LASER 1']
    for macro in ('LOG', 'POSE_LOG', 'LASER_LOG', 'LOCK_LOG', 'DISPLAY_LOG', 'COMPASS_LOG'):
        header.append('#define PROBE_'+macro+' L"NUL"')
    for name, macro in (('CockpitBase', 'COCKPIT'), ('edCore', 'CORE'), ('lua', 'LUA'),
                        ('GraphicsVista', 'GRAPHICS'), ('World', 'WORLD'), ('WorldGeneral', 'WORLDGENERAL')):
        header.append('#define PROBE_'+macro+'_SHA256 '+json.dumps(expected[name]))
    write('ProbeBuild.h', '\n'.join(header)+'\n')
    sdk = (ROOT/'ThirdParty/DCS-Avionics/DCS/DCS.h').read_text()
    anchor = 'class avDevice :public ccContextRelatedObject, public avLuaRegistrable {\n\tpublic:\n'
    if sdk.count(anchor) != 1 or sdk.count('return T();') != 2:
        raise ValueError('Pinned SDK declaration changed')
    sdk = sdk.replace(anchor, anchor+'\t\t__declspec(dllimport) avDevice();\n')
    write('include/DCS/DCS.h', sdk.replace('return T();', 'throw "HeapVector index out of range";'))
    for name in spec['tgp']:
        image = images[name]
        definition = 'LIBRARY '+name+'.dll\nEXPORTS\n'+''.join(
            symbol_name+(' DATA' if entry['data'] and not entry['forwarded'] else '')+'\n'
            for symbol_name, entry in image.exports.items())
        write(name+'.def', definition)
        library = output/'DCS/libs'/(name+'.lib')
        library.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run([str(librarian), '/nologo', '/machine:x64', '/def:'+str(output/(name+'.def')),
                        '/out:'+str(library)], check=True, capture_output=True)
    write('host.json', json.dumps({'schema': 1, 'sha256': expected}, indent=2)+'\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dcs', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--librarian', required=True, type=Path)
    args = parser.parse_args()
    try:
        prepare(args.dcs.resolve(), args.output.resolve(), args.librarian.resolve())
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        parser.exit(2, 'Native SDK preparation failed: '+str(error)+'\n')
