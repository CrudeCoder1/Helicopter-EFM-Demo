"""Fail-closed artifact-consumer checks; no native/DCS execution."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'Build'))
import assemble
import build
import native_bundle as bundle
import package
from bundle_fixture import make_bundle


class BundleChecks(unittest.TestCase):
    def scratch(self):
        directory = build.output_root()/'tests'
        directory.mkdir(parents=True, exist_ok=True)
        return Path(tempfile.mkdtemp(prefix='bundle_', dir=directory))

    def mutate(self, manifest, change):
        spec = bundle.read_json(manifest)
        change(spec)
        manifest.write_text(json.dumps(spec), encoding='utf-8')
        return bundle.sha(manifest)

    def test_valid_bundle_and_explicit_pin(self):
        manifest, pin = make_bundle(self.scratch()/'bundle')
        spec, files = bundle.validate_bundle(manifest, pin, 'Release')
        self.assertEqual(set(files), set(bundle.PAYLOAD))
        self.assertEqual(spec['native_acceptance'], 'pending')
        for wrong in (None, '0'*64, pin.upper(), ''):
            with self.assertRaises(ValueError):
                bundle.validate_bundle(manifest, wrong, 'Release')

    def test_contract_and_payload_names_are_aircraft_neutral(self):
        self.assertEqual(bundle.CONTRACT, 'dcs-native-avionics-v2')
        self.assertEqual(set(bundle.DLLS), {'RadioOps.dll', 'StockADF.dll', 'TGP.dll'})

    def test_legacy_contract_and_prefixed_payloads_are_refused(self):
        manifest, _ = make_bundle(self.scratch()/'bundle')
        pin = self.mutate(manifest, lambda s: s.update({'contract': 'ah6l-native-v1'}))
        with self.assertRaisesRegex(ValueError, 'contract'):
            bundle.validate_bundle(manifest, pin, 'Release')
        for name in bundle.DLLS:
            manifest, _ = make_bundle(self.scratch()/'bundle')
            def legacy(spec):
                spec['sha256']['bin/AH6L'+name] = spec['sha256'].pop('bin/'+name)
            pin = self.mutate(manifest, legacy)
            with self.assertRaisesRegex(ValueError, 'membership'):
                bundle.validate_bundle(manifest, pin, 'Release')

    def test_packaging_refuses_a_legacy_contract_even_with_matching_manifest_hash(self):
        scratch = self.scratch()
        manifest, pin = make_bundle(scratch/'bundle')
        source = scratch/'source'
        (source/'Build').mkdir(parents=True)
        (source/'Build/runtime.json').write_text('{"files": []}')
        binaries = scratch/'bin'
        binaries.mkdir()
        (binaries/'AH6L.dll').write_bytes(b'FM fixture')
        with patch.object(assemble, 'ROOT', source):
            receipt = assemble.assemble(binaries, scratch/'stage', manifest, pin)
        staged = Path(receipt['native_bundle']['path'])
        receipt['native_bundle']['manifest_sha256'] = self.mutate(
            staged, lambda s: s.update({'contract': 'ah6l-native-v1'}))
        (scratch/'stage/latest.json').write_text(json.dumps(receipt))
        with self.assertRaisesRegex(ValueError, 'contract'):
            package.package(scratch/'stage/latest.json', scratch/'refused.zip')
        self.assertFalse((scratch/'refused.zip').exists())

    def test_wrong_contract_schema_configuration_profiles_or_acceptance(self):
        for key, value in (('schema', 2), ('contract', 'other'), ('configuration', 'Debug'),
                           ('compiled_profiles', []), ('compiled_profiles', [{}]),
                           ('native_acceptance', 'accepted'), ('provenance', {})):
            manifest, _ = make_bundle(self.scratch()/'bundle')
            pin = self.mutate(manifest, lambda s: s.update({key: value}))
            with self.assertRaises(ValueError, msg=key):
                bundle.validate_bundle(manifest, pin, 'Release')

    def test_missing_changed_dll_and_corresponding_source(self):
        for name in bundle.PAYLOAD:
            for operation in ('change', 'remove'):
                manifest, pin = make_bundle(self.scratch()/'bundle')
                target = manifest.parent/name
                if operation == 'change':
                    target.write_bytes(b'changed fixture')
                else:
                    target.unlink()
                with self.assertRaises(ValueError):
                    bundle.validate_bundle(manifest, pin, 'Release')

    def test_extra_missing_and_unsafe_payload_members_are_refused(self):
        for name in ('../escape.dll', 'bin/../escape.dll', 'C:/escape.dll', 'bin\\extra.dll',
                     'bin/TGP.DLL', '/absolute', 'bin/extra.dll'):
            manifest, _ = make_bundle(self.scratch()/'bundle')
            pin = self.mutate(manifest, lambda s: s['sha256'].update({name: 'a'*64}))
            with self.assertRaises(ValueError):
                bundle.validate_bundle(manifest, pin, 'Release')
        manifest, _ = make_bundle(self.scratch()/'bundle')
        pin = self.mutate(manifest, lambda s: s['sha256'].pop(bundle.SOURCE))
        with self.assertRaises(ValueError):
            bundle.validate_bundle(manifest, pin, 'Release')

    def test_unsafe_and_colliding_source_zip_members_are_refused(self):
        for name in ('../escape', '/absolute', 'C:/escape', 'file:stream', 'folder\\file',
                     'folder//file', 'folder/./file', 'folder/NUL.txt', 'folder/file.', 'license'):
            manifest, _ = make_bundle(self.scratch()/'bundle')
            with zipfile.ZipFile(manifest.parent/bundle.SOURCE, 'a') as archive:
                archive.writestr(name, b'unexpected fixture')
            pin = self.mutate(manifest, lambda s: s['sha256'].update(
                {bundle.SOURCE: bundle.sha(manifest.parent/bundle.SOURCE)}))
            with self.assertRaises(ValueError, msg=name):
                bundle.validate_bundle(manifest, pin, 'Release')

    def test_duplicate_json_keys_and_changed_source_provenance(self):
        manifest, pin = make_bundle(self.scratch()/'bundle')
        manifest.write_text('{"schema":1,"schema":1}', encoding='utf-8')
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            bundle.validate_bundle(manifest, bundle.sha(manifest), 'Release')
        manifest, _ = make_bundle(self.scratch()/'bundle')
        pin = self.mutate(manifest, lambda s: s['provenance'].update({'source_tree_sha256': 'f'*64}))
        with self.assertRaisesRegex(ValueError, 'provenance'):
            bundle.validate_bundle(manifest, pin, 'Release')

    def test_linked_input_refused_before_reading(self):
        manifest, pin = make_bundle(self.scratch()/'bundle')
        with patch.object(bundle, 'linked', return_value=True):
            with self.assertRaisesRegex(ValueError, 'linked'):
                bundle.validate_bundle(manifest, pin, 'Release')

    def test_bundle_refusal_does_not_stage_output(self):
        scratch = self.scratch()
        manifest, pin = make_bundle(scratch/'bundle', 'Debug')
        with self.assertRaises(ValueError):
            assemble.assemble(scratch/'binaries', scratch/'no-stage', manifest, pin, 'Release')
        self.assertFalse((scratch/'no-stage').exists())

    def test_runtime_case_collision_refused(self):
        scratch = self.scratch()
        manifest, pin = make_bundle(scratch/'bundle')
        source = scratch/'source'
        (source/'Build').mkdir(parents=True)
        (source/'entry.lua').write_bytes(b'fixture')
        (source/'Build/runtime.json').write_text(json.dumps({'files': ['entry.lua', 'ENTRY.lua']}))
        with patch.object(assemble, 'ROOT', source), self.assertRaisesRegex(ValueError, 'collision'):
            assemble.assemble(scratch/'bin', scratch/'stage', manifest, pin)

    def test_packaging_requires_unchanged_native_source_companion(self):
        scratch = self.scratch()
        manifest, pin = make_bundle(scratch/'bundle')
        source = scratch/'source'
        (source/'Build').mkdir(parents=True)
        (source/'Build/runtime.json').write_text('{"files": []}')
        binaries = scratch/'bin'
        binaries.mkdir()
        (binaries/'AH6L.dll').write_bytes(b'FM fixture')
        with patch.object(assemble, 'ROOT', source):
            receipt = assemble.assemble(binaries, scratch/'stage', manifest, pin)
        Path(receipt['corresponding_source']['path']).write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'source/manifest changed'):
            package.package(scratch/'stage/latest.json', scratch/'refused.zip')
        self.assertFalse((scratch/'refused.zip').exists())


if __name__ == '__main__':
    unittest.main()
