"""Assemble a fresh runtime folder from this checkout and locally built DLLs."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import stat
import uuid

ROOT = Path(__file__).resolve().parents[1]
BINARIES = ('AH6L.dll', 'AH6LTGP.dll', 'AH6LRadioOps.dll', 'AH6LStockADF.dll')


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


def assemble(binaries, output):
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
        if not path.is_file() or path.is_symlink():
            raise ValueError('Missing runtime source: '+name)
        files[name] = path
    for name in BINARIES:
        path = binaries/name
        if not path.is_file() or path.is_symlink():
            raise ValueError('Build the complete solution first; missing '+name)
        files['bin/'+name] = path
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
    receipt = {'schema': 1, 'module': 'AH-6L', 'directory': str(destination), 'sha256': hashes}
    (output/'latest.json').write_text(json.dumps(receipt, indent=2)+'\n')
    print('Assembled '+str(len(files))+' files: '+str(destination))
    return receipt


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binaries', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    assemble(args.binaries.resolve(), args.output)
