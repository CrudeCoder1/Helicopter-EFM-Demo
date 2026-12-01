"""Synthetic artifacts for contract tests; not executable or native acceptance."""
import hashlib
import json
import zipfile

import native_bundle as bundle


def make_bundle(directory, configuration='Release'):
    (directory/'bin').mkdir(parents=True)
    for name in bundle.DLLS:
        (directory/'bin'/name).write_bytes(b'synthetic external native fixture '+name.encode())
    data = {name: ('synthetic source fixture '+name).encode() for name in bundle.REQUIRED_SOURCE}
    files = {name: hashlib.sha256(value).hexdigest() for name, value in data.items()}
    tree = hashlib.sha256(json.dumps(files, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    with zipfile.ZipFile(directory/bundle.SOURCE, 'x') as archive:
        for name, value in data.items():
            archive.writestr(name, value)
        archive.writestr('source-manifest.json', json.dumps({'schema': 1, 'sha256': files}))
    manifest = directory/'native-bundle.json'
    spec = {'schema': 1, 'contract': bundle.CONTRACT, 'configuration': configuration,
            'native_acceptance': 'pending', 'provenance': {'commit': 'a'*40, 'dirty': True,
            'source_tree_sha256': tree}, 'compiled_profiles': ['synthetic-not-a-real-host'],
            'sha256': {name: bundle.sha(directory/name) for name in bundle.PAYLOAD}}
    manifest.write_text(json.dumps(spec), encoding='utf-8')
    return manifest, bundle.sha(manifest)
