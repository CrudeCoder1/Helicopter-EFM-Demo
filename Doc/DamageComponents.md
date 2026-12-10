# Damage component map — very early WIP

This maps the declared damage zones to the current custom flight model. A named
collision record, visibility change or successful injected failure is **not**
proof of native collision, projectile penetration, debris or multiplayer behaviour.
The inherited aircraft/collision EDMs are selected runtime assets; the active
editable Blender sources cover added equipment, not the complete aircraft.

The v0.2 selected collision asset partitions existing exterior triangles toward
the engine and main-tank zones, without moving the exterior surface or changing
the inherited contact lines. This improves zone routing, not armor/penetration
simulation. Asset hashes and scope are recorded in
[`AH-6L_Collision.provenance.json`](../Shapes/AH-6L_Collision.provenance.json).
Five extremely thin MAIN partition faces remain numerical-conditioning debt.
They are not necessary for the reproduced post-skid-loss belly fire: the inherited
model and a diagnostic model without MAIN's triangle shell also reproduce it.
Rapid native MAIN damage at belly contact remains unresolved; do not claim that
the updated hit zones fix it or establish realistic crash survivability.

## Zones and effects

Names below are the collision/DCS damage names from `AH-6L.lua`, not literal
aircraft anatomy implied by generic names such as WING or ELEVATOR. Numeric cells
are listed where the custom FM consumes them. Other zones remain DCS-managed
without a dedicated custom numeric-cell consumer.

| Declared names | Custom cells | Visual args | Current custom effect / dependency |
| --- | --- | --- | --- |
| `ROTOR` | 63 | 160 | Full failure latches all 15 main-blade section cells; no separate mass/inertia loss |
| `BLADE_1_IN`, `BLADE_1_CENTER`, `BLADE_1_OUT` | 64,65,66 | 117,116,115 | Root -> centre -> tip at full failure; section-overlap health weights blade-element aerodynamic forces and moments |
| `BLADE_2_IN`, `BLADE_2_CENTER`, `BLADE_2_OUT` | 67,68,69 | 120,119,118 | Same outward-only cascade and section-based aero |
| `BLADE_3_IN`, `BLADE_3_CENTER`, `BLADE_3_OUT` | 70,71,72 | 123,122,121 | Same outward-only cascade and section-based aero |
| `BLADE_4_IN`, `BLADE_4_CENTER`, `BLADE_4_OUT` | 73,74,75 | 126,125,124 | Same outward-only cascade and section-based aero |
| `BLADE_5_IN`, `BLADE_5_CENTER`, `BLADE_5_OUT` | 76,77,78 | 129,128,127 | Same outward-only cascade and section-based aero |
| `WING_L`, `ELEVATOR_L_OUT`, `Line_STABIL_L` | 35,49,47 | 156 | Left skid shell/front/rear contacts; any full failure latches all three |
| `WING_R`, `ELEVATOR_R_OUT`, `Line_STABIL_R` | 36,50,48 | 157 | Independent right skid shell/front/rear contacts; same binary cascade |
| `ENGINE` | 11 | 152 | Core health scales available engine power; zero causes engine-out |
| `ENGINE_R` | 12 | 152 | Compartment damage causes progressive oil loss/starvation effects |
| `FUEL_TANK_F` | 61 | 152 | Main-tank perforation severity and fuel loss |
| `FUEL_TANK_B` | 62 | 150 | Aft-tank perforation severity and fuel loss |
| `TAIL` | 55 | 159 | Whole-boom loss latches 56,57,58,100,79,81; removes tail-surface/TR forces and TR shaft load |
| `TAIL_LEFT_SIDE` | 56 | None | Full tail-drive failure removes powered TR thrust, induced wake and reflected shaft load, not the fin/stabilizer; Lua dependencies may separately deliver blade hits |
| `TAIL_RIGHT_SIDE` | 57 | None | Fin health changes its circulation/forces in the coupled tail solve; Lua dependencies may separately deliver stabilizer/tail-skid hits |
| `TAIL_TOP` | 100 | 166 | Stabilizer and its two endplates share health in the coupled tail solve; no separate endplate cells |
| `TAIL_BOTTOM` | 58 | 166 | Tail skid; no custom isolated impact/support failure model |
| `BLADE_6_IN`, `BLADE_6_OUT` | 79,81 | 166 | Mean blade-zone health changes effective TR solidity in induction/thrust/power calculations and scales disk parasite drag |
| `MAIN` | DCS-managed | 151 | Fuselage zone; no dedicated custom systems consequence |
| `KEEL_OUT` | DCS-managed | 151 | Aft upper fuselage; Lua dependency destroys TAIL; no independent custom fuselage-load failure predictor |
| `FRONT` | DCS-managed | 170 | Canopy zone; no additional custom subsystem failure |
| `COCKPIT` | DCS-managed | 149 | Cockpit zone; no custom avionics/control failure graph |
| `KEEL_CENTER` | 41 | 152 | Full failure removes battery supply; generator/external supply independent; no estimated partial-failure voltage curve |
| `CREW_1`, `CREW_2` | DCS-managed | 205,204 | Crew hit zones; DCS-owned injury/death behaviour needs native testing |
| `PYLON1` | DCS-managed | 205 | Weapon plank; no custom structural loss/mass model |

Shared visual arguments are not independent component health. Argument159 gates
the whole tail in the current exterior model. No Lua damage cell now drives it:
the FM exclusively writes0 while the boom is attached and1 on complete boom loss,
including restoration to0 on explicit repair/start. Partial boom, fin or drive
damage must not hide the whole tail. Fin/drive have no independent hiding animation
in this candidate; their aerodynamic/system effects and Lua dependencies remain.
Argument166 is still declared by several tail parts, without a qualified separate
visibility animation. Blade arguments remain host-owned for partial damage: the
FM asserts complete losses but never unconditionally clears host blade damage.
Native rendering/replication, collider and debris behaviour still require testing.
Do not assign arbitrary new arguments without matching the model and Lua.

## Fuel perforation and observation

Damage to main61 or auxiliary/aft62 latches minor/moderate/severe perforation at
integrities below1, at/below0.70 and at/below0.30 respectively. The existing
gravity-head/estimated-hole model drains only fuel actually in the hit tank.
An empty destroyed auxiliary tank cannot drain the main tank. Normal fuel loading
fills the main tank; the aft tank is supplied separately by the auxiliary loadout.
Unlimited fuel and damage protection suppress leakage without healing holes.
There is no new fuel-spray, self-sealing, pressure-fed leak or ignition model.
Leak strengths are unchanged and remain estimates, not ballistic calibration.

Recorder8 appends independently validated quantities, severity, current leak rates,
cumulative actual leak mass and protection flags for both tanks. The cumulative
losses exclude engine burn, transfer, venting and host fuel-setting callbacks;
they reset on aircraft start, not recording toggles, refuelling or repair. Repair
stops holes without silently restoring escaped fuel or erasing that history.
See [FlightRecording.md](FlightRecording.md). Native tank-cell admission, actual
loaded fuel and sufficient surviving observation time must be demonstrated before
claiming a gunfire leak test passed.

## Contacts, cascades and repair

`FM_Config.lua` declares four suspension contacts, in this order:

| Index | Name | Cell | Side |
| --- | --- | --- | --- |
| 0 | ELEVATOR_L_OUT | 49 | Left front |
| 1 | ELEVATOR_R_OUT | 50 | Right front |
| 2 | Line_STABIL_L | 47 | Left rear |
| 3 | Line_STABIL_R | 48 | Right rear |

The skid helper emits one structure-damage event for each of the affected side's
three cells. The separation helper emits full-failure events for its latched
boom/hub/main-blade cascades. Duplicate callback echoes do not requeue those
failures. The host must actually consume the events; hiding a skid alone does
not establish loss of suspension support.

All finite incoming integrity values are clamped to [0,1] and cannot heal a
previous hit. Non-finite values/invalid cells are ignored. Explicit repair or
aircraft initialization restores integrity and clears wear, latches and pending
events. Rotor-brake/strap damage and exposure are owned by this same damage state,
not inferred from a jump in one blade's integrity. Invulnerability prevents new
brake/strap damage but does not remove physical brake torque or heal old damage.
The existing WIP brake wear rates/thresholds are not recalibrated by this change.

## Aerodynamic damage approximations

- Main-blade root/centre/tip zones provisionally occupy **equal thirds of the
  modeled lifting span**, from the lifting root to the tip. These are not measured
  collision-mesh boundaries. Each of the existing eight aerodynamic stations uses
  its overlap with those zones, so a boundary-crossing station is partly loaded.
  Full root failure removes the blade; centre failure removes centre and tip
  aerodynamic loading but retains the inner stub; tip failure removes outboard
  loading only. Partial integrity scales local loads, not a calibrated puncture,
  drag-rise, crack-propagation or flutter model.
- These section weights feed applied forces, flap/lag aerodynamic moments,
  thrust/downwash input, shaft torque and blade-loading reconstruction once.
  Brake wear is distributed over all three cells to retain whole-blade weakening;
  full strap failure now removes the failed blade's attachment. No wear rate or
  exposure threshold is changed.
- **Inertial dynamics are not a span-loss model.** Shaft inertia, blade mass and
  hinge inertia remain fixed, with the inherited centre-health scaling of lumped
  blade inertial forces retained. Detached structural mass/CG/inertia, asymmetric
  mass imbalance and fragment dynamics still need separate implementation.
- Tail-surface health changes both the circulation equations and section loads.
  An absent surface contributes no circulation/induced influence to surviving
  surfaces; zero force slots preserve recorder ordering. Endplates follow the
  stabilizer. A partial boom hit does not automatically scale every tail force;
  full boom loss removes the complete tail package.
- Tail-drive health above zero does not invent progressive slipping. At zero,
  powered TR thrust, induced wake and main-shaft load are removed. An attached
  unpowered rotor retains the existing disk parasite-drag approximation; there is
  no independent TR spin-down, windmilling or drivetrain debris model, and its
  simplified spin animation stops immediately. Drive failure alone does not
  report physically destroyed blades. TR blade health is an effective-solidity
  approximation, not resolved per-blade imbalance.
- Weapon resistance and structural impact thresholds are **not calibrated** by
  these force changes. Reported weak minigun effects, abrupt cannon destruction
  and excessive survivability in high-speed landings still require native testing
  and calibration. The contact-load crash policy below is a first estimated
  response, not measured crash strength. No projectile-resistance change or
  airspeed-only structural-failure threshold is introduced here.

## Hard landings and crash loads — provisional

Fresh `ed_fm_suspension_feedback` force magnitudes now feed an explicit contact-
load policy once per simulation frame. Front/rear contacts are summed by side;
duplicate callbacks for one contact keep the maximum rather than double-counting.
Samples are consumed, not replayed indefinitely when feedback stops. No DCS
contact force is fabricated, cancelled or replaced by this policy.

Finite force feedback is **not rejected by compression magnitude/sign or unused
integrity metadata**. The former unvalidated `struct_compression <= 0.5` gate is
removed. Null pointers, invalid contact indices and non-finite forces are counted
as rejected; unusable metadata is counted separately without losing a valid
force. A 1 GN numerical force ceiling prevents arithmetic overflow; it is not a
physical strength or admission threshold. Raw compression has no claimed unit
conversion or normalized range until native semantics are verified.

The reference force is the weight of the declared **3,950 lb** maximum gross
mass: approximately **17.6 kN**. These strength/timing constants are **estimated
WIP calibration points**, not helicopter certification data:

| Response | Load ratio | Estimated response |
| --- | --- | --- |
| One skid side, elastic | Filtered side ratio up to 4 | Recoverable demand only; no permanent set or fatigue accumulation |
| One skid side, yielding | Filtered ratio between 4 and 8 | Permanent-set target `(ratio-4)/4`, retained monotonically; support remains until the index reaches 1 |
| One skid side, collapse | Filtered ratio at least 8 | Full side failure through existing structure events |
| One skid side, catastrophic | Raw ratio at least 12 | Immediate full side failure, bypassing the response filter |
| Boom inertial shock | Total contact force/reference force above 6 | Crush rate `((ratio-6)/4)^2 / 0.08` per second; ratio 10 takes 0.08 s |
| Boom catastrophic shock | Total ratio at least 14 | Immediate whole-boom failure |

### Elastic response, permanent set and collapse

The native spring/damper suspension in `FM_Config.lua` is unchanged and remains
the **only** owner of ground-contact forces and travel. This damage observer does
not add a second spring, inject/cancel forces, move the mesh or infer measured
leg displacement from the unqualified compression field.

Side load is relaxed toward the fresh force ratio with a **0.025 s** time constant
using an exact exponential step. `elastic_ratio` is that filtered ratio divided
by 4, capped at 1: a **dimensionless recoverable demand proxy**, not metres of
deflection or a validated material strain. It decays on unloading, including when
there is no fresh contact sample. A sub-yield pulse never consumes permanent
structural life merely because it repeats or lasts longer.

Beyond yield, the contact-set envelope above is mapped into the permanent index.
Only a target above existing permanent set adds contact damage. Unloading does
not heal it; repeating the same load after settling does not invent extra fatigue
or constant-stress creep. A stronger overload can increase set toward collapse.
This is an estimated hardening-envelope approximation, **not** a complete
elastoplastic stress/strain, fatigue, damper or deformable-skid solver. The 4/8/12
ratios replace the earlier estimated 1.5/3/5 time-integrated failure policy;
neither set of numbers is a measured 369FF strength limit.

Existing projectile integrity lowers available strength, with a 25% strength
floor for this simplified predictor. Permanent indices are monotonic; elastic
loading alone does not require repair, whereas retained set does. Partial set is
recorded without bending the mesh or reducing native support before collapse.
Forward speed alone never triggers failure.
Missing suspension feedback does not prove absence of a body collision; the
restricted fallback below covers abrupt ground arrests. Full skid failure uses the existing shell
plus both-contact cascade and structure events. Full boom failure uses its
existing tail-surface/drive/TR cascade. DCS must consume those events and remove
the native support/collider; offline tests do not establish that behaviour.

Initialization and explicit repair reset crush and queued samples; invulnerability
prevents new crush without healing existing damage. Damage-cause-disabled builds
do not progress this policy. Physics revision **16** identifies this candidate's
component/impact changes; the native yaw-observer schema is unchanged.

### Abrupt ground-arrest fallback

The previously unused public world-state callback now supplies **ground-relative
world velocity and position**, not wind-relative body airspeed. Fresh world and
surface callbacks are required in each frame. The fallback requires:

- A valid stationary local terrain plane (upward normal at least 0.7, terrain and
  object surface heights within 0.05 m). Walls, elevated objects and moving decks
  are deliberately unsupported by this inference, not guessed.
- Body-origin clearance from -0.5 to **2.0 m**, with the preceding sample no higher
  than 2.5 m. These are provisional model-origin gates, not skid-height readings.
- Downward normal speed initially **above 2 m/s**, with an abrupt arrest of at
  least **3 g**. Mere descent, fast horizontal travel, a gentle landing or an
  airborne manoeuvre is insufficient. Smooth low-altitude flares remain excluded
  by the acceleration gate; extreme near-ground manoeuvres still need flight tests.
- Valid steps no longer than 0.1 s; coherent mass, surface normal/height and
  position changes. Missing/stale inputs, teleports and protection transitions
  break the inference history instead of becoming artificial impacts.

Accepted arrests contribute estimated dissipated **closing** kinetic energy above
the 2 m/s detector allowance. Upward rebound is not charged again. The first
`reference weight * 0.115 m` per side (~**2.02 kJ**) is treated as recoverable/
damped absorption, not permanent damage. This allowance is spent **once across
the whole inferred episode**, not refreshed on every physics frame. It renews
for a separate episode after more than 0.2 s without a qualifying arrest. Residual
permanent damage does not reset between episodes. The boom receives twice this
elastic allowance (~4.04 kJ) before inferred energy adds structural damage, so
an otherwise absorbed landing does not automatically damage the tail instead.

After this allowance, provisional work budgets are
`reference weight * 0.115 m * 4` per skid side (~8.1 kJ), and
`reference weight * 0.115 m * 30` for the boom (~60.6 kJ). These are **simulation
estimates**, not material/crash test results. Measured side loading distributes
the inferred dose when available; absent localization splits it evenly, which
does **not** claim which physical part struck the ground. Existing integrity
reduces strength as above. For each structure, the larger of the contact-load
and inferred-energy increments is used, not their sum for the same frame.

The fallback only changes damage state/events: no inferred force is injected into
DCS physics. It is not a general collision detector, deformable airframe or
full-body crash-energy solver. Its restricted surface/clearance envelope and
budgets require exact-candidate native testing and calibration.

### Persistent impact evidence

Impact publisher schema **3** retains accepted/raw peaks and fresh-frame force
integrals, callback received/accepted/rejected counts, raw compression/validity,
inference validity/reason, body-energy events and runtime damage protection. It
adds recoverable load demand, contact-set envelopes, skid response stages and
per-side current-episode energy. Recorder revision 5 appends these ten fields
after all original 72 fields, leaving prior evidence positions unchanged.
Last progression-path flags distinguish contact loading, body inference or both;
they are not a complete native collision/projectile cause ledger. Persistent
counters/peaks reset with explicit initialization/repair, not recording toggles.
Transient inference history is also invalidated by missing inputs or discontinuity.
See [FlightRecording.md](FlightRecording.md).

An additional **observation-only** ground-contact publisher schema1/recorder6
captures full force/point tuples and raw ground-motion inputs, with explicitly
unqualified directional/slip/work hypotheses. It does not change this damage
policy or implement scraping/shear/snags. See
[GroundContactObservation.md](GroundContactObservation.md).

This is **not** a six-degree-of-freedom crash-energy model, deformable legs, ground
abrasion, detached-mass/inertia update or a new ray-cast tail-strike detector. A
direct tail/boom strike still depends on DCS collision damage callbacks; severe
skid-transmitted ground shock or qualified inferred body arrest can additionally break the boom. Moving-deck, wall,
uneven-terrain, low-speed tail strikes and contact units/timing need exact-host
flight tests. Thresholds must be adjusted from controlled landings and recorded
contact loads, not solely to make a chosen forward speed fatal.

## Rotor integrity and planned failures

The DCS main-rotor integrity output is the mean of its 15 declared section health
values, bounded by hub health. The TR output is the mean of its two blade-zone
health values, bounded by boom health. These are **equal-section structural
reporting approximations**, not area/mass-weighted aerodynamic efficiencies or a
new span-loss model. Engine-side drive disconnection does not destroy rotor blades
or force these outputs to zero. Native presentation still needs verification.

Mission-editor failure IDs now match the FM dispatcher:

| ID | Effect |
| --- | --- |
| `engine_core_failure` | Engine core fails |
| `engine_oil_leak` | Full compartment oil leak |
| `main_drive_disconnect` | Engine/rotor coupling disconnects; rotor is not seized |

Legacy `engfail` remains an alias for core failure. Legacy `rotor` means the
simplified **main-drive disconnection**, not physical blade loss. Unknown IDs are
ignored. Scheduled delivery of these failures in DCS remains a native test gate;
offline dispatcher tests do not prove mission-editor timing or UI behaviour.

## Observation and acceptance limits

- `AH6L_DMG_HIT_COUNT` counts formatted callbacks, not individual bullets; cascade
  echoes and protected callbacks can also increment it. It now resets on explicit
  initialization/repair. Physics17 adds separately classified callback outcomes
  and all41declared-zone health/counters (recorder7); see [BattleDamage.md](BattleDamage.md).
  This remains sampled accounting, not a lossless cause ledger or ballistic model.
- The recorder's `engine_status_pristine` is not an all-airframe-health flag: it
  now includes skid/boom set and shell health, but does not cover every surface,
  contact or tank zone. Elastic demand alone is not damage. See [FlightRecording.md](FlightRecording.md).
- Suspension feedback now drives the provisional contact-load policy above, not a
  calibrated impact-energy/structural model. Damage resistance values are not
  verified projectile penetration or crash-energy thresholds.
- No custom detached-structure mass/CG/inertia accounting, self-sealing/fire spread,
  internal fragmentation, general electrical/control damage graph or full debris model
  is implied by this map.
- Native collision removal/fit, hard landings/strikes, scheduled failures, repair
  presentation and multiplayer consistency require actual simulator tests on the
  exact candidate. The map and offline tests do not grant flight acceptance.

Engine/rotor exceedance policy is unchanged; see [DamageModel.md](DamageModel.md).
