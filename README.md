# AH-6L Little Bird

A fictional community helicopter for DCS World, derived from
[CrudeCoder1/Helicopter-EFM-Demo](https://github.com/CrudeCoder1/Helicopter-EFM-Demo).
This is not an official Eagle Dynamics module or a claim about a real AH-6L variant.

This started from my own curiosity in flight dynamics for rotor aircrafts. I
found the opensource original mod, which gave me a fantastic playground, with an
already modeled working aircraft. I am extremely grateful the the DCS opensource
community, there are a lot little gems there outside, and each one that I could
find contributed somehow in this project. Most for helping me understanding how
complex projects like a DCS module are built.

Official forums thread: https://forum.dcs.world/topic/394576-new-opensource-ah-6l-helicopter-mod/

**v0.2.0 beta:** DCS-update compatibility, damage, engine/fuel and TGP improvements.
See the [release notes](Doc/ReleaseNotes-v0.2.0.md) for changes and known limitations;
the release page identifies the available delivery and its actual tested scope.

## Download and install

1. Download the module ZIP from the release page, **not** the source-code archive.
   Check the release notes for the supported DCS version.
2. Close DCS. Back up any existing AH-6L folder **outside** `Mods`.
3. Extract the ZIP to a temporary folder, then copy **only its `AH-6L` directory**
   into your active DCS profile's `Mods/aircraft/` folder, usually
   `%USERPROFILE%/Saved Games/DCS/Mods/aircraft/`. The resulting layout must be
   `Mods/aircraft/AH-6L/entry.lua`, without an extra nested folder.
4. Restart DCS, select AH-6L, and configure your bindings and Special Options.

Never extract the module into the official DCS installation's aircraft folders.

## Known issues

There were known issues on multiplayer servers with the following mods:

 - versions of A4 mod previous to 2.3 (latest release of A4 mod is fine)
 - OH-6-Weapon-Pack
  - AH-6-Weapon-Pack

Losing both skids can cause rapid fuselage damage and fire when the belly hits
the ground, particularly at heavy weight. This remains unresolved in v0.2.0;
the updated damage model is not a claim of realistic crash survivability.

## Features and specifications

This is the consolidated specification of the current beta model.
It describes implemented features, not separate development revisions
or a manufacturer-certified performance envelope.

**Very early work in progress:** the damage model, sounds and modern MFD features
are at a very early stage. Expect incomplete behaviour, rough edges and further
changes in these areas.

### Flight model and propulsion

Built around a **custom blade-element flight model**, AH-6L couples individual
rotor blades, wake flow, tail aerodynamics and engine/drivetrain loads.

- **AH-6J-inspired airframe with fictional modern equipment:** five main-rotor
  blades, a **27.35 ft / 8.34 m** main-rotor diameter, **475 RPM** nominal main-rotor
  speed and **3,950 lb / approximately 1,792 kg** maximum gross weight. These are
  the module's configuration values, not a certified performance guarantee.
- **Individual blade-element aerodynamics:** each of the five main-rotor blades
  is divided into spanwise elements. Local airflow, blade twist, cyclic/collective
  pitch and airfoil lift/drag determine loads around the rotor disc, including
  advancing/retreating-blade asymmetry, section stall and tip-loss effects.
- **Dynamic blade flapping and coning**, with aerodynamic, centrifugal
  and inertial terms coupled to aircraft motion—not just a visually tilted rotor.
- **Dynamic induced flow and ground effect** through hover, forward flight, climb
  and descent, with a finite inflow response time and empirical low-speed
  descent/vortex-ring-state (VRS) and windmill-brake regime modelling.
- **Spatial rotor-wake interference:** main- and tail-rotor induced flow is
  sampled at the tail's aerodynamic panels; main-rotor wash also changes the
  tail rotor's local airflow. Wake footprints account for convection, contraction
  and rotor-disc orientation, with provisional manoeuvre-induced wake-curvature
  corrections in the main-rotor inflow.
- **A coupled, 24-panel horseshoe-vortex tail solver** for the horizontal
  stabilizer, vertical fin and both endplates. Finite-span lift, induced drag and
  mutual surface interference are calculated together, with full-circle airfoil
  treatment and a post-stall blend for the horizontal stabilizer. Tail forces use
  local airflow without an additional horizontal-tail shielding reduction.
- **Local-flow airframe aerodynamics**, including rotation-induced velocities at
  the tail, fuselage angle-of-attack/sideslip forces, yaw damping, parasite drag,
  and defined sideslip calculations at zero airflow.
- **Physical air-density scaling:** atmospheric density is converted consistently
  between SI and imperial rotor equations, affecting lift, drag and power demand
  as altitude and temperature change.
- **Coupled tail-rotor thrust and power demand**, including induced and profile
  power, rotor-speed effects, main-rotor wake interference and blockage, without
  an extra thrust boost. Pedal input changes yaw authority and shaft-power demand
  together; anti-torque thrust is not free.
- **A two-inertia engine/rotor drivetrain**, with separate turbine and rotor
  speeds and angular-momentum-conserving freewheel engagement. Aerodynamic rotor
  drive, clutch disengagement/re-engagement, mechanical losses and braking govern
  engine-off rotor behaviour and autorotation dynamics.
- **Continuous drivetrain losses:** passive rotor friction varies smoothly with
  speed rather than changing abruptly at fuel cutoff; unloaded power-turbine
  losses increase with speed. These loss estimates are not measured coast-down
  or turbine calibration data.
- **Chart-informed turboshaft performance:** the Rolls-Royce 250-C30-inspired
  engine uses MD 530F power-check chart data to relate pressure altitude, ambient
  temperature, torque and turbine outlet temperature. Matching forward/inverse
  chart interpolation governs temperature and available torque, including
  hot/high power derating, without increasing the engine rating.
- **Load-dependent fuel flow:** fuel burn follows engine load, with a low-load
  altitude correction, main/auxiliary tank transfer and fuel-mass accounting.
- **Time-based engine response:** N1 spool-up/down, turbine outlet temperature
  and oil response follow elapsed simulation time instead of a fixed assumed
  frame interval.
- **Engine starting and shutdown:** electrical cranking, fuel admission, ignition,
  idle stop and self-sustaining operation are distinct states. Early fuel admission
  can cause a hot start and lasting engine damage; cutoff does not repair wear.
- **Working collective N2 governor trim:** hold either pilot/copilot switch or a
  keyboard/HOTAS binding (unassigned by default) to increase/decrease the governed-RPM
  reference; release to stop adjusting. Base reference **98%**, adjustment **96–103%** at
  **one percentage point per second**, with the existing **0–2-point collective
  anticipation** retained. Adjustment requires a running, fuelled engine, throttle
  above 95% and DC power. This changes governor demand, not shaft speed directly
  or available engine power; the internal target can reach 105% at the upper stop.
  See [governor controls and model limits](Doc/GovernorControl.md).
- **Operating-limit and exceedance tracking:** weight/altitude/temperature-based
  VNE, torque exposure, N1, turbine temperature and power-on/off rotor-speed checks.
  The installation calibration uses **59 psi continuous / 63 psi for 30 seconds /
  80 psi for 10 seconds** torque allowances (continuous availability also depends
  on temperature), with retained **694°C continuous / 768°C five-minute TOT**
  references and **105% continuous N1**. Short-duration torque is not continuous
  or automatically damage-free. Power/consumption calibration is provisional;
  indications and abuse modelling are not automatic protection against exceedance.
  See [fuel and engine model scope](Doc/FuelAndEngine.md).
- **Forces applied where they act**, preserving their roll, pitch and yaw moment
  arms, with explicit accounting to avoid double-counting shaft-torque reaction.
- **Substepped aerodynamics and drivetrain integration**, normally using steps
  of 1 ms or less, with time-weighted force/moment handoff to DCS and diagnostic
  checks on torque balance, angular impulse and numerical guards. Frame-level
  and tail-strip-aware force/moment recordings support pitch/yaw investigations.

Low-speed descent/VRS and wake-curvature refinements include provisional
engineering approximations; this is not a claim of resolved vortex physics,
complete dynamic-stall modelling or manufacturer-level validation. Experimental
blade-torsion/control-compliance research is not part of this model.

### Aircraft systems and feedback

- Rotor brake and rotor spin-down, with damage consequences for brake misuse.
- Cyclic trim/reset simulation aids: instant capture on press or force-feedback
  centre capture on release, without centre-wait input blocking; optional pedal trim.
- Electrical and fuel systems, functional start-pump/feed controls, AFT auxiliary
  transfer and mass-conserving burn/overflow/leakage, caution indications and
  low-rotor/engine warnings.
- **Damage model (very early WIP):** component and skid damage, engine failures
  and abuse effects, fuel/oil leaks, drivetrain disconnection and separation logic.
  Native collision/debris behavior remains subject to the limitations below.
- **Separate engine and rotor wear:** normal modelled N1 demand through 106% does
  not cause permanent speed-related engine power loss. Rotor overspeed adds
  progressive fatigue above 115% Nr after five seconds; 120% Nr for 0.5 seconds
  triggers a simplified drive disconnection. Existing overtorque, temperature,
  oil-loss, brake-misuse and battle damage remain. These are provisional damage
  settings, not safe RPM limits; see [damage policy](Doc/DamageModel.md).
- **Sounds (very early WIP):** rotor/engine sounds and rotor-loading audio cues.
- Configurable buffet camera shake and optional force-feedback rotor vibration.
- Rotor presentation with stopped-blade droop, corrected running-blade coning and
  control-linked disc tilt. Visual animation is separate from aerodynamic blade
  motion and does not alter the flight forces.

### Cockpit, navigation and communications

- Conventional cockpit plus optional modern equipment selected in mission
  aircraft properties.
- ARGUS 7000 navigation display and Trimble-style navigator, with mission-route
  support, direct-to navigation, user waypoints and flight-plan editing.
- Airfield/navaid catalogues, route sequencing and navigation guidance.
- Stock-DCS radio/intercom integration for ARC-182, ARC-186 and ARC-210, with
  radio selection, tuning, volume, squelch and PTT controls; optional SRS support.
- **Modern MFDs (very early WIP):** pilot and copilot folding MFDs with clickable
  bezels, keyboard/HOTAS bindings, independent display controls and a clickable
  MFK keypad.
- Modern flight/HSI, navigation/map and vertical-situation presentations, plus
  engine, fuel, weapons, laser-setup and display-settings pages.
- Mission-local flight-plan and target management, coordinate entry and optional
  clipboard entry for the MFK/Trimble (disabled by default).
- Shared bottom-centred MFK scratchpad, hidden when empty and omitted from TGP
  pages; facility-type cycling and literal facility search without a separate
  filter page.

### Sensors and weapons

- Optional animated chin-mounted targeting turret with pilot/copilot displays.
- Slewing, zoom and cage controls; EO, MWIR and inverted-MWIR video modes;
  brightness/contrast adjustment; terrain-point targeting and ranging.
- Coded laser designation, laser-code setup and target marking for navigation.
- M134 and GAU-19 guns, unguided rockets, APKWS, Hellfire and Stinger loadout
  options, plus auxiliary fuel stores and payload presets.
- Additional fictional FN HMP400 and GIAT M621 stores, with ammunition options;
  native firing/trigger-release checks remain required for these configurations.
- Common and side-specific weapon power/arming gates, selection controls and
  stores/ammunition indications. Master arm initializes SAFE on all starts;
  hot/airborne starts power and prepare the weapon panels without authorizing fire.
  Some stores depend on installed DCS core assets.

### Included content and development support

- Quick-start missions, conventional/modern Marianas ship-hopping missions,
  kneeboard guides, liveries and keyboard/HOTAS control catalogues.
- In-cockpit debug readouts and CSV flight recordings with event markers and
  read-only engine-health, wear, oil and drivetrain status; optional, unassigned
  damage-injection controls for testing.
- Complete Visual Studio solution, portable source-build and verified ZIP
  packaging scripts, a focused public test suite and manual GitHub releases.
- Final editable display, keypad and turret models, with optional Blender/EDM
  export tools; selected runtime meshes, textures and sounds included.

**Compatibility and validation:** the current source candidate uses best-effort
native API resolution across DCS updates, without an exact-version/hash lock.
Older bundles keep their original behaviour. See [DCS compatibility](Doc/DCSCompatibility.md)
for dependency and testing limits. This overview describes implemented
features, not full-envelope, multiplayer, VR or hardware acceptance. New binary or
model candidates need their own native testing; see
[Operation and limits](#operation-and-limits).

## Build the project from source (developers)

This section is optional for players. The source checkout is **not** an
installable release: DLLs are built locally, never committed as binary artifacts.

Requirements:

- Windows x64; Visual Studio **2022 or newer**, with **Desktop development with
  C++** and a Windows 10/11 SDK. Community and Build Tools editions are supported.
- Python **3.11+** with the Windows `py` launcher; no Python packages needed.
- For complete assembly, an explicitly selected native artifact bundle and its
  expected manifest SHA-256, from the separate `DCS-NativeAvionics` build.
  This repository does not inspect DCS binaries or build native avionics.

The native bundle supplies **`RadioOps.dll`**, **`StockADF.dll`** and **`TGP.dll`**;
this repository still builds **`AH6L.dll`** for the aircraft flight model. The
`dcs-native-avionics-v2` contract requires the new names and matching Lua loaders;
older AH6L-prefixed native bundles must be rebuilt/exported, not renamed by hand.

From the repository root:

```powershell
py -3 -B Build/build.py --native-bundle ../workdir/DCS-NativeAvionics/build/bundles/candidate-01/native-bundle.json --native-bundle-sha256 <manifest-sha256>
```

Replace `<manifest-sha256>` with the reviewed bundle's printed hash. This builds
the flight-model DLL, verifies the three external native DLLs and matching source,
runs numerical tests and assembles a fresh complete
`AH-6L` folder. It never launches DCS or installs anything. Output is external:
`../workdir/AH-6L/build/` by default. `development-workdir.json` selects the external
workdir relative to the repository root. The module location is printed;
`../workdir/AH-6L/build/native/stage/Release/latest.json` records its
complete file inventory. Add `--configuration Debug` or `--rebuild` as needed.

For the preferred **fresh build -> install -> user flight test -> ZIP** process,
see [Trial workflow](Doc/TrialWorkflow.md). The installed module is a test build;
keep source and rollback rather than treating its current contents as immutable.
Use `--build-root` with a fresh workdir path for each from-scratch build. Deploy
only with the explicit guarded trial command; ordinary builds never install.

After actual user testing and explicit approval, create the delivery ZIP:

```powershell
py -3 -B Build/trial.py package --trial ../workdir/AH-6L/build/trials/<id>/trial.json --output ../workdir/AH-6L/build/releases/AH-6L-test.zip
```

Packaging creates **one delivery ZIP** and its `.sha256` checksum. The ZIP contains
the exact tested `AH-6L/` runtime, expanded native corresponding source/licences in
`Source/NativeAvionics/`, original component provenance and delivery hashes in
`Provenance/`, and `INSTALL.txt`. It contains no nested source ZIP and emits no
separate source/provenance release files. Every archived file is hash-verified;
existing outputs are refused. Also make matching aircraft/FM source available
through the release's source tag. GitHub's automatic aircraft source archive does
not replace the native source included in the delivery ZIP.

### Visual Studio

Open **`AH6L.sln`** and build **Release / x64**. Set `NativeBundle` and
`NativeBundleSHA256` in ignored `Build/Local.props` for the `Module` assembly
project; or build `AH6L` and `MathTests` alone without any bundle. Debug / x64
requires a Debug native bundle. No DCS installation is needed here.

No DCS installation is needed for these partial builds and public tests:

```powershell
py -3 -B Build/build.py --flight-model-only
py -3 -B Build/build.py --tests-only
py -3 -B -m unittest discover -s tests -v
```

Native components are supplied as a verified bundle with matching corresponding
source. Their development/build instructions accompany that source; this aircraft
checkout only consumes the artifacts. See the [trial workflow](Doc/TrialWorkflow.md)
for bundle use and source delivery, and [DCS compatibility](Doc/DCSCompatibility.md)
for limits.

## Assets

Selected runtime meshes, textures and sounds are included. Final editable display,
keyboard and turret sources are in `Assets/Source/`; see
[`Assets/README.md`](Assets/README.md) for optional Blender/export instructions.
Blender and the official EDM exporter are not required for an ordinary build.
Some inherited upstream assets exist only in their exported form; this project
does not claim to possess missing original authoring files.

## Operation and limits

- **The damage model, sounds and modern MFD features are very early WIP**, not
  finished systems. Expect incomplete implementation and ongoing changes.
- Enable **Modern MFDs and MFK Installed** in mission aircraft properties for the
  modern cockpit. Keep the supplied Lua/DLL/model set together.
- [Modern MFD/MFK guide](Doc/ModernMFD.md): type in the shared bottom scratchpad,
  then select a compatible field. CLR clears, DEL arms one-shot field clearing;
  ENT does not submit. HSD facilities offer cycling type filters and scratchpad search.
- Master arm starts **SAFE** on every start. Hot/airborne starts enable main
  weapons-panel power and both sides' **PWR / ARM / NORM** switches; cold starts
  leave them **OFF / OFF / CLEAR**. Deliberately select master ARM before firing.
- The eight [default kneeboards](Doc/Kneeboard.md) provide a dark, high-contrast
  checklist and implementation-specific ARGUS/Trimble control references.
- For cold starts, crank with throttle at **CUTOFF**, wait for **12% N1** before
  admitting fuel to idle, and hold the starter until **58–60% N1**. Early fuel
  admission can cause a hot start; use the kneeboard checklist.
- Use the collective **N2** switch with the engine running, full throttle and DC
  power. Hold to adjust and release to stop; watch actual RPM, torque and
  temperature. The [governor trim range](Doc/GovernorControl.md) is a reference
  adjustment range, not an approved rotor-RPM operating range.
- **TEST ONLY** damage bindings are optional, unassigned and destructive. Normal
  flight does not require them. Restart after deliberately injecting a failure.
- Some stores reference installed OH-58D/Gazelle resources, not redistributed
  here. SRS requires the user's own installation and configuration.
- Pilot acceptance is not manufacturer/full-envelope calibration. Low-collective
  rotor overspeed, damage/abuse estimates, parked terrain ranging, native
  collision/debris, multiplayer, hardware and VR behavior have limitations.
- A rebuilt binary has a new identity and needs native smoke/flight testing
  before distribution; successful compilation does not prove native behavior.

For flight reports, use **Debug Readout On/Off** (default LCtrl+LAlt+D) and
**Mark Debug CSV Event** (default LCtrl+LAlt+M), respecting custom bindings. Stop
recording before exit and confirm saving. Preserve `Logs/AH6L_EFM_Debug.csv`
before another recording and retain matching `AH6L_Yaw_*.csv` files.
Both CSVs append engine health, power scaling, oil/wear and drive status; see
[flight recording](Doc/FlightRecording.md). Check a fresh mission's valid,
pristine engine state before comparing performance; recording does not reset wear.

## Contributing and licence

Keep changes focused. Run the small public tests, build affected projects, and
report native checks separately. Do not commit DLLs, output, personal settings,
recordings or model backups. Regenerate the checked-in solution after source-list
changes with `py -3 -B Build/generate_projects.py`.

### Branches and GitHub releases

Our primary/default branch is **`AH-6L`**, not `main`. Keep the original mod as a
separate `upstream` remote; its branches (such as `upstream/main`) remain distinct
from our own primary branch. Fetch and review upstream changes before merging.

On GitHub, a **tag** names a fixed source commit; a **release** adds a page with
release notes, source archives and downloadable asset links for that tag.
**Builds, tests, packaging and release uploads are manual.** There are no GitHub
Actions workflows or other CI pipelines, and no PC needs to be registered as a runner.
Pushing a branch or tag does not build binaries or create a release.

Build the complete module locally using a verified native bundle, deploy and
flight-test that candidate, then package the approved bytes with `Build/trial.py`.
Keep the source commit matched to the package. Use version tags such as
`v0.1.0` or `v0.1.0-rc.1` on the intended `AH-6L` history, then explicitly push
the source and tag when ready:

```powershell
git switch AH-6L
git tag -a v0.1.0 -m "v0.1.0"
git push origin AH-6L
git push origin v0.1.0
```

Create a draft under **Releases > Draft a new release**, using that existing tag
and the exact tag name as its title. Upload the verified `AH-6L-v0.1.0.zip` and
its `.sha256` checksum directly as release assets, not Git commits. Review both
attachments before publishing. The optional GitHub CLI (`gh`) can create the
draft and upload both files without any package registry or Actions workflow.
See [Manual GitHub releases](Doc/GitHubReleases.md) for the complete procedure.
Download the module ZIP to install it, not the automatically generated source
archives, which contain no compiled DLLs.
Existing tags/releases should not be moved or overwritten; use a new version for
changes. Compilation/offline test success is not a substitute for native acceptance.

See `LICENSE`, the notices below, `ThirdPartyLicenses/` and the delivery ZIP's
`Source/NativeAvionics/ThirdParty/DCS-Avionics/LICENSE`. Preserve attribution and GPL corresponding-source
obligations. This module is not endorsed by manufacturers or Eagle Dynamics.

## Provenance and notices

This fictional AH-6L fork derives from the **Helicopter-EFM-Demo / AH-6J** community
project. Its retained project licence is **GNU GPL version 3**; see `LICENSE`.
The name change does not remove original authors' rights or grant new rights to
third-party assets.

Original project thread:
https://forum.dcs.world/topic/228394-helicopter-efm-demo/

Retained original README credits:
- Modeled using Blender 4; textured in Substance Painter.
- **Minigun M-134** by **Nik Vega** (https://sketchfab.com/nik_vega), downloaded from
  https://sketchfab.com/3d-models/minigun-m-134-2961cd5d09844921b045761108956470
  and modified for the upstream aircraft. Licensed under **CC BY 4.0**:
  https://creativecommons.org/licenses/by/4.0/ . Retain this attribution and
  indicate further changes; the model is not relicensed under GPL.
- Original project change log credits **Hayds_93** for sound setup and **Silvrav**
  for the menu background.

**Zoltan Benesch ([zbenesch](https://github.com/zbenesch))** contributed the
250-C30 engine/performance and operating-limit foundation, rotor-brake/spin-down
and low-rotor warning work, and original synthesized rotor loops and warning
sound through [upstream PR #15](https://github.com/CrudeCoder1/Helicopter-EFM-Demo/pull/15).
These contributions have since been adapted and further developed for AH-6L.

The native TGP component adapts **DCS-Avionics** by paweljarosz82, under GPL-3.0:
https://github.com/paweljarosz82/DCS-Avionics

GPL corresponding-source obligations apply to distributed binaries. Provide the
matching aircraft/FM source through the release tag as well as the native source
included in the delivery ZIP. The installable runtime subdirectory alone is not
a source-distribution exemption.

DCS/ED and core aircraft assets remain their respective owners' property and are
not relicensed here. Some weapon configurations reference installed DCS core
OH-58D/Gazelle assets; those donor resources are not copied into this package.
AH-6L is not an official Eagle Dynamics aircraft or a historical L designation.

The MFK and MFD modela are newly authored for AH-6L.

### B612 Mono fonts — SIL Open Font License 1.1

The MFD bitmap fonts are AH-6L conversions of **B612 Mono Regular and Bold**.
Copyright 2012 The B612 Project Authors (https://github.com/polarsys/b612).
The source fonts and converted bitmap font assets remain licensed under the
**SIL Open Font License, Version 1.1**, separately from the project's GPL-3.0
licence. The complete copyright notice and licence accompany this package in
[`ThirdPartyLicenses/B612-OFL-1.1.txt`](ThirdPartyLicenses/B612-OFL-1.1.txt).
Redistributions of these font assets must retain that notice and licence;
the font assets must remain under the OFL and must not be sold by themselves.
See also the [Google Fonts licence page](https://fonts.google.com/specimen/B612/license).
The AH-6L conversion is not endorsed by the original authors or Airbus.

## References

The following reports and conference paper were cited by the inherited flight-model source
or consulted during this project's flight-dynamics research. They cover both
implemented modelling approaches and investigations of limitations; a citation
does not mean the complete published model is implemented or its aircraft-specific
coefficients transfer directly to AH-6L.

The linked NASA Technical Reports Server (NTRS) records identify the NASA reports as
**Public**, with **“Work of the US Gov. Public Use Permitted.”** Links lead to the
official records and available full text; no PDFs or copied figures are bundled
here. The ICAS conference paper is linked separately and is not covered by that
NASA usage statement.

### Simulation foundations and drivetrain

- **Houck, J. A.; Moore, F. L.; Howlett, J. J.; Pollock, K. S.; and Browne, M. M.
  (1977).** [*Rotor Systems Research Aircraft Simulation Mathematical Model*](https://ntrs.nasa.gov/citations/19780005098).
  **NASA TM-78629.** Blade-element rotor and helicopter simulation equations;
  cited in the inherited aerodynamic implementation.
- **Howlett, J. J. (1981).** [*UH-60A Black Hawk Engineering Simulation Program,
  Volume 1: Mathematical Model*](https://ntrs.nasa.gov/citations/19840020737).
  **NASA CR-166309.** GenHel-based rotor, fuselage, empennage and tail-rotor
  modelling; a simulation reference, not an AH-6L parameter set.
- **Talbot, P. D.; Tinling, B. E.; Decker, W. A.; and Chen, R. T. N. (1982).**
  [*A Mathematical Model of a Single Main Rotor Helicopter for Piloted Simulation*](https://ntrs.nasa.gov/citations/19830001781).
  **NASA TM-84281.** Real-time modelling assumptions, rotor interference,
  finite-tail aerodynamics and stall/post-stall treatment.
- **Ballin, M. G. (1987).** [*Validation of a Real-Time Engineering Simulation of
  the UH-60A Helicopter*](https://ntrs.nasa.gov/citations/19870008283).
  **NASA TM-88360.** Real-time simulation, validation methodology and
  gearbox/clutch modelling, including shaft-reflected inertia.

### Inflow, wakes and autorotation

- **Egolf, T. A., and Landgrebe, A. J. (1982).** [*A Prescribed Wake Rotor Inflow
  and Flow Field Prediction Analysis: User's Manual and Technical Approach*](https://ntrs.nasa.gov/citations/19820023420).
  **NASA CR-165894.** Prescribed-wake geometry, vortex-filament velocity fields
  and off-disc sampling; research context, not a claim of a full prescribed-wake
  solver in the live FM.
- **Johnson, W. (2005).** [*Model for Vortex Ring State Influence on Rotorcraft
  Flight Dynamics*](https://ntrs.nasa.gov/citations/20060024029).
  **NASA/TP-2005-213477.** Mean inflow, low-speed descent and VRS research used
  for the project's simplified inflow adaptations, not a verbatim model port.
- **Keller, J. D. (1995).** [*An Investigation of Helicopter Dynamic Coupling
  Using an Analytical Model*](https://ntrs.nasa.gov/citations/19950016800).
  **NASA CR-197420.** Dynamic coupling and wake-distortion research; its
  different-aircraft comparisons do not validate AH-6L wake-curvature parameters.
- **Johnson, W. (1977).** [*Helicopter Optimal Descent and Landing After Power
  Loss*](https://ntrs.nasa.gov/citations/19770019123).
  **NASA TM X-73244.** Coupled aircraft motion, rotor speed and inflow in
  power-off descent and landing; background for autorotation/flare investigations.

### Tail-rotor interference and unanticipated yaw

- **Cuzieux, F.; Basset, P.-M.; and Desopper, A. (2012).**
  [*Modeling of Loss of Tail Rotor Effectiveness Conducting to Unanticipated Yaw*](https://icas.org/icas_archive/ICAS2012/PAPERS/962.PDF).
  **ICAS 2012.** Consulted for main-rotor/tail-rotor/fin interference, tail-rotor
  vortex-ring state and unanticipated yaw; research context, not a claim that the
  paper's full HOST model is implemented or calibrated for AH-6L.

### Airframe data, finite surfaces and stall research

- **Heffley, R. K.; Jewell, W. F.; Lehman, J. M.; and Van Winkle, R. A. (1979).**
  [*A Compilation and Analysis of Helicopter Handling Qualities Data,
  Volume 1: Data Compilation*](https://ntrs.nasa.gov/citations/19800002851).
  **NASA CR-3144.** OH-6A configuration and handling-quality data used as
  aircraft-family context, not measurements of this fictional variant.
- **McAlister, K. W., and Takahashi, R. K. (1991).** [*NACA 0015 Wing Pressure
  and Trailing Vortex Measurements*](https://ntrs.nasa.gov/citations/19920001763).
  **NASA TP-3151.** Finite-wing pressure and trailing-vortex research; its test
  range is not a calibration for this tail's separated or reverse flow.
- **McCroskey, W. J. (1981).** [*The Phenomenon of Dynamic Stall*](https://ntrs.nasa.gov/citations/19810011501).
  **NASA TM-81264.** Unsteady separation, lift overshoot and hysteresis;
  consulted to identify limitations of static airfoil lookups, not evidence that
  a complete dynamic-stall model is implemented.
- **Tan, C. M., and Carr, L. W. (1996).** [*The AFDD International Dynamic Stall
  Workshop on Correlation of Dynamic Stall Models with 3-D Dynamic Stall Data*](https://ntrs.nasa.gov/citations/19960047109).
  **NASA TM-110375.** Dynamic-stall model/data comparison and three-dimensional
  effects; background for assessing model scope and validation needs.
