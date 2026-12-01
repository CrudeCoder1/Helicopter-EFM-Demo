"""Assemble a fresh runtime folder from this checkout and locally built DLLs."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import stat
import uuid

ROOT = Path(__file__).resolve().parents[1]
BINARIES = ('AH6L.dll', 'TGP.dll', 'RadioOps.dll', 'StockADF.dll')


def sha(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def safe_output(path):
    path = path.absolute()
    for parent in (path, *path.parents):
        if linked(parent):
            raise ValueError('Linked output refused')
    path = path.resolve()
    if path.is_relative_to(ROOT) or ROOT.is_relative_to(path):
        raise ValueError('Output must be outside the source tree')
    if any(p.lower() in ('mods', 'saved games', 'dcsworld', 'dcs world') for p in path.parts):
        raise ValueError('Build tools never write into DCS installations or profiles')
    for parent in (path, *path.parents):
        if linked(parent):
            raise ValueError('Linked output refused')
    return path


def linked(path):
    """Reject Windows reparse points as well as symlinks, including on Python 3.11."""
    try:
        info = path.lstat()
    except FileNotFoundError:
        return False
    return stat.S_ISLNK(info.st_mode) or bool(getattr(info, 'st_file_attributes', 0) & 0x400)


def assemble(binaries, output, native_bundle, native_bundle_sha256, configuration='Release'):
    from native_bundle import validate_bundle, SOURCE, DLLS
    native_spec, native_paths = validate_bundle(native_bundle, native_bundle_sha256, configuration)
    output = safe_output(output)
    spec = json.loads((ROOT/'Build/runtime.json').read_text())
    files = {}
    for name in spec['files']:
        relative = Path(name)
        if relative.is_absolute() or '..' in relative.parts or '\\' in name or ':' in name:
            raise ValueError('Unsafe runtime path')
        if any(p.lower() in ('build', 'source', 'assets', 'tests', '.git', 'thirdparty') for p in relative.parts):
            raise ValueError('Development file selected for runtime: '+name)
        path = ROOT/relative
        if not path.is_file() or any(linked(p) for p in (path, *path.parents)):
            raise ValueError('Missing runtime source: '+name)
        if name.casefold() in {n.casefold() for n in files}:
            raise ValueError('Runtime path collision')
        files[name] = path
    from native_bundle import unlinked_file
    for name in BINARIES:
        relative = 'bin/'+name
        if relative.casefold() in {n.casefold() for n in files}:
            raise ValueError('Runtime binary collision')
        files[relative] = native_paths[relative] if name in DLLS else unlinked_file(binaries/name)
    hashes = {name: sha(path) for name, path in files.items()}
    destination = output/uuid.uuid4().hex/'AH-6L'
    for name, path in files.items():
        target = destination/name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, target)
        if sha(target) != hashes[name]:
            raise ValueError('Staged runtime mismatch: '+name)
    if {name: sha(path) for name, path in files.items()} != hashes:
        raise ValueError('Source changed while staging')
    source = destination.parent/SOURCE
    shutil.copy2(native_paths[SOURCE], source)
    if sha(source) != native_spec['sha256'][SOURCE]:
        raise ValueError('Staged corresponding source mismatch')
    staged_manifest = destination.parent/'native-bundle.json'
    shutil.copy2(native_bundle, staged_manifest)
    if sha(staged_manifest) != native_bundle_sha256:
        raise ValueError('Staged native manifest mismatch')
    validate_bundle(native_bundle, native_bundle_sha256, configuration)
    receipt = {'schema': 2, 'module': 'AH-6L', 'configuration': configuration,
        'directory': str(destination), 'sha256': hashes,
        'native_bundle': {'manifest_sha256': native_bundle_sha256, 'path': str(staged_manifest)},
        'corresponding_source': {'path': str(source), 'sha256': native_spec['sha256'][SOURCE]}}
    (output/'latest.json').write_text(json.dumps(receipt, indent=2)+'\n')
    print('Assembled '+str(len(files))+' files: '+str(destination))
    return receipt


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binaries', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--native-bundle', required=True, type=Path)
    parser.add_argument('--native-bundle-sha256', required=True)
    parser.add_argument('--configuration', choices=('Release', 'Debug'), default='Release')
    args = parser.parse_args()
    assemble(args.binaries.absolute(), args.output, args.native_bundle, args.native_bundle_sha256, args.configuration)
