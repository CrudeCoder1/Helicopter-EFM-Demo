"""Validate the explicit native artifact contract; no simulator inspection/loading.

The caller pins native-bundle.json out of band. Hashes provide integrity and
selection, not a signature, legal clearance or native ABI acceptance.
"""
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import stat
import zipfile

from assemble import linked, sha

CONTRACT = 'dcs-native-avionics-v2'
DLLS = ('TGP.dll', 'RadioOps.dll', 'StockADF.dll')
SOURCE = 'native-corresponding-source.zip'
PAYLOAD = (*('bin/'+name for name in DLLS), SOURCE)
REQUIRED_SOURCE = {'LICENSE', 'README.md', 'development-workdir.json', 'NativeAvionics.sln',
                   'Build/build.py', 'Build/prepare_native.py', 'Build/native_profiles.json',
                   'Build/generate_projects.py', 'Build/Project.props',
                   'Source/TGP/camera_probe.cpp', 'Source/Radio/native_ops.cpp',
                   'Source/ADF/StockReceiverBridge.cpp', 'Source/Compatibility/NativeCompatibility.h',
                   'Source/TGP/TGP.vcxproj', 'Source/Radio/RadioOps.vcxproj', 'Source/ADF/StockADF.vcxproj',
                   'ThirdParty/DCS-Avionics/DCS/DCS.h', 'ThirdParty/DCS-Avionics/LICENSE'}
PIN = re.compile(r'[0-9a-f]{64}')


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('Duplicate JSON field: '+key)
        result[key] = value
    return result


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique_object)


def safe_name(name):
    if not isinstance(name, str) or not name or '\\' in name or ':' in name:
        raise ValueError('Unsafe artifact path')
    parts = name.split('/')
    if PurePosixPath(name).is_absolute() or any(
            p in ('', '.', '..') or p.endswith((' ', '.')) or
            any(ord(c) < 32 for c in p) or
            p.split('.')[0].upper() in ('CON', 'PRN', 'AUX', 'NUL',
                                      *('COM'+str(i) for i in range(1, 10)),
                                      *('LPT'+str(i) for i in range(1, 10)))
            for p in parts):
        raise ValueError('Unsafe artifact path')
    return name


def unlinked_file(path):
    path = Path(path).absolute()
    if any(linked(p) for p in (path, *path.parents)) or not path.is_file():
        raise ValueError('Missing or linked artifact: '+path.name)
    return path


def validate_source(path, expected_tree):
    """Read only; never extract untrusted archive paths."""
    with zipfile.ZipFile(path) as archive:
        members = archive.infolist()
        names = [safe_name(i.filename) for i in members]
        if len({n.casefold() for n in names}) != len(names):
            raise ValueError('Source archive path collision')
        if any(i.is_dir() or stat.S_ISLNK(i.external_attr >> 16) for i in members):
            raise ValueError('Source archive links/directories refused')
        if 'source-manifest.json' not in names:
            raise ValueError('Missing source manifest')
        spec = json.loads(archive.read('source-manifest.json'), object_pairs_hook=unique_object)
        files = spec.get('sha256', {})
        if spec.get('schema') != 1 or not isinstance(files, dict) or not files:
            raise ValueError('Invalid source manifest')
        if set(names) != set(files) | {'source-manifest.json'}:
            raise ValueError('Source archive membership mismatch')
        if not REQUIRED_SOURCE.issubset(files):
            raise ValueError('Incomplete corresponding-source selection')
        encoded = json.dumps(files, sort_keys=True, separators=(',', ':')).encode()
        if hashlib.sha256(encoded).hexdigest() != expected_tree:
            raise ValueError('Source provenance mismatch')
        for name, pin in files.items():
            safe_name(name)
            if not isinstance(pin, str) or not PIN.fullmatch(pin):
                raise ValueError('Invalid source hash')
            with archive.open(name) as stream:
                if hashlib.file_digest(stream, 'sha256').hexdigest() != pin:
                    raise ValueError('Source archive payload mismatch')


def validate_bundle(manifest, expected_sha256, configuration):
    manifest = unlinked_file(manifest)
    if not isinstance(expected_sha256, str) or not PIN.fullmatch(expected_sha256) or sha(manifest) != expected_sha256:
        raise ValueError('Native manifest hash mismatch; explicitly pin the selected bundle')
    spec = read_json(manifest)
    if spec.get('schema') != 1 or spec.get('contract') != CONTRACT:
        raise ValueError('Unsupported native bundle contract')
    if configuration not in ('Release', 'Debug') or spec.get('configuration') != configuration:
        raise ValueError('Native bundle configuration mismatch')
    if spec.get('native_acceptance') != 'pending':
        raise ValueError('This contract does not establish native acceptance')
    provenance = spec.get('provenance', {})
    if not isinstance(provenance.get('source_tree_sha256'), str) or not PIN.fullmatch(provenance['source_tree_sha256']):
        raise ValueError('Missing native source provenance')
    if not re.fullmatch(r'[0-9a-f]{40,64}', str(provenance.get('commit', ''))):
        raise ValueError('Missing native source commit')
    profiles = spec.get('compiled_profiles')
    if not isinstance(profiles, list) or not profiles or not all(isinstance(p, str) and p for p in profiles) or len(set(profiles)) != len(profiles):
        raise ValueError('Missing compiled profile identities')
    files = spec.get('sha256')
    if not isinstance(files, dict) or set(files) != set(PAYLOAD):
        raise ValueError('Native payload membership mismatch')
    paths = {}
    for name, pin in files.items():
        safe_name(name)
        if not isinstance(pin, str) or not PIN.fullmatch(pin):
            raise ValueError('Invalid artifact hash')
        path = unlinked_file(manifest.parent/name)
        if sha(path) != pin:
            raise ValueError('Native payload hash mismatch: '+name)
        paths[name] = path
    validate_source(paths[SOURCE], provenance['source_tree_sha256'])
    if sha(manifest) != expected_sha256:
        raise ValueError('Native manifest changed during verification')
    return spec, paths
