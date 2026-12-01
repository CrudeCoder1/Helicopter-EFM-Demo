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
- Building a new DLL does not establish native flight or ABI acceptance. Keep
  focused tests honest about their coverage; do not bypass exact-host checks.
