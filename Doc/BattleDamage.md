# Battle damage — routing and observation candidate

Physics revision **17** added battery-zone consequences and damage callback
diagnostics, and stops the separation writer from clearing host-owned damage
visuals. It does **not** change projectile resistance, `critical_damage`, collision
meshes, dependency cells, engine/rotor exceedance rules or ground-contact strength.
Offline tests do not establish native hits, rendering or realistic survivability.

The **physics18 / recorder8** follow-up made whole-tail visibility an
exclusive FM complete-boom-loss gate and appends fuel-loss observations. It does
not change weapon resistance, dependencies, leak strengths, engine/rotor policy,
landing tolerance or model bytes. The current **physics20 / recorder8** beta also
includes the fuel/engine updates described in [FuelAndEngine.md](FuelAndEngine.md)
and the exterior-zone asset described in [DamageComponents.md](DamageComponents.md).
Those later changes do not establish realistic belly-contact survivability.
Exact release-candidate flight acceptance remains separate from development tests.

## What changed

- Full failure of declared battery cell **41** (`KEEL_CENTER`) removes the battery
  as a power source. With no generator/external supply the DC, inverter and radio
  buses lose power and the existing starter voltage gate prevents engagement.
  A running generator or selected live external supply still works independently.
  Any integrity **above zero** keeps the previous battery model: no invented
  proportional voltage loss, short circuit, fire or generator failure. This is a
  provisional open-circuit consequence, not an internal battery ballistics model.
  Protection blocks new damage; explicit repair/start restores availability.
- Whole-tail argument159 is **FM-owned only**. All three former Lua owners
  (boom55, drive56, fin57) now have empty animation lists. The FM writes0until
  complete boom loss, then1, restoring0on explicit repair/start. This prevents
  partial boom/fin/drive damage from hiding an otherwise attached tail. Fin and
  drive still have independent physical consequences, but no new independent
  hiding animation is claimed. The blade writer remains loss-only and preserves
  DCS-provided partial blade damage. No new mesh/argument is invented; native
  debris, collider and replication behaviour remain unqualified.
- Incoming callbacks have resettable admission accounting, separate from internal
  impact, rotor-brake and engine wear. The old formatted-callback counter now also
  resets on explicit repair and all starts. No callback is called a bullet.

## Recorder revision 7 — retained callback block

Both existing CSVs append **142** fields after all **291** revision-6 fields:
**433** engine-status block fields at that revision; **788 debug / 509 yaw columns** overall. All
prior columns retain position. Existing native yaw schema1, impact schema3 and
ground-observer schema1 are unchanged. Older captures do not contain these fields.

New fields have prefix `engine_status_callback_`; parameters use `AH6L_DCB_`.
Global fields, in this order:

| Suffix | Meaning |
| --- | --- |
| `schema`, `seq`, `snapshot_valid` | Schema1, negative-during-publication/positive-after sequence, independent finite/range/sequence validity |
| `received` | All calls to the public `ed_fm_on_damage(cell, integrity)` boundary |
| `invalid` | Invalid cell or non-finite integrity; no admission |
| `protected` | Valid formatted callbacks blocked by invulnerability |
| `unchanged` | Valid unprotected callbacks with no direct-cell decrease, including duplicates, higher-integrity echoes and healthy/clamped values |
| `reduced` | Valid unprotected callbacks whose direct cell decreased synchronously; not a count of projectiles or all cascade children |
| `last_cell`, `last_raw`, `last_raw_valid` | Last incoming cell and unclamped integrity; unavailable non-finite raw becomes0 with valid0. Invalid cell remains visible |
| `last_before`, `last_after` | Direct-cell health immediately before/after admission; both0 for invalid cell |
| `last_result` | 0 no callback,1 invalid cell,2 invalid integrity,3 protected,4 unchanged,5 direct decrease; invalid input takes precedence over protection |
| `last_time_s`, `last_time_valid` | Available FM simulation clock at receipt, not exact projectile/host collision time; invalid becomes0 with valid0 |
| `last_clamped` | Finite raw was outside[0,1], including rejected/protected callbacks; does not imply it was applied |
| `battery_available`, `dc_bus_v` | Current modeled battery availability and DC bus voltage,0..28V; availability alone does not mean the battery switch is selected |

Then, for each numeric cell below, three fields in order:
`c<number>_count`, `c<number>_reduced`, `c<number>_integrity`.

```
0,3,10,11,12,35,36,39,41,47,48,49,50,55,56,57,58,61,62,63,
64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,81,86,90,91,100
```

These are the **41 declared aircraft zones**, not an inspection of a proprietary
collision mesh. Names/numbers are pinned in `Diagnostics/DamageCallbacks.h` and
checked against the aircraft declaration by the public tests. Other valid numeric
cells still contribute to global counters/last receipt. `count` includes all
callbacks to that valid cell, including invalid raw integrity and protection;
`reduced` counts only its direct decreases. `integrity` is the current custom cell
state, including internal cascades, **not** a projectile-only attribution or a
replacement for separate engine-system health/wear fields.

`received = invalid + protected + unchanged + reduced`. A root hit may lower three
blade cells while counting one incoming callback. If DCS subsequently echoes those
child cells, those are additional incoming callbacks, potentially unchanged. No
synthetic projectile or internal-failure callback is added to make counts match.

The new transaction has its own `callback_snapshot_valid`; a missing publisher,
non-finite read, invalid counter/range or publication race invalidates it without
fabricating an engine or ground-observer fault. The snapshot publishes after the
existing electrical update each simulation step and on start/repair. Last receipt
and per-cell counters persist between samples and recording toggles; start/repair
clears them. This is **not a lossless event ledger**: multiple callbacks between
cockpit samples retain counts/final state but only the latest receipt details.
It is not an atomic snapshot with older engine/ground fields or a thread-safety
guarantee for undocumented native callback scheduling. Runtime cost needs testing.

## Recorder revision8 — fuel observation follow-up

Both CSVs retain all433existing block columns and append15fuel fields:448block
fields,803debug /524yaw columns overall. Fuel schema1 has independent sequence,
finite/range validity, actual tank quantities, perforation levels, current rates,
integrated leaked mass and protection flags. Empty damaged tanks are distinguishable
from loaded leaking tanks and unavailable publishers. Leak strengths are unchanged.
See [FlightRecording.md](FlightRecording.md) for field order, units and lifecycle.
Neither a fuel-cell health decrease nor visible fire alone proves actual leakage.

## How to investigate weapon resistance

Use the staged [testing protocol](DamageTestProtocol.md) for baseline, weapon,
battery, visual/reset and ground-contact cases, including a report template.

After a separately authorized matched trial deployment, use a fresh target, short
baseline and one controlled attack per capture. Preserve shooter/weapon/ammunition,
range, aspect, burst duration, impact area and external video/event context. Mark
the attack and stop recording before exit. Compare per-cell callback counts,
direct reductions, health and system consequences, not just visible smoke or
whether the aircraft is still airborne. The old installed build cannot supply
these new fields. See [FlightRecording.md](FlightRecording.md) for controls.

No callbacks does not by itself prove a collider defect: misses, protection,
collision geometry, host routing and capture timing remain alternatives. Callback
count is not bullet count; integrity alone supplies neither projectile identity,
energy, penetration depth nor hit location. Do not bypass this public interface
using unqualified old SDK/internal exports. Resistance/dependency/collider changes
need separate native evidence; compilation does not calibrate minigun versus cannon
survivability. Multiplayer, debris/collider removal and repair rendering also
remain pending exact-candidate native checks.
