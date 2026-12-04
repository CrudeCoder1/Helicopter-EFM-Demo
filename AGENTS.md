# Contributor workflow

- This tree contains the current module source, selected runtime assets, final
  editable asset sources, portable build tools and a small public test suite.
- Do not commit DLLs, build outputs, caches, logs, private flight recordings,
  experiments, earlier Blender revisions or personal machine configuration.
- Generated output goes to the external directory in `development-workdir.json`,
  resolved relative to the repository root, under its `build/` subdirectory.
  Local overrides must stay untracked. See `Doc/DevelopmentStorageCleanup.md`.
- Keep proprietary DCS binaries and the official EDM exporter outside this tree.
  Preserve licences, copyright attribution and dependency compatibility gates.
- Never install or change personal DCS profiles as a build/test side effect.
- Build, test and package locally; publish approved ZIPs/checksums manually to
  GitHub releases, not Git. No CI pipelines or runners are configured; adding
  them requires a separate request. Do not register the user's PC as a runner.
- Building a new DLL does not establish native flight or ABI acceptance. Keep
  focused tests honest about their coverage; do not bypass exact-host checks.
- Read `Doc/DCSCompatibility.md` before changing supported-version claims. Native
  compatibility is maintained by the component producer; do not bypass its checks
  or admit another host through aircraft integration changes.
- Native avionics source/build/audit tools live in the separate local private
  `DCS-NativeAvionics` repository. This tree builds FM and consumes only explicitly
  selected hash-verified bundles; see `Doc/TrialWorkflow.md`. Retain native source
  and provenance as packaging inputs. Publish one delivery ZIP containing runtime,
  expanded corresponding source/licences and provenance, plus its checksum; do
  not create separate delivery source ZIPs. Do not add automatic private
  source discovery or DCS binary inspection to the aircraft build.
- Keep aircraft documentation at the component-consumer boundary. Native
  implementation/research and producer tooling instructions belong with the
  component source. Preserve attribution, licences, source-delivery obligations
  and honest compatibility/acceptance limits in public documentation.
- Preferred acceptance flow: fresh builds, explicit owned-module deployment via
  `Build/trial.py`, user flight test, then approval-gated packaging of exactly the
  tested bytes. The installation is a replaceable test artifact with rollback,
  not source. No automatic install from ordinary builds, and never infer human
  approval from compilation or offline checks. See `Doc/TrialWorkflow.md`.
