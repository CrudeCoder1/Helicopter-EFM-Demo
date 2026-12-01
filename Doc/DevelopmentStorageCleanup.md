# Source and development storage

The primary repository contains the public `AH-6L` branch: current source,
selected runtime inputs, final editable equipment models, portable build tools
and focused tests. It is independent of the archived development repository.

`development-workdir.json` selects an external workdir relative to the repository
root. The default is `../workdir/AH-6L`. Build scripts and the Visual Studio
projects put generated output under that workdir's `build/` directory, including
native binaries, test fixtures, model exports, staging and release ZIPs.
No build or test installs the module or changes a DCS profile.

## Private research and history

Previous development repositories, research documents, papers, experiments,
recordings and preservation records belong in the external workdir, not in the
public source tree. Historical repositories are retained under `archive/` in
separate, collision-free directories. Existing research archives and dated
inventories must not be overwritten or treated as disposable.

The publication preparation's private archives and validation material remain
under workdir `build/publication_20261201/`. That directory is not a second public
repository and must not be uploaded as a whole. The archived development Git
repository retains the earlier branches and commits; the clean primary branch
retains upstream ancestry plus the consolidated publication changes.

For relocations, inventory tracked, untracked and ignored files separately, check
submodules and links separately, retain exact path/SHA-256 records and verify
destination bytes. Do not follow a historical `build/` junction into its target.
Repair and verify linked worktrees when their common Git directory moves.
Historical receipts remain unchanged; record relocation mappings separately.
An archived checkout's old relative output configuration is historical: review
its paths before running old build/deployment tools from a new location.

The workdir is preservation storage, not a second-disk backup. Never rewrite or
prune archived history as a cleanup side effect. Simulator installations, user
profiles and the accepted installed DLL/model set are outside repository cleanup.
