"""Verify and ZIP a locally assembled module. Never install or upload."""
import argparse
import hashlib
import json
from pathlib import Path
import uuid
import zipfile

from assemble import safe_output, sha
from build import output_root


def package(receipt_path, output):
    output = safe_output(output)
    if output.suffix.lower() != '.zip' or output.exists():
        raise ValueError('Choose a fresh .zip output path')
    spec = json.loads(receipt_path.read_text())
    directory = Path(spec['directory'])
    actual = {p.relative_to(directory).as_posix(): sha(p) for p in directory.rglob('*') if p.is_file()}
    if actual != spec['sha256']:
        raise ValueError('Assembled module changed; rebuild before packaging')
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_name(output.name+'.'+uuid.uuid4().hex+'.tmp')
    with zipfile.ZipFile(temporary, 'x', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for name in sorted(actual):
            archive.write(directory/name, 'AH-6L/'+name)
    with zipfile.ZipFile(temporary) as archive:
        if set(archive.namelist()) != {'AH-6L/'+name for name in actual}:
            raise ValueError('ZIP membership mismatch')
        for name, pin in actual.items():
            with archive.open('AH-6L/'+name) as stream:
                if hashlib.file_digest(stream, 'sha256').hexdigest() != pin:
                    raise ValueError('ZIP payload mismatch: '+name)
    if {p.relative_to(directory).as_posix(): sha(p) for p in directory.rglob('*') if p.is_file()} != actual:
        raise ValueError('Runtime changed while packaging')
    temporary.rename(output)
    (output.with_name(output.name+'.sha256')).write_text(
        sha(output)+'  '+output.name+'\n', encoding='ascii', newline='\n')
    print('Verified runtime ZIP: '+str(output))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--configuration', choices=('Release', 'Debug'), default='Release')
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    package(output_root()/'native/stage'/args.configuration/'latest.json', args.output)
