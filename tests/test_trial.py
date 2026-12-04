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

    def remove_fixture(self):
        # Preserve the synthetic old fixture, rather than deleting a module tree.
        self.target.rename(self.scratch/'removed-module')

    def test_absent_module_requires_explicit_mode_and_fresh_dry_run_is_read_only(self):
        self.remove_fixture()
        with self.assertRaisesRegex(ValueError, 'Missing runtime'):
            self.deploy()
        report = trial.deploy(self.receipt, self.target, fresh_install=True)
        self.assertTrue(report['previous_installation_absent'])
        self.assertEqual(report['before_sha256'], {})
        self.assertEqual(set(report['changes']), set(self.spec['sha256']))
        self.assertFalse(report['retired'])
        self.assertFalse(self.target.exists())
        self.assertFalse((self.work/'trials').exists())
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_fresh_install_and_rollback_restore_absence_and_original_ownership(self):
        self.remove_fixture()
        report = self.deploy(fresh_install=True)
        self.assertEqual(report['installation_method'], 'fresh-directory-install')
        self.assertIsNone(report['backup'])
        self.assertEqual(trial.inventory(self.target), self.spec['sha256'])
        path = Path(report['trial'])
        trial.verify_trial(path)
        self.assertEqual((path.parent/'ownership-before.json').read_bytes(), self.ownership_before)
        self.assertFalse((path.parent/'previous').exists())
        self.assertFalse((path.parent/'approval.json').exists())
        with self.assertRaises(ValueError):
            trial.package_trial(path, self.work/'unapproved.zip')
        trial.rollback(path)
        self.assertFalse(self.target.exists())
        self.assertEqual(self.record.read_bytes(), self.ownership_before)
        self.assertEqual(trial.inventory(path.parent/'rejected-candidate'), self.spec['sha256'])

    def test_fresh_install_refuses_existing_empty_or_partial_targets(self):
        with self.assertRaisesRegex(ValueError, 'must be absent'):
            self.deploy(fresh_install=True)
        self.remove_fixture()
        self.target.mkdir()
        with self.assertRaisesRegex(ValueError, 'must be absent'):
            self.deploy(fresh_install=True)
        (self.target/'unknown.txt').write_text('Do not overwrite')
        with self.assertRaisesRegex(ValueError, 'must be absent'):
            self.deploy(fresh_install=True)
        self.assertEqual((self.target/'unknown.txt').read_text(), 'Do not overwrite')
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_fresh_install_requires_matching_ownership_and_existing_unlinked_parent(self):
        self.remove_fixture()
        self.record.rename(self.work/'ownership-saved.json')
        with self.assertRaises((ValueError, FileNotFoundError)):
            self.deploy(fresh_install=True)
        (self.work/'ownership-saved.json').rename(self.record)
        owner = json.loads(self.ownership_before)
        owner['target'] = str(self.target.parent/'OtherModule')
        trial.write_json(self.record, owner)
        with self.assertRaisesRegex(ValueError, 'Ownership target mismatch'):
            self.deploy(fresh_install=True)
        self.record.write_bytes(self.ownership_before)
        with patch.object(trial, 'linked', return_value=True), self.assertRaisesRegex(ValueError, 'Linked'):
            self.deploy(fresh_install=True)
        self.target.parent.rename(self.target.parent.with_name('aircraft-saved'))
        with self.assertRaisesRegex(ValueError, 'parent directory'):
            self.deploy(fresh_install=True)
        self.assertFalse(self.target.exists())

    def test_fresh_install_rejects_reconciliation_and_in_place(self):
        self.remove_fixture()
        for options in ({'in_place': True}, {'reconciled': {'entry.lua': 'f'*64}}):
            with self.assertRaisesRegex(ValueError, 'cannot use'):
                self.deploy(fresh_install=True, **options)
        self.assertFalse((self.work/'trials').exists())

    def test_fresh_install_target_appearing_during_staging_is_preserved(self):
        self.remove_fixture()
        copy = shutil.copytree
        def mutate(source, destination, *args, **kwargs):
            result = copy(source, destination, *args, **kwargs)
            if Path(destination).name == 'install-stage':
                self.target.mkdir()
                (self.target/'notes.txt').write_text('Concurrent user work')
            return result
        with patch.object(trial.shutil, 'copytree', side_effect=mutate):
            with self.assertRaisesRegex(ValueError, 'changed during preparation'):
                self.deploy(fresh_install=True)
        self.assertEqual((self.target/'notes.txt').read_text(), 'Concurrent user work')
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_fresh_install_rechecks_processes_and_target_immediately_before_rename(self):
        self.remove_fixture()
        calls = iter([[], [{'Name': 'DCS.exe'}]])
        with self.assertRaisesRegex(ValueError, 'Close DCS'):
            self.deploy(fresh_install=True, process_check=lambda: next(calls))
        count = 0
        def appear():
            nonlocal count
            count += 1
            if count == 2:
                self.target.mkdir()
                (self.target/'notes.txt').write_text('Concurrent user work')
            return []
        with self.assertRaisesRegex(ValueError, 'appeared during preparation'):
            self.deploy(fresh_install=True, process_check=appear)
        self.assertEqual((self.target/'notes.txt').read_text(), 'Concurrent user work')
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_fresh_install_stage_rename_failure_leaves_target_absent(self):
        self.remove_fixture()
        with patch.object(Path, 'rename', side_effect=OSError('synthetic rename failure')):
            with self.assertRaisesRegex(OSError, 'synthetic rename'):
                self.deploy(fresh_install=True)
        self.assertFalse(self.target.exists())
        self.assertEqual(self.record.read_bytes(), self.ownership_before)

    def test_fresh_install_ownership_or_receipt_failure_restores_absence(self):
        self.remove_fixture()
        write = trial.write_json
        for fail_record in (True, False):
            def fail(path, value):
                if (path == self.record if fail_record else path.name == 'trial.json'):
                    raise OSError('synthetic write failure')
                return write(path, value)
            with patch.object(trial, 'write_json', side_effect=fail):
                with self.assertRaisesRegex(OSError, 'synthetic write'):
                    self.deploy(fresh_install=True)
            self.assertFalse(self.target.exists())
            self.assertEqual(self.record.read_bytes(), self.ownership_before)
        failures = list((self.work/'trials').glob('*/failed-candidate'))
        self.assertEqual(len(failures), 2)
        for folder in failures:
            self.assertEqual(trial.inventory(folder), self.spec['sha256'])

    def test_fresh_rollback_ownership_failure_restores_installed_candidate(self):
        self.remove_fixture()
        report = self.deploy(fresh_install=True)
        record_before = self.record.read_bytes()
        replace = trial.os.replace
        def fail_once(source, destination):
            if Path(destination) == self.record:
                raise OSError('synthetic rollback ownership failure')
            return replace(source, destination)
        with patch.object(trial.os, 'replace', side_effect=fail_once):
            with self.assertRaisesRegex(OSError, 'rollback ownership'):
                trial.rollback(Path(report['trial']))
        self.assertEqual(trial.inventory(self.target), self.spec['sha256'])
        self.assertEqual(self.record.read_bytes(), record_before)
        trial.verify_trial(Path(report['trial']))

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
