# Rebuild, install, fly-test, then deliver

The installed AH-6L is a test deployment of a reproducible build, not a source
repository or a permanently protected golden copy. The preferred local workflow
is **fresh build -> explicit deployment -> user flight test -> approval -> ZIP**.
No CI, automatic simulator launch, default build-time installation or automatic
flight approval is involved. Keep a rollback candidate, not a frozen installation.

## 1. Build a fresh matched candidate

Obtain a fresh, tested Release native bundle and its explicitly selected manifest
SHA-256. The component producer owns its build/test procedure and matching source
archive; follow the instructions supplied with that source. Supply both the
`native-bundle.json` path and its reviewed SHA-256; the bundle configuration must
match the aircraft build. Keep matching source/provenance inputs for packaging.

In AH-6L, run the public tests and choose a **new** build-root path:

```powershell
py -3 -B -m unittest discover -s tests -v
py -3 -B Build/build.py --rebuild --build-root ../workdir/AH-6L/build/candidates/trial-01 --native-bundle ../workdir/DCS-NativeAvionics/build/bundles/trial-01/native-bundle.json --native-bundle-sha256 <reviewed-hash>
```

An existing explicit `--build-root` is refused. This recompiles the flight-model
DLL and combines it with the fresh native bundle and selected checked-in runtime
meshes/textures/sounds. It does **not** re-export
Blender models or claim to reconstruct inherited assets without authoring sources.
The printed schema-2 assembly receipt pins the candidate and native source bundle.

## 2. Explicitly replace the owned test installation

Close DCS and all ModelViewer versions. The following commands require an explicit
Saved Games `Mods/aircraft/AH-6L` target, a valid external ownership record, no links,
no unowned/missing files, and no unexplained ownership drift. Default is dry-run:

```powershell
py -3 -B Build/trial.py deploy --receipt ../workdir/AH-6L/build/candidates/trial-01/stage/Release/latest.json --target "$env:USERPROFILE/Saved Games/DCS/Mods/aircraft/AH-6L"
```

Review the changes/retired files, then repeat with `--apply`. This verifies a
complete workdir staging copy, rechecks ownership/process closure and swaps only
the owned AH-6L directory. The old complete installation, exact ownership bytes,
plan and trial receipt stay under canonical workdir `build/trials/<id>/`.
Retired DLL names cannot remain in the fresh installation. Unknown files are not
silently discarded. Trial staging/rollback and installation currently require the
same volume for either method; an unsupported layout fails before installation.

If Windows refuses to rename the module directory (for example, an open directory
handle), retry explicitly with `--in-place`. This verifies a **complete** rollback
copy before replacing all selected files and retiring exact owned old files.
It uses the same process/ownership/drift checks and verifies the final installation
against the entire candidate. It does not skip blocked DLLs or merge candidates.
Automatic failure recovery and the explicit rollback command support both methods.

If a known installed edit has been reviewed, use a narrowly scoped
`--reconcile-current relative/path=exact-current-sha256` on both dry-run and apply.
All drift must match those explicit bytes. This is not a blanket overwrite flag;
the previous ownership record and installed bytes remain preserved in rollback.
No personal options, bindings, missions outside the module or other modules are
modified. Build/assemble/test/package commands themselves still do not deploy.

### Reinstall after deliberately removing an owned module

If you intentionally deleted the complete AH-6L installation, use the explicit
`--fresh-install` mode on both dry-run and apply:

```powershell
py -3 -B Build/trial.py deploy --fresh-install --receipt ../workdir/AH-6L/build/candidates/trial-01/stage/Release/latest.json --target "$env:USERPROFILE/Saved Games/DCS/Mods/aircraft/AH-6L"
```

Review the plan, then repeat with `--apply`. This mode still requires the existing
matching external ownership record, supported Saved Games target, no links,
process closure and fully verified matched staging/source/provenance. The target
must be entirely absent, even an empty directory is refused, and its parent must
already exist. A partially deleted installation is not an absent target. This
does not bootstrap ownership of a new path or bypass ordinary missing-file/drift
checks; it cannot be combined with `--in-place` or reconciliation.

The old ownership record is preserved unchanged in the new trial. There are no
deleted installation bytes to back up: the receipt explicitly records absence
and a null backup. Failure recovery and explicit rollback restore the **absent
module state** and original ownership bytes, retaining the rejected candidate
externally rather than deleting it. Older staged candidates and rollback evidence
remain historical recovery inputs, not proof that the deleted module still exists.

## 3. User testing and explicit acceptance

The deployed receipt says `awaiting-user-flight-test`. The user launches DCS and
checks startup, cold/hot starts and shutdown, hover/flight/landing, controls,
radio/audio/ADF and optional MFD/TGP/laser features as applicable. Record which
variant/mission/features were actually checked and any remaining limits. Offline
tests, absence/refusal checks and successful compilation do not constitute flight
acceptance. Do not mark a candidate approved until the user actually reports it.

After the user's report, close DCS/ModelViewer and record its actual scope:

```powershell
py -3 -B Build/trial.py approve --trial ../workdir/AH-6L/build/trials/<id>/trial.json --note "Actual user-reported checks and limitations"
```

Approval pins the trial and assembly-receipt hashes, not a moving `latest` build.
Changed installed files, a different deployed candidate, changed staged bytes or
changed native source/provenance prevent approval/delivery. Rebuild/retest instead
of silently substituting binaries. Approval notes are a human report, not an
automatically inferred universal native-compatibility claim.

For a failed candidate, the explicit rollback command verifies and restores the
previous complete installation/ownership, retaining the rejected candidate:

```powershell
py -3 -B Build/trial.py rollback --trial ../workdir/AH-6L/build/trials/<id>/trial.json
```

## 4. Deliver the exact tested bytes

Only after approval:

```powershell
py -3 -B Build/trial.py package --trial ../workdir/AH-6L/build/trials/<id>/trial.json --output ../workdir/AH-6L/build/releases/AH-6L-v0.1.0.zip
```

This checks the approval, staged candidate and installed hashes and packages the
immutable staged copy whose bytes match what was installed/tested. It emits the
single delivery ZIP containing `AH-6L/`, expanded source/licences under
`Source/NativeAvionics/`, `Provenance/` and `INSTALL.txt`, plus one checksum file.
There are no separate delivery source archives, nested ZIPs or provenance sidecars.
It does not rebuild. Provide matching aircraft/FM source through the release tag.
Only `AH-6L/` is installed into Mods; the remaining ZIP contents stay outside it.
Upload manually
only after release review; see [GitHubReleases.md](GitHubReleases.md). `Build/package.py` remains a
lower-level development ZIP verifier, **not** the human-acceptance release gate.
Keep trials/rollback and personal test reports out of Git and release uploads.
