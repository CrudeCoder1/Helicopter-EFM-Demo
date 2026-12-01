"""Verify one delivery ZIP containing runtime, native source and provenance."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import uuid
import zipfile

from assemble import safe_output, sha
from build import output_root
from native_bundle import CONTRACT, SOURCE, DLLS, read_json, safe_name, unique_object, unlinked_file, validate_source

SOURCE_PREFIX = 'Source/NativeAvionics/'
NATIVE_MANIFEST = 'Provenance/native-bundle.json'
DELIVERY_MANIFEST = 'Provenance/delivery.json'
INSTALL_NOTE = 'INSTALL.txt'
INSTALL_TEXT = (
    'AH-6L delivery package\n\n'
    'Close DCS and ModelViewer. Back up your existing AH-6L outside Mods.\n'
    'Copy ONLY the AH-6L directory into your active Saved Games/DCS/Mods/aircraft/.\n'
    'Do not install Source, Provenance or this file into Mods or official DCS folders.\n\n'
    'Source/NativeAvionics contains matching native source, build tools and licences.\n'
    'Provenance contains the original component manifest and delivery payload hashes.\n'
    'The component manifest describes the original producer bundle layout; its\n'
    'source archive has been expanded into Source/NativeAvionics in this delivery.\n'
    'Matching aircraft/FM source must also be available from the release source tag.\n'
    'Retain all included copyright, licence and attribution notices.\n\n'
    'Module/source READMEs belong to their frozen build snapshots; use this file\n'
    'for delivery layout/installation if older snapshot wording differs.\n'
)


def package(receipt_path, output):
    output = safe_output(output)
    if output.suffix.lower() != '.zip' or output.exists() or output.with_name(output.name+'.sha256').exists():
        raise ValueError('Choose a fresh .zip output path')
    spec = read_json(unlinked_file(receipt_path))
    if spec.get('schema') != 2 or spec.get('module') != 'AH-6L':
        raise ValueError('Unsupported assembly receipt')
    source = unlinked_file(Path(spec['corresponding_source']['path']))
    manifest = unlinked_file(Path(spec['native_bundle']['path']))
    if sha(source) != spec['corresponding_source']['sha256'] or sha(manifest) != spec['native_bundle']['manifest_sha256']:
        raise ValueError('Staged native source/manifest changed')
    native = read_json(manifest)
    if native.get('schema') != 1 or native.get('contract') != CONTRACT:
        raise ValueError('Unsupported native bundle contract; assemble a current bundle')
    if native['configuration'] != spec['configuration'] or native['sha256'][SOURCE] != sha(source):
        raise ValueError('Staged native provenance mismatch')
    if any(spec['sha256'].get('bin/'+n) != native['sha256']['bin/'+n] for n in DLLS):
        raise ValueError('Staged native binary mismatch')
    validate_source(source, native['provenance']['source_tree_sha256'])
    directory = Path(spec['directory'])
    from assemble import linked
    if any(linked(p) for p in (directory, *directory.parents)) or any(linked(p) for p in directory.rglob('*')):
        raise ValueError('Linked runtime refused')
    actual = {p.relative_to(directory).as_posix(): sha(p) for p in directory.rglob('*') if p.is_file()}
    if actual != spec['sha256']:
        raise ValueError('Assembled module changed; rebuild before packaging')
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_name(output.name+'.'+uuid.uuid4().hex+'.tmp')
    expected = {'AH-6L/'+name: pin for name, pin in actual.items()}
    manifest_bytes = manifest.read_bytes()
    expected[NATIVE_MANIFEST] = hashlib.sha256(manifest_bytes).hexdigest()
    if expected[NATIVE_MANIFEST] != spec['native_bundle']['manifest_sha256']:
        raise ValueError('Native manifest changed before packaging')
    install_bytes = INSTALL_TEXT.encode('utf-8')
    expected[INSTALL_NOTE] = hashlib.sha256(install_bytes).hexdigest()
    with zipfile.ZipFile(source) as inputs:
        source_manifest_bytes = inputs.read('source-manifest.json')
        source_files = json.loads(source_manifest_bytes, object_pairs_hook=unique_object)['sha256']
        source_pins = dict(source_files, **{'source-manifest.json': hashlib.sha256(source_manifest_bytes).hexdigest()})
        if set(inputs.namelist()) != set(source_pins):
            raise ValueError('Source archive changed before packaging')
        for name, pin in source_pins.items():
            expected[SOURCE_PREFIX+safe_name(name)] = pin
        with zipfile.ZipFile(temporary, 'x', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for name in sorted(actual):
                archive.write(directory/name, 'AH-6L/'+name)
            # Stream validated entries into the delivery ZIP, never extract to disk
            # or create a second/nested delivery archive.
            for name in sorted(source_pins):
                with inputs.open(name) as reader, archive.open(SOURCE_PREFIX+name, 'w') as writer:
                    shutil.copyfileobj(reader, writer)
            archive.writestr(NATIVE_MANIFEST, manifest_bytes)
            archive.writestr(INSTALL_NOTE, install_bytes)
            delivery = {'schema': 1, 'module': 'AH-6L', 'configuration': spec['configuration'],
                        'native_bundle_sha256': spec['native_bundle']['manifest_sha256'],
                        'native_source_archive_sha256': spec['corresponding_source']['sha256'],
                        'native_source_tree_sha256': native['provenance']['source_tree_sha256'],
                        'sha256': expected}
            data = (json.dumps(delivery, indent=2)+'\n').encode('utf-8')
            archive.writestr(DELIVERY_MANIFEST, data)
            expected[DELIVERY_MANIFEST] = hashlib.sha256(data).hexdigest()
    with zipfile.ZipFile(temporary) as archive:
        if set(archive.namelist()) != set(expected) or len(archive.namelist()) != len(expected):
            raise ValueError('ZIP membership mismatch')
        for name, pin in expected.items():
            with archive.open(name) as stream:
                if hashlib.file_digest(stream, 'sha256').hexdigest() != pin:
                    raise ValueError('ZIP payload mismatch: '+name)
    if {p.relative_to(directory).as_posix(): sha(p) for p in directory.rglob('*') if p.is_file()} != actual:
        raise ValueError('Runtime changed while packaging')
    if sha(source) != spec['corresponding_source']['sha256'] or sha(manifest) != spec['native_bundle']['manifest_sha256']:
        raise ValueError('Native source/manifest changed during packaging')
    temporary.rename(output)
    (output.with_name(output.name+'.sha256')).write_text(
        sha(output)+'  '+output.name+'\n', encoding='ascii', newline='\n')
    print('Verified single delivery ZIP (runtime, native source, provenance): '+str(output))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--configuration', choices=('Release', 'Debug'), default='Release')
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    package(output_root()/'native/stage'/args.configuration/'latest.json', args.output)
