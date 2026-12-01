# Source and development storage

The primary repository contains the public `AH-6L` branch: current source,
selected runtime inputs, final editable equipment models, portable build tools
and focused tests. It is independent of the archived development repository.

`development-workdir.json` selects an external workdir relative to the repository
root. The default is `../workdir/AH-6L`. Build scripts and the Visual Studio
projects put generated output under that workdir's `build/` directory, including
native binaries, test fixtures, model exports, staging and release ZIPs.
No ordinary build or test installs the module or changes a DCS profile. Explicit
user-authorized `Build/trial.py` deployments replace only an owned AH-6L module;
fresh candidate build roots, staging, rollback and acceptance receipts remain in
the canonical workdir `build/`. See `TrialWorkflow.md`.

Component producers maintain their own source and build storage. AH-6L accepts
explicitly pinned bundles; corresponding source and provenance are retained beside
staged runtime as internal packaging inputs. Delivery is one ZIP containing the
runtime, expanded native source/licences and provenance, plus its checksum.
See `TrialWorkflow.md`; staging inputs are not separate release downloads.

## Preserved development material

Previous development repositories, research documents, papers, experiments,
recordings and preservation records belong in the external workdir, not in the
public source tree. Historical repositories are retained under `archive/` in
separate, collision-free directories. Existing research archives and dated
inventories must not be overwritten or treated as disposable.

Archived checkouts, inventories, relocation journals and earlier acceptance
receipts are preservation material, not current source or upload candidates.
Do not publish the workdir wholesale or rewrite historical evidence to describe
a newer build. Working-tree cleanup does not remove old Git objects; reviewing
publication history is a separate operation, not a cleanup side effect.

Machine-local inventory/migration procedures and continuity pointers belong in
the workspace's shared contributor instructions and external workdir, not player
documentation. Never treat archives as disposable, rewrite acceptance evidence,
or run old deployment tools without reviewing their paths. The workdir is not a
second-disk backup. Repository cleanup does not authorize installed changes.
