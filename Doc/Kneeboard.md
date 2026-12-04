# Default kneeboards

The eight supplied pages use a shared dark background, white body text, cyan
headings and amber cautions. Open the normal DCS kneeboard and use its page
controls. Personal DCS pages/bindings are not modified by this module.

| Page | Subject |
| --- | --- |
| 1 | Condensed checklist; cutoff-first cold start; hot-start avoidance; shutdown |
| 2 | ARGUS route, electrical/GPS power, initial target and map views |
| 3 | ARGUS menu chords, zoom, PLAN and AUTO range |
| 4 | ETA/ETE, NEXT/ROUTE time and automatic waypoint sequencing |
| 5 | Facilities/INFO, TACAN and ARC-182/ARC-210 received-bearing overlay |
| 6 | Trimble controls, browsing and two-press direct-to |
| 7 | Trimble present-position/coordinate USER points and session memory |
| 8 | Trimble draft/save/activate, protected active-route edits and plan actions |

## Navigation instructions describe this implementation

These are **DCS-adapted controls**, not authentic ARGUS/Trimble firmware manuals.
The instructions follow the aircraft's [ARGUS controller](../Cockpit/Scripts/ARGUS7000/core/ArgusNavigation.lua),
[shared device integration](../Cockpit/Scripts/ARGUS7000/device/ARGUS7000_Device.lua),
[time presentation](../Cockpit/Scripts/ARGUS7000/core/NavigationPresentation.lua),
[Trimble receiver](../Cockpit/Scripts/TNL3100/core/TrimbleReceiver.lua) and
[front-panel power/input adapter](../Cockpit/Scripts/TNL3100/device/TNL3100_Device.lua).

- **One active GPS route:** Trimble browsing, USER edits and saved drafts do not
  replace it. The second DCT press activates a direct-to/plan. Automatic waypoint
  sequencing may still advance the active point while browsing Trimble; only the
  documented ARGUS pause conditions/MAN mode suspend that sequencer.
- **Separate meanings of AUTO:** AUTO map range changes zoom; AUTO waypoint
  sequencing advances the active GPS point. Closing the ARGUS menu/INFO resumes
  eligible sequencing; the final point never wraps.
- **Separate time scope:** ROUTE / GPS END uses the remaining GPS route, even
  when TACAN main guidance is selected. Time uses current groundspeed; received
  TACAN slant range is not silently replaced by a GPS distance. ADF has no range
  or ETA of its own.
- **Two ADF-capable radio selections:** ARC-182 DF and ARC-210 ADF feed the
  independent pointer; the [source selector](../Cockpit/Scripts/Radios/ADFSource.lua)
  resolves both-selected cases using ICS selection, not reception quality. Menu
  AUX+ENR toggles either radio overlay, not just TACAN. Missing reception while
  DF/ADF is selected does not fall back to TACAN. Native backend/reception is
  required; these are V/UHF bearings, not LF/MF NDB navigation.
- **Editing is staged:** USER coordinates use degrees/decimal minutes. USER
  points, stored plans and active routes are snapshots, not live links. Saved
  users/plans survive a unit power cycle, not a new mission. The 100-user,
  20-plan, 64-point limits are this implementation's limits.

Only kneeboard copy/artwork is changed by this refresh; it does not alter the
navigation algorithms or native compatibility gates. Pure-Lua workflow tests
exercise the documented controls, but do not prove simulator input delivery,
native radio reception or VR readability. Retest the selected pages in DCS.

## Editing / re-rendering

See [asset instructions](../Assets/README.md#default-kneeboards). Editable copy,
palette and checklist SVG live in `Assets/Source/Kneeboard/`. Ordinary module
builds use the selected textures without Pillow or authoring fonts. Renderer
output, font/source hash receipts and visual review captures stay in the external
workdir, not in the delivery runtime or Git.
