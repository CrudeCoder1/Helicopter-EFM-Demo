# Damage candidate testing protocol

For the **physics20 / recorder8** v0.2 beta candidate; it requires a separately
authorized matched deployment before native testing. Deployment is not flight approval.
This tests the complete current runtime, including earlier engine/rotor, component
damage, oil-warning and ground-observer work. Projectile resistance and ground
strength were **not retuned** in the latest change. Do not expect minigun/cannon
survivability to have been recalibrated.

## Before each session

- Keep the trial ID supplied with the installation and note the DCS version,
  aircraft variant, mission, fuel/loadout/mass, wind and surface. Do not update or
  edit installed module files during this trial. No personal bindings/settings
  need to be replaced. Use normal damage-enabled conditions, not invulnerability;
  verify protection from the capture as well as mission settings.
- Use a fresh aircraft for each destructive case. Start on a flat, unobstructed
  apron, light/no wind, with a repeatable loadout. Do not combine weapon and landing
  damage in one test. Existing damage is never cleared by toggling recording.
- Recording default: **LCtrl+LAlt+D**. Marker default: **LCtrl+LAlt+M**. Your custom
  bindings take precedence. Record10seconds before and at least15seconds after
  each event when possible; leave time between events and note their order.
- Toggle recording **off before mission exit**. Before the next capture, preserve
  `Logs/AH6L_EFM_Debug.csv` under a unique test name outside the module and retain
  its matching `Logs/AH6L_Yaw_*.csv`. The debug filename is reused. A video or
  screenshots help locate shots and visual changes; a DCS track is supplementary,
  not guaranteed deterministic reproduction.
- Send the raw CSVs, not just spreadsheet screenshots. Tell us which test/marker
  each file covers. You do not need to inspect hundreds of columns yourself.

## Session1 — healthy baseline and recording (required first)

1. **H1: hot start, ground, 1–2minutes.** Start recording before movement. Verify
   controls, engine/rotor indications, electrical/radio operation, oil readout and
   cautions. Note any warning and the actual N1/rotor/pressure/temperature at that
   time rather than dismissing it as a damage fault.
2. **H2: hover and short circuit, 3–5minutes.** Hover, gentle yaw/translation, short
   cruise and normal landing. Stay within normal operating limits; no prolonged
   maximum-power/exceedance test is needed. Check handling, rotor-brake behaviour
   during an ordinary shutdown, and absence of new unexplained power loss.
3. **H3: separate cold start.** Normal battery-powered start and shutdown. If using
   the modern cockpit, check both MFDs, TGP/video, radio/audio/ADF and normal controls
   that matter to your usual flying. Note untested features explicitly. Restart
   the mission once and confirm no stale damage/warnings/counters carry over.

**Recording review:** expected physics20, recorder8; callback schema1 with
`callback_snapshot_valid=1`; ground schema1 with `ground_snapshot_valid=1` on normal
samples. Ground `qualified=0` is **intentional**, not a failure. After a fresh start
the callback counters should be0 until callbacks actually arrive. Unexpected
callbacks must be retained for investigation, not deleted to make a clean baseline.
The existing engine-status `pristine` flag is not an all-airframe health certificate.
Fuel schema1 should have `fuel_snapshot_valid=1` after the first normal fuel update;
check `fuel_main_kg`/`fuel_aft_kg` against the actual loadout rather than assuming
the auxiliary tank contains fuel. Confirm `fuel_unlimited=0`/`fuel_protected=0`
for leak testing. Prior installed physics17/recorder7 cannot supply these fields.

Stop here and report if startup, controls, buses, recording or normal flight have
regressed. Keep the capture and exact symptom; do not troubleshoot by editing DLLs.

## Session2 — controlled weapon damage (highest damage priority)

Use one controlled attack per fresh target/capture. A second human shooter is
preferable when practical; an AI shooter is acceptable if its behaviour is noted.
Use a mission you control, and document the actual attacking platform, gun and
ammunition. Do not assume every tracer hits or every callback represents a round.

| Test | Setup and action | Record/observe |
| --- | --- | --- |
| W1 — minigun | Stationary target; choose a repeatable range (e.g.300m) and side aspect. Mark, fire one short burst at the central fuselage, cease fire and wait. Repeat on a **fresh** target at least twice with the same setup | Actual aim area, range/aspect, burst duration, visible impacts and delayed effects; engine response, oil/fuel and electrical indications |
| W2 — cannon | Fresh target, comparable geometry/range, known cannon/ammunition. One short controlled attack, not continuous fire until destruction; repeat fresh if useful | Same evidence as W1. Do not equate equal burst duration with equal rounds or delivered energy |
| W3 — tail | Fresh target, attack fin/drive/boom area in separate short cases if aiming allows. Stop after a visible change | Tail appearance, yaw/handling if already flying, tail-rotor drive and surviving surfaces; note if several parts disappear together |
| W4 — main rotor | Optional fresh target, short rotor-area attack where practical; keep clear of unrelated fuselage hits | Partial versus complete blade presentation, which blade/section is affected, any later change. A missed rotor shot is not evidence of missing routing |
| W5 — fuel | Fresh parked target with known main fuel; separately repeat with an actually loaded auxiliary tank. Short tank-area attack, cease fire and observe for1–3minutes if the aircraft survives | Main61/aft62health, loaded quantity, severity, per-tank leak rates and cumulative lost mass; note other damage and normal engine burn |

For W5, require valid fuel snapshots and a confirmed tank-health reduction. A
loaded hit tank should lose integrated `fuel_main_lost_kg`/`fuel_aft_lost_kg` with
positive rate while fuel remains; an empty perforated tank should have severity
but zero actual leakage. Engine burn, transfer and venting are not leak mass.
Record any refuelling/reloading and use the affected tank's quantity indication.
Immediate destruction or no tank-cell hit makes a sustained leak test inconclusive,
not a reason to retune every fuselage hit into a tank puncture.

Do not try to fly a destroyed parked aircraft merely to force a result. For an
airborne damage case, establish a separate healthy baseline and safe simulator
altitude first; terminate after loss of control. External view/video should cover
the pre-hit state and at least a few seconds after the last hit.

**Review after capture:** compare `callback_received/invalid/protected/unchanged/
reduced`, per-zone `callback_c<number>_count/reduced/integrity`, and separate engine,
oil, fuel/handling evidence. Counts persist between samples, but only the latest
receipt detail survives. Child health can fall through dependencies without a
separate incoming callback. Record unexpected broad destruction; do not infer
that it was one bullet or silently attribute it to the last displayed receipt.

Success here means interpretable hit-routing/consequence evidence, **not** a
preselected number of rounds to kill. No callbacks alone does not prove a mesh
defect. See [BattleDamage.md](BattleDamage.md) for field meanings and limits.

## Session3 — battery consequence (conditional, parked only)

This case is meaningful **only if the capture confirms battery cell41integrity=0**.
A fuselage hit or dark cockpit alone does not prove battery-only damage. If other
systems are hit, label the result mixed/inconclusive; do not claim isolation.

1. On an intact parked aircraft, briefly compare normal battery-only power and
   generator-supplied power, then restore the normal configuration. Mark changes.
2. On a separately damaged parked target with confirmed cell41loss, note whether
   the running generator still powers the buses. Battery availability should be0;
   generator power should not disappear merely because the battery is destroyed.
3. Only while safely parked, select the normal battery supply with generator off:
   with no external source, DC/inverter/radio supply should be lost. Starter cannot
   engage through a dead bus. Do **not** perform this switch-off test in flight.
4. If ordinary mission ground power is available, selected connected external
   power should independently supply the buses. Do not alter personal exports or
   use injected callbacks to manufacture this test. External power is optional.

Partial cell41health above0should retain the previous battery model; no linear
voltage sag is expected. Battery availability and source-selector position are
different: an available battery need not be selected. Bus voltage comes from
`callback_dc_bus_v`; battery availability from `callback_battery_available`.

## Session4 — visual ownership and reset (repair is secondary)

- Use W3/W4captures to inspect partial blade and independent tail damage. Partial
  boom/fin/drive damage must not hide the entire tail; actual whole-boom loss must
  remove it together with tail-surface/TR forces and shaft load. There is no new
  independent fin/drive hiding animation. Host partial blade damage must remain
  visible rather than being cleared by an intact whole-boom latch.
- **Required reset:** take a fresh aircraft/restart after damage. Confirm healthy
  visuals, restored battery availability and reset callback context/counters.
- **Optional ground-crew repair:** if supported in the chosen mission, request a
  normal repair on a damaged aircraft. Record request/completion and whether DCS
  actually invokes repair (counters/health reset), then inspect visuals and buses.
  No delivered repair callback means callback delivery is untested, not proof the
  FM reset function failed. Do not edit the installation to simulate a repair.

Native repair rendering is specifically pending: the FM restores its dedicated
whole-tail gate on repair but still releases host-owned blade arguments to DCS.

## Session5 — ground-contact qualification/regression (separate healthy aircraft)

This is still an **observation-only** directional/slip/work experiment, not new
abrasion/snag damage. Keep normal vertical landing tolerance as a regression.

1. **G1:**20seconds stationary on flat terrain. Mark a slow forward slide, stop,
   then a slow backward slide. Use very low ground speed initially, not a crash.
2. **G2:** separate left/right translations and gentle loaded yaw, with pauses and
   markers. Note wind, heading and visible contact state.
3. **G3:** repeat a short stationary/forward case at about90degrees different
   heading. A separate wind-at-rest comparison is useful if readily available.
4. **G4:** normal and moderately firm aligned vertical landings on fresh aircraft.
   Increase severity only after reviewing earlier captures. Stop when permanent
   set/collapse occurs; do not repeatedly test on an already weakened skid.
5. High-speed bumps/slides, one-skid/slope and rough-surface cases are optional
   later captures, not the first qualification step. Record actual surface and
   motion; no prescribed forward speed is expected to cause failure.

Inspect raw vectors/points, callback ages/order, source freshness, coherent peaks,
power signs and candidate validity. `candidate_valid=1` means guarded arithmetic
under a hypothesis; `qualified` remains0. Ground speed, wind-relative airspeed,
reaction force, attachment stress and shoe wear must not be conflated. Details:
[GroundContactObservation.md](GroundContactObservation.md).

## Report and stop conditions

For each case send:

```
Trial ID / DCS version / cockpit variant:
Test ID and aircraft fresh or already damaged:
Mission, fuel/loadout, wind, surface:
Shooter/weapon/ammunition/range/aspect/burst (weapon cases):
CSV filenames and marker order/times:
Expected / observed / warnings or crash:
Video/screenshots and untested features:
```

Stop and preserve evidence for a crash, unexplained control/power loss, missing
or invalid recorder blocks, severe stutter, unexpectedly restored damage visuals,
or normal landings newly causing failure. Report before further destructive tests.
For rollback, close DCS and ModelViewer and ask to restore the retained previous
trial; do not mix old DLLs with new Lua. Rollback/deployment is a separate guarded
operation, not an automatic consequence of a failed test.

User flight feedback must name the tests actually completed. A successful build,
one good landing or clean recording does not approve all weapon resistance,
multiplayer, repair, debris/colliders or native services. No release package is
approved until the exact installed candidate has explicit scoped user acceptance.
