# AH-6L v0.2.0 beta

**Beta software:** expect incomplete behavior and further changes. The release
page identifies the delivered candidate and its actual tested scope. Earlier
development flights and offline tests do not qualify every rebuilt candidate.

## Changes since v0.1

- **DCS-update compatibility:** the native MFD/TGP, radio and ADF components no
  longer refuse startup solely because DCS's version or file identity changed.
  Required backend APIs must still be available. This addresses the exact-host
  startup refusal seen after the DCS update; it does not guarantee compatibility
  with every present or future DCS build. Use the complete matched module, not
  replacement DLLs mixed with an older installation.
- **Damage modeling:** blade-section damage affects local aerodynamic loading;
  tail surfaces, tail drive and tail-rotor health affect their own forces and
  loads. Partial tail damage no longer hides the whole tail. Battery-zone failure
  removes battery supply without disabling an independently running generator.
  Rotor-brake/strap damage has explicit reset/protection handling. Skid and
  ground-arrest damage policies remain provisional rather than certified limits.
- **Collision hit zones:** selected exterior regions now route damage toward the
  engine and main fuel-tank zones. The existing outer surface and contact lines
  are retained; this is an anatomical approximation, not an armor/penetration
  simulation or a belly-contact fix.
- **Engine and fuel:** revised provisional power/fuel calibration, functional
  start-pump/feed controls, corrected auxiliary selector direction, and actual
  fuel-mass accounting for burn, transfer, overflow and leaks. Torque operating
  allowances are 59 psi continuous, 63 psi for 30 seconds and 80 psi for 10 seconds;
  these do not promise damage-free operation at those values.
- **MFD/TGP:** qualified actual engine-oil-pressure readout/advisory, a rescaled
  5% analog slew deadzone, default-off native TGP diagnostics and exact same-tick
  terrain-query reuse. Terrain ranging still does not model object occlusion.
- **Recording and tests:** additional component, fuel-loss and contact diagnostics,
  plus Lua and numerical regression coverage. Recordings are diagnostic evidence,
  not a lossless impact ledger or automatic flight acceptance.

## Known limitations

- **Both-skid loss can still cause rapid MAIN fuselage destruction and fire at
  belly contact**, especially at heavy weight. It reproduces with the inherited
  contact lines and is not fixed by the new exterior hit zones. Do not interpret
  the beta as a realistic crashworthiness or survivable-belly-landing model.
- Damage strengths, detached mass/inertia, debris, repair presentation and
  multiplayer damage replication are incomplete or not fully qualified. Collision
  geometry remains provisional; see [the component map](DamageComponents.md).
- Native components still rely on private interface/layout assumptions. A real
  DCS interface change can require another update; API availability is not ABI
  validation. See [DCS compatibility](DCSCompatibility.md).
- TGP tracking/performance, radio/audio/ADF, hardware, VR and multiplayer require
  exact-candidate testing. Existing multiplayer mod conflicts remain listed in
  the [README](../README.md#known-issues). Sounds and modern MFD features remain WIP.

## Installation and feedback

Close DCS, back up the old AH-6L folder outside Mods, and replace it with the
complete `AH-6L/` directory from the delivery ZIP. Do not merge DLLs across versions.
Install only that directory, never the accompanying source/provenance folders.
Do not copy files into official DCS aircraft directories or erase personal bindings.

When reporting a beta problem, include the module and DCS versions, cockpit
variant, mission/start condition, loadout/weight, reproduction steps and relevant
logs or a short recording. For damage, describe what hit the aircraft and the
contact/weapon sequence rather than only whether it caught fire.

Delivery remains one module ZIP containing matching native source/licences and
provenance, plus its SHA-256 checksum. Publication and the final release tag are
manual steps after review; see [the release workflow](GitHubReleases.md).
