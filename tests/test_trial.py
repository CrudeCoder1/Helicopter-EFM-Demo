"""Owned trial lifecycle in synthetic workdir folders, never real DCS profiles."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'Build'))
import assemble
import build
import trial
from bundle_fixture import make_bundle

PROCESS_QUERY = trial.running_simulators


class TrialChecks(unittest.TestCase):
    def setUp(self):
        scratch = build.output_root()/'tests'
        scratch.mkdir(parents=True, exist_ok=True)
        self.scratch = Path(tempfile.mkdtemp(prefix='trial_', dir=scratch))
        self.work = self.scratch/'artifacts'
        self.source = self.scratch/'source'
        (self.source/'Build').mkdir(parents=True)
        (self.source/'entry.lua').write_text('-- test runtime')
        (self.source/'Build/runtime.json').write_text('{"files": ["entry.lua"]}')
        self.target = self.scratch/'Saved Games/DCS/Mods/aircraft/AH-6L'
        self.target.mkdir(parents=True)
        self.patches = [patch.object(trial, 'output_root', return_value=self.work),
                        patch.object(trial, 'ROOT', self.source),
                        patch.object(trial, 'running_simulators', return_value=[])]
        for item in self.patches:
            item.start()
            self.addCleanup(item.stop)
        manifest, pin = make_bundle(self.work/'bundle')
        binaries = self.work/'binaries'
        binaries.mkdir()
        (binaries/'AH6L.dll').write_bytes(b'new FM fixture')
        with patch.object(assemble, 'ROOT', self.source):
            self.spec = assemble.assemble(binaries, self.work/'stage', manifest, pin)
        self.receipt = self.work/'stage/latest.json'
        (self.target/'entry.lua').write_bytes(b'old installed fixture')
        (self.target/'bin').mkdir()
        (self.target/'bin/AH6LTGP.dll').write_bytes(b'old native fixture')
        self.before = trial.inventory(self.target)
        self.record = trial.ownership_path(self.target)
        trial.write_json(self.record, {'schema': 1, 'module': 'AH-6L', 'target': str(self.target), 'sha256': self.before})
        self.ownership_before = self.record.read_bytes()

    def deploy(self, **kwargs):
        return trial.deploy(self.receipt, self.target, apply=True, **kwargs)

    def test_dry_run_changes_neither_installation_nor_ownership(self):
        report = trial.deploy(self.receipt, self.target)
        self.assertEqual(report['status'], 'dry-run')
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)
        self.assertFalse((self.work/'trials').exists())

    def test_complete_fresh_candidate_swap_preserves_previous_and_retires_old_names(self):
        report = self.deploy()
        self.assertEqual(report['status'], 'awaiting-user-flight-test')
        self.assertEqual(trial.inventory(self.target), self.spec['sha256'])
        self.assertEqual(trial.inventory(Path(report['backup'])), self.before)
        self.assertFalse((self.target/'bin/AH6LTGP.dll').exists())
        self.assertFalse((Path(report['trial']).parent/'approval.json').exists())

    def test_drift_and_unknown_files_block_apply(self):
        (self.target/'entry.lua').write_text('unreviewed edit')
        with self.assertRaisesRegex(ValueError, 'drift'):
            self.deploy()
        (self.target/'notes.txt').write_text('unowned')
        with self.assertRaisesRegex(ValueError, 'Unowned'):
            self.deploy()
        self.assertFalse((self.work/'trials').exists())

    def test_reconciliation_is_scoped_to_exact_reviewed_current_bytes(self):
        (self.target/'entry.lua').write_text('reviewed edit')
        pin = assemble.sha(self.target/'entry.lua')
        with self.assertRaisesRegex(ValueError, 'drift'):
            self.deploy(reconciled={'entry.lua': 'f'*64})
        report = self.deploy(reconciled={'entry.lua': pin})
        self.assertEqual(assemble.sha(Path(report['backup'])/'entry.lua'), pin)
        self.assertEqual((Path(report['trial']).parent/'ownership-before.json').read_bytes(), self.ownership_before)

    def test_simulator_running_or_starting_during_preparation_blocks_writes(self):
        with self.assertRaisesRegex(ValueError, 'Close DCS'):
            self.deploy(process_check=lambda: [{'Name': 'DCS.exe'}])
        calls = iter([[], [{'Name': 'ModelViewer2.exe'}]])
        with self.assertRaisesRegex(ValueError, 'Close DCS'):
            self.deploy(process_check=lambda: next(calls))
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_process_query_errors_fail_closed_including_powershell_nonterminating_errors(self):
        with patch.object(trial.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'query')) as query:
            with self.assertRaises(subprocess.CalledProcessError):
                PROCESS_QUERY()
            self.assertIn("$ErrorActionPreference='Stop'", query.call_args.args[0][-1])
            self.assertTrue(query.call_args.kwargs['check'])

    def test_installation_mutation_during_staging_is_detected(self):
        copy = shutil.copytree
        def mutate(source, target, *args, **kwargs):
            result = copy(source, target, *args, **kwargs)
            (self.target/'entry.lua').write_text('concurrent edit')
            return result
        with patch.object(trial.shutil, 'copytree', side_effect=mutate):
            with self.assertRaisesRegex(ValueError, 'changed during preparation'):
                self.deploy()
        self.assertEqual((self.target/'entry.lua').read_text(), 'concurrent edit')
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_failed_swap_restores_complete_previous_installation(self):
        rename = Path.rename
        def fail_stage(path, target):
            if path.name == 'install-stage':
                raise OSError('synthetic swap failure')
            return rename(path, target)
        with patch.object(Path, 'rename', fail_stage), self.assertRaisesRegex(OSError, 'synthetic'):
            self.deploy()
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_failed_ownership_write_restores_previous_installation_and_record(self):
        replace = trial.os.replace
        failed = False
        def fail_record(source, destination):
            nonlocal failed
            if Path(destination) == self.record and not failed:
                failed = True
                raise OSError('synthetic ownership failure')
            return replace(source, destination)
        with patch.object(trial.os, 'replace', side_effect=fail_record), self.assertRaisesRegex(OSError, 'ownership failure'):
            self.deploy()
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_manual_rollback_restores_installation_and_ownership_bytes(self):
        report = self.deploy()
        trial.rollback(Path(report['trial']))
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)
        self.assertEqual(trial.inventory(Path(report['trial']).parent/'rejected-candidate'), self.spec['sha256'])

    def test_explicit_in_place_install_and_rollback_need_no_directory_rename(self):
        with patch.object(Path, 'rename', side_effect=PermissionError('directory open')):
            report = self.deploy(in_place=True)
            self.assertEqual(report['installation_method'], 'verified-in-place')
            self.assertEqual(trial.inventory(self.target), self.spec['sha256'])
            self.assertEqual(trial.inventory(Path(report['backup'])), self.before)
            trial.rollback(Path(report['trial']))
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_partial_in_place_failure_restores_every_previous_byte(self):
        replace = trial.os.replace
        failed = False
        def fail(source, destination):
            nonlocal failed
            if Path(destination) == self.target/'bin/TGP.dll' and not failed:
                failed = True
                raise OSError('synthetic per-file replacement failure')
            return replace(source, destination)
        with patch.object(trial.os, 'replace', side_effect=fail), self.assertRaisesRegex(OSError, 'per-file'):
            self.deploy(in_place=True)
        self.assertEqual(trial.inventory(self.target), self.before)
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_missing_approval_blocks_zip_and_changed_installation_blocks_approval(self):
        report = self.deploy()
        path = Path(report['trial'])
        with self.assertRaises(ValueError):
            trial.package_trial(path, self.work/'release.zip')
        self.assertFalse((self.work/'release.zip').exists())
        with self.assertRaisesRegex(ValueError, 'Explicit user'):
            trial.approve(path, ' ')
        (self.target/'entry.lua').write_text('changed after test')
        with self.assertRaisesRegex(ValueError, 'Installed files changed'):
            trial.approve(path, 'Synthetic test report, not real flight acceptance')

    def test_explicit_approval_packages_exact_tested_candidate_in_one_zip(self):
        report = self.deploy()
        path = Path(report['trial'])
        trial.approve(path, 'Synthetic acceptance fixture only; no real DCS test')
        trial.package_trial(path, self.work/'release.zip')
        self.assertTrue((self.work/'release.zip').is_file())
        self.assertEqual({p.name for p in self.work.glob('release*')}, {'release.zip', 'release.zip.sha256'})
        with zipfile.ZipFile(self.work/'release.zip') as archive:
            self.assertIn('Source/NativeAvionics/LICENSE', archive.namelist())
            self.assertIn('Provenance/native-bundle.json', archive.namelist())
        with self.assertRaisesRegex(ValueError, 'already exists'):
            trial.approve(path, 'another report')
        (self.target/'entry.lua').write_text('changed since approval')
        with self.assertRaisesRegex(ValueError, 'Installed files changed'):
            trial.package_trial(path, self.work/'changed.zip')
        self.assertFalse((self.work/'changed.zip').exists())

    def test_unsafe_target_and_linked_paths_are_refused(self):
        for target in (self.scratch/'DCSWorld/Mods/aircraft/AH-6L',
                       self.scratch/'Saved Games/DCS/Mods/aircraft/OtherModule'):
            with self.assertRaises(ValueError):
                trial.target_path(target)
        with patch.object(trial, 'linked', return_value=True), self.assertRaisesRegex(ValueError, 'Linked'):
            trial.no_links(self.target)


if __name__ == '__main__':
    unittest.main()
