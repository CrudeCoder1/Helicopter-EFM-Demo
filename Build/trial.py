"""Explicit owned-module deployment, human acceptance and tested-byte packaging.

Build/assemble never deploy automatically. All receipts/backups stay in the
configured external workdir. This tool never launches/stops DCS or edits settings.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import uuid

from assemble import BINARIES, ROOT, linked, safe_output, sha
from build import output_root
from native_bundle import CONTRACT, DLLS, SOURCE, read_json, safe_name, unlinked_file, validate_source


def require(value, message):
    if not value:
        raise ValueError(message)


def no_links(path):
    path = Path(path).absolute()
    require(not any(linked(p) for p in (path, *path.parents)), 'Linked/junction path refused')
    return path


def artifact(path):
    path = safe_output(Path(path))
    require(path.is_relative_to(output_root()), 'Trial artifacts must stay under the configured build workdir')
    return path


def target_path(path):
    path = no_links(path)
    require(path.name == 'AH-6L' and path.parent.name.lower() == 'aircraft'
            and path.parents[1].name.lower() == 'mods'
            and any(p.name.lower() == 'saved games' for p in path.parents),
            'Only an explicit Saved Games Mods/aircraft/AH-6L target is allowed')
    require(not path.is_relative_to(ROOT) and not ROOT.is_relative_to(path), 'Source/target overlap refused')
    return path


def ownership_path(target):
    key = hashlib.sha256(os.path.normcase(str(target.resolve())).encode()).hexdigest()
    return artifact(output_root()/'deployments'/('AH-6L-'+key+'.json'))


def inventory(folder):
    folder = no_links(folder)
    require(folder.is_dir(), 'Missing runtime directory: '+str(folder))
    files, folded, pending = {}, set(), [folder]
    while pending:
        for path in pending.pop().iterdir():
            no_links(path)
            name = safe_name(path.relative_to(folder).as_posix())
            require(name.casefold() not in folded, 'Case-insensitive runtime path collision')
            folded.add(name.casefold())
            mode = path.lstat().st_mode
            if stat.S_ISDIR(mode):
                pending.append(path)
            else:
                require(stat.S_ISREG(mode), 'Non-regular runtime file refused')
                files[name] = sha(path)
    return files


def write_json(path, spec):
    path = artifact(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(path.name+'.'+uuid.uuid4().hex+'.tmp')
    with temp.open('x', encoding='utf-8') as stream:
        stream.write(json.dumps(spec, indent=2)+'\n')
    os.replace(temp, path)


def running_simulators():
    command = "$ErrorActionPreference='Stop'; Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(DCS(?:_.*)?|ModelViewer.*)\\.exe$' } | Select-Object ProcessId,Name | ConvertTo-Json"
    result = subprocess.run(['powershell', '-NoProfile', '-Command', command],
                            check=True, capture_output=True, text=True)
    return json.loads(result.stdout) if result.stdout.strip() else []


def closed(process_check=None):
    require(not (process_check or running_simulators)(), 'Close DCS and ModelViewer first; no processes will be stopped')


def candidate(receipt_path):
    receipt_path = artifact(receipt_path)
    spec = read_json(unlinked_file(receipt_path))
    require(spec.get('schema') == 2 and spec.get('module') == 'AH-6L', 'Unsupported assembly receipt')
    directory = artifact(Path(spec['directory']))
    expected = set(json.loads((ROOT/'Build/runtime.json').read_text())['files']) | {'bin/'+n for n in BINARIES}
    require(set(spec['sha256']) == expected, 'Candidate must contain exactly the selected runtime and four DLLs')
    require(inventory(directory) == spec['sha256'], 'Candidate changed; rebuild and retest')
    manifest = artifact(Path(spec['native_bundle']['path']))
    source = artifact(Path(spec['corresponding_source']['path']))
    require(sha(unlinked_file(manifest)) == spec['native_bundle']['manifest_sha256'], 'Candidate native manifest changed')
    require(sha(unlinked_file(source)) == spec['corresponding_source']['sha256'], 'Candidate native source changed')
    native = read_json(manifest)
    require(native.get('schema') == 1 and native.get('contract') == CONTRACT
            and native.get('configuration') == spec['configuration']
            and native.get('native_acceptance') == 'pending', 'Unsupported candidate native metadata')
    require(set(native['sha256']) == {'bin/'+n for n in DLLS} | {SOURCE}, 'Unexpected native payload')
    require(all(native['sha256']['bin/'+n] == spec['sha256']['bin/'+n] for n in DLLS)
            and native['sha256'][SOURCE] == sha(source), 'Candidate native provenance mismatch')
    validate_source(source, native['provenance']['source_tree_sha256'])
    return spec


def install_files(stage, target, hashes, retired):
    """Replace exact selected files from verified external staging; no broad delete."""
    for name, pin in sorted(hashes.items()):
        safe_name(name)
        source, destination = no_links(stage/name), no_links(target/name)
        require(sha(source) == pin, 'Staged file changed during installation')
        destination.parent.mkdir(parents=True, exist_ok=True)
        os.replace(source, destination)
        require(sha(destination) == pin, 'Installed file hash mismatch')
    for name, pin in sorted(retired.items()):
        safe_name(name)
        old = no_links(target/name)
        require(sha(old) == pin, 'Retired file changed during installation')
        old.unlink()  # Exact owned/verified file retained in full rollback.
    require(inventory(target) == hashes, 'Installed candidate mismatch')


def restore_files(source, target, hashes, allowed_names, stage):
    require(inventory(source) == hashes, 'Recovery source changed')
    live = inventory(target)
    require(set(live) <= set(hashes) | set(allowed_names), 'Unknown files appeared; manual recovery required')
    shutil.copytree(source, stage)
    require(inventory(stage) == hashes, 'Recovery staging mismatch')
    install_files(stage, target, hashes, {n: live[n] for n in set(live)-set(hashes)})


def deploy(receipt_path, target, apply=False, reconciled=None, process_check=None, in_place=False, fresh_install=False):
    """Fresh directory swap of a fully owned installation; dry-run by default.

    A reconciliation authorizes only an exact reviewed current hash at one path.
    It does not change the historical ownership receipt or authorize other drift.
    Explicit fresh_install accepts only an absent, previously owned target; its
    rollback state is absence, not the deleted files in the old ownership record.
    """
    closed(process_check)
    receipt_path = artifact(receipt_path)
    receipt_pin = sha(unlinked_file(receipt_path))
    spec = candidate(receipt_path)
    target = target_path(target)
    record = ownership_path(target)
    previous_bytes = unlinked_file(record).read_bytes()
    previous = read_json(record)
    require(previous.get('module') == 'AH-6L' and previous.get('schema') in (1, 2)
            and no_links(Path(previous['target'])).resolve() == target.resolve(), 'Ownership target mismatch')
    require(not fresh_install or (not in_place and not reconciled), 'Fresh install cannot use in-place or reconciliation')
    if fresh_install:
        require(not target.exists(), 'Fresh-install target must be absent, not even an empty directory')
        require(target.parent.is_dir(), 'Fresh-install parent directory must already exist')
        actual = {}
    else:
        actual = inventory(target)
        require(set(actual) == set(previous['sha256']), 'Unowned/missing installation files; reconcile explicitly before deployment')
    reconciled = dict(reconciled or {})
    drift = {n: h for n, h in actual.items() if h != previous['sha256'][n]}
    require(reconciled == drift, 'Installed ownership drift; supply only exact reviewed --reconcile-current path=sha256 entries')
    for name in actual:
        safe_name(name)
    report = {'schema': 1, 'module': 'AH-6L', 'target': str(target),
              'assembly_receipt': str(receipt_path), 'assembly_receipt_sha256': receipt_pin,
              'before_sha256': actual, 'sha256': spec['sha256'], 'reconciled_current': reconciled,
              'changes': sorted(n for n, h in spec['sha256'].items() if actual.get(n) != h),
              'retired': sorted(set(actual)-set(spec['sha256'])),
              'status': 'dry-run', 'native_acceptance': 'pending',
              'previous_installation_absent': fresh_install}
    if not apply:
        return report
    tag = datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S')+'_'+uuid.uuid4().hex[:8]
    run = artifact(output_root()/'trials'/tag)
    run.mkdir(parents=True)
    stage, backup = run/'install-stage', run/'previous'
    require(target.drive.lower() == run.drive.lower(), 'Directory-swap trial requires target and workdir on the same volume')
    (run/'ownership-before.json').write_bytes(previous_bytes)
    require((run/'ownership-before.json').read_bytes() == previous_bytes, 'Ownership rollback copy mismatch')
    write_json(run/'plan.json', report)
    shutil.copytree(Path(spec['directory']), stage)
    require(inventory(stage) == spec['sha256'], 'Trial install-stage mismatch')
    require(candidate(receipt_path) == spec and sha(receipt_path) == receipt_pin, 'Candidate changed during preparation')
    unchanged = not no_links(target).exists() if fresh_install else inventory(target) == actual
    require(unchanged and record.read_bytes() == previous_bytes, 'Installation/ownership changed during preparation')
    closed(process_check)
    moved_old, moved_new, wrote_files = False, False, False
    try:
        if fresh_install:
            require(not no_links(target).exists(), 'Fresh-install target appeared during preparation')
            require(record.read_bytes() == previous_bytes, 'Ownership changed during fresh-install preparation')
            stage.rename(target)  # Atomic same-volume install; never merge with an existing directory.
            moved_new = True
        elif in_place:
            # Explicit alternative when Windows keeps the module directory open.
            shutil.copytree(target, backup)
            require(inventory(backup) == actual, 'Rollback snapshot mismatch')
            require(inventory(target) == actual and record.read_bytes() == previous_bytes, 'Installation changed during backup')
            closed(process_check)
            wrote_files = True
            install_files(stage, target, spec['sha256'], {n: actual[n] for n in set(actual)-set(spec['sha256'])})
        else:
            target.rename(backup)  # Complete owned module only, not its parent/profile.
            moved_old = True
            require(inventory(backup) == actual, 'Rollback snapshot mismatch')
            closed(process_check)
            stage.rename(target)
            moved_new = True
        require(inventory(target) == spec['sha256'], 'Installed candidate mismatch')
        report.update({'status': 'awaiting-user-flight-test', 'trial': str(run/'trial.json'),
                       'backup': None if fresh_install else str(backup), 'ownership_record': str(record),
                       'ownership_before_sha256': sha(run/'ownership-before.json'),
                       'installation_method': 'fresh-directory-install' if fresh_install else
                           'verified-in-place' if in_place else 'directory-swap'})
        state = {'schema': 2, 'module': 'AH-6L', 'version': 'test-candidate-'+tag,
                 'target': str(target), 'sha256': spec['sha256'], 'deployed_utc': tag,
                 'backup': report['backup'], 'trial': str(run/'trial.json'), 'native_acceptance': 'pending'}
        write_json(record, state)
        report['ownership_sha256'] = sha(record)
        write_json(run/'trial.json', report)
    except BaseException:
        # Preserve both candidates; never recursively delete a simulator folder.
        if wrote_files and inventory(target) != actual:
            restore_files(backup, target, actual, spec['sha256'], run/'failure-restore-stage')
        if moved_new:
            require(inventory(target) == spec['sha256'], 'Candidate changed during failure; manual recovery required')
            target.rename(run/'failed-candidate')
        if moved_old:
            require(not target.exists(), 'Target appeared during failure; manual recovery required')
            backup.rename(target)
            require(inventory(target) == actual, 'Rollback restoration mismatch')
        if record.read_bytes() != previous_bytes:
            temp = run/'ownership-restore.tmp'
            temp.write_bytes(previous_bytes)
            os.replace(temp, record)
        write_json(run/'failure.json', {'status': 'rolled-back', 'target': str(target)})
        raise
    return report


def verify_trial(path):
    path = artifact(path)
    spec = read_json(unlinked_file(path))
    require(spec.get('schema') == 1 and spec.get('module') == 'AH-6L'
            and spec.get('status') == 'awaiting-user-flight-test', 'Unsupported trial receipt')
    receipt = artifact(Path(spec['assembly_receipt']))
    require(sha(receipt) == spec['assembly_receipt_sha256'], 'Assembly receipt changed; retest')
    require(candidate(receipt)['sha256'] == spec['sha256'], 'Trial candidate changed; retest')
    target = target_path(Path(spec['target']))
    record = ownership_path(target)
    require(sha(unlinked_file(record)) == spec['ownership_sha256'], 'A different candidate is installed; retest')
    require(inventory(target) == spec['sha256'], 'Installed files changed; rebuild/retest before approval or delivery')
    return spec


def approve(trial_path, note, process_check=None):
    closed(process_check)
    require(isinstance(note, str) and note.strip(), 'Explicit user flight-test notes are required')
    spec = verify_trial(trial_path)
    path = artifact(Path(trial_path).parent/'approval.json')
    require(not path.exists(), 'Approval already exists; do not overwrite evidence')
    approval = {'schema': 1, 'module': 'AH-6L', 'trial_sha256': sha(Path(trial_path)),
                'assembly_receipt_sha256': spec['assembly_receipt_sha256'],
                'approved_utc': datetime.now(timezone.utc).isoformat(), 'user_report': note.strip()}
    write_json(path, approval)
    return path


def package_trial(trial_path, output, process_check=None):
    closed(process_check)
    spec = verify_trial(trial_path)
    approval = read_json(unlinked_file(artifact(Path(trial_path).parent/'approval.json')))
    require(approval.get('schema') == 1 and approval.get('module') == 'AH-6L'
            and approval.get('trial_sha256') == sha(Path(trial_path))
            and approval.get('assembly_receipt_sha256') == spec['assembly_receipt_sha256']
            and bool(approval.get('user_report', '').strip()), 'Missing/mismatched human flight approval')
    from package import package
    package(Path(spec['assembly_receipt']), artifact(output))
    verify_trial(trial_path)
    return output


def rollback(trial_path, process_check=None):
    closed(process_check)
    spec = verify_trial(trial_path)
    run = artifact(Path(trial_path).parent)
    target = target_path(Path(spec['target']))
    previous = artifact(run/'ownership-before.json')
    require(sha(previous) == spec['ownership_before_sha256'], 'Rollback evidence changed')
    failed = run/'rejected-candidate'
    require(not failed.exists(), 'Rollback already used')
    if spec.get('installation_method') == 'fresh-directory-install':
        require(spec.get('previous_installation_absent') is True and spec['before_sha256'] == {}
                and spec['backup'] is None, 'Fresh-install rollback evidence changed')
        record = ownership_path(target)
        current_bytes = unlinked_file(record).read_bytes()
        closed(process_check)
        require(inventory(target) == spec['sha256'] and sha(record) == spec['ownership_sha256'],
                'Installation/ownership changed during rollback preparation')
        target.rename(failed)  # Restore absence while preserving the complete rejected candidate.
        try:
            require(not no_links(target).exists(), 'Target appeared during fresh-install rollback')
            temp = run/'ownership-restore.tmp'
            temp.write_bytes(previous.read_bytes())
            os.replace(temp, record)
        except BaseException:
            require(not no_links(target).exists() and inventory(failed) == spec['sha256'],
                    'Fresh rollback failure requires manual recovery')
            failed.rename(target)
            if record.read_bytes() != current_bytes:
                temp = run/'ownership-recover.tmp'
                temp.write_bytes(current_bytes)
                os.replace(temp, record)
            raise
        write_json(run/'rollback.json', {'status': 'rolled-back', 'target': str(target),
                   'rejected_candidate': str(failed), 'restored_installation_absent': True})
        return target
    backup = artifact(Path(spec['backup']))
    require(inventory(backup) == spec['before_sha256'], 'Rollback evidence changed')
    closed(process_check)
    if spec.get('installation_method') == 'verified-in-place':
        shutil.copytree(target, failed)
        require(inventory(failed) == spec['sha256'], 'Rejected-candidate backup mismatch')
        closed(process_check)
        try:
            restore_files(backup, target, spec['before_sha256'], spec['sha256'], run/'rollback-stage')
        except BaseException:
            restore_files(failed, target, spec['sha256'], spec['before_sha256'], run/'rollback-failure-stage')
            raise
    else:
        target.rename(failed)
        try:
            backup.rename(target)
        except BaseException:
            failed.rename(target)
            raise
    require(inventory(target) == spec['before_sha256'], 'Restored installation mismatch')
    record = ownership_path(target)
    temp = run/'ownership-restore.tmp'
    temp.write_bytes(previous.read_bytes())
    os.replace(temp, record)
    write_json(run/'rollback.json', {'status': 'rolled-back', 'target': str(target), 'rejected_candidate': str(failed)})
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    deploy_args = commands.add_parser('deploy', help='Dry-run by default; explicit --apply updates an owned module')
    deploy_args.add_argument('--receipt', type=Path, required=True)
    deploy_args.add_argument('--target', type=Path, required=True)
    deploy_args.add_argument('--apply', action='store_true')
    deploy_args.add_argument('--in-place', action='store_true', help='Explicit full-backup/per-file replacement when Windows refuses a directory swap')
    deploy_args.add_argument('--fresh-install', action='store_true', help='Reinstall only an absent previously owned module; rollback restores absence')
    deploy_args.add_argument('--reconcile-current', action='append', default=[], metavar='PATH=SHA256')
    for name in ('approve', 'package', 'rollback'):
        cmd = commands.add_parser(name)
        cmd.add_argument('--trial', type=Path, required=True)
        if name == 'approve':
            cmd.add_argument('--note', required=True, help='User-reported checks and remaining limits; never inferred from compilation')
        if name == 'package':
            cmd.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.command == 'deploy':
        pairs = [value.rsplit('=', 1) for value in args.reconcile_current]
        require(all(len(p) == 2 for p in pairs) and len({p[0] for p in pairs}) == len(pairs), 'Invalid/duplicate reconciliation')
        result = deploy(args.receipt, args.target, args.apply, dict(pairs), in_place=args.in_place,
                        fresh_install=args.fresh_install)
        print(json.dumps(result, indent=2))
    elif args.command == 'approve':
        print(approve(args.trial, args.note))
    elif args.command == 'package':
        print(package_trial(args.trial, args.output))
    else:
        print(rollback(args.trial))


if __name__ == '__main__':
    main()
