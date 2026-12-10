# Ground-contact qualification recorder — observation only

The schema1/recorder6 implementation below remains unchanged. The later
physics17/recorder7 battle-damage candidate appended a separate callback block;
its total CSV widths are listed in [BattleDamage.md](BattleDamage.md). The original
observer-only trial and historical widths below are not retroactively relabelled.

This candidate adds **measurements and labelled hypotheses, not new damage**.
It does not change skid strength, shoe wear, suspension/friction, aerodynamic
forces, protection, repairs or supported-host gates. Physics revision remains
**16**; ground-contact publisher schema **1**, recorder block revision **6**
identify the added observation layer. The changed DLL still needs its own trial.

## Record and interpret

Use the existing Debug Readout recording/marker bindings; stop recording before
mission exit and preserve each fixed-name CSV before overwrite. Both CSVs append
**209** ground-contact fields after the existing **82** engine-status fields:
291 fields in that appended block, **646 debug / 367 yaw columns** overall. Prior
columns stay in place. This does not turn cockpit sampling into a full physics-
frame trace; short events and callback ordering between samples can be missed.

Every field below has prefix `engine_status_ground_`. Parameters use `AH6L_GC_`.
Global fields precede contact fields `c0_` through `c3_`: left front, right front,
left rear, right rear, matching the existing suspension configuration.

**Always inspect three different concepts:**
- `snapshot_valid`: complete, finite/range-checked observation publication with
  the same positive sequence before/after Lua sampling; not input qualification.
- Per-contact `candidate_valid`: fresh inputs and arithmetic/numerical guards pass
  under the explicitly stated hypothesis; not proven native force/point meaning.
- `qualified`: **always 0** in schema 1. No new observation feeds damage or forces.

`engine_status_valid` still describes the earlier engine/impact block. An absent,
incomplete or invalid new observer block flags its own `ground_snapshot_valid=0`
instead of inventing an engine fault. Non-finite new reads become zero with that
separate invalid flag. Negative or changed observer sequence also invalidates
only the observation transaction. This is not an atomic snapshot of all aircraft
fields; the native yaw recorder retains its separate sequence checks.

## Global fields (49)

| Fields | Meaning |
| --- | --- |
| `schema`, `seq`, `frame`, `time_s`, `dt_s` | Schema 1, publication/frame counters, FM time and step; sequence is negative during publication and positive afterwards |
| `snapshot_valid`, `qualified`, `hypothesis` | Coherence/arithmetic-publication availability, unqualified=0, hypothesis ID=1 |
| `source_mask` | Fresh callbacks in this observation interval: world=1, body=2, surface=4; not a contact or damage mask |
| `raw_mask` | Finite groups: world velocity1, position2, quaternion4, angular rate8; body velocity16, angular rate32, wind64; surface normal128, heights256, CG512. Finite does not mean present/fresh: also inspect source/age/order |
| `world_age`, `body_age`, `surface_age` | Observation-frame intervals since latest callback; 0 current, >=1 stale, -1 never seen |
| `world_order`, `body_order`, `surface_order`, `bad_contact_count` | Monotonic callback order and null/bad-index contact accounting; order is not a clock time |
| `protected` | Actual existing FM damage-protection state; observations continue while protected |
| `body_vx/vy/vz`, `body_ox/oy/oz`, `wind_x/y/z` | Raw DCS body forward/up/right velocity, angular velocity and wind, before aerodynamic-axis conversion or wind subtraction |
| `world_vx/vy/vz`, `world_px/py/pz`, `world_ox/oy/oz` | Raw world velocity, body position and angular velocity; nominal API units m/s, m, rad/s |
| `qx/qy/qz/qw` | Raw world-state orientation quaternion; candidate interpretation must be verified |
| `normal_x/y/z`, `terrain_h`, `surface_h`, `surface_type` | Raw centre-under-aircraft world surface inputs; numeric type is not a verified material classification or per-contact normal |
| `cg_x/y/z` | DCS body CG coordinates from the existing mass state; metadata, not a guessed gear attachment |

Callbacks are stamped for the next `sample` interval. `age=0` means received
since the previous observer sample, **not** proof that a native force and velocity
represent the same physical instant. This data is intended to establish any
phase offset instead of hiding it. Counters reset on explicit init/repair.

## Contact fields (40 per contact)

| Suffix after `c0_`, etc. | Meaning |
| --- | --- |
| `received`, `frame_count`, `order`, `age`, `raw_mask` | Lifetime/interval call counts, latest callback order/age, finite flags: force1, point2, compression4, integrity8, wheel-speed16 |
| `raw_fx/fy/fz`, `raw_px/py/pz` | Latest native force vector and application-point tuple, unconverted; suspension frame/origin is **not yet qualified** |
| `raw_compression`, `raw_integrity`, `raw_wheel_speed` | Latest native metadata, unconverted. Invalid metadata is zero with its raw-mask bit cleared; no invented compression or wheel-speed units |
| `peak_n`, `peak_order`, `peak_mask`, `peak_fx/fy/fz`, `peak_px/py/pz` | Retained maximum finite resultant and its coherent force/point tuple. Components/points never stitched from different callbacks; invalid peak point remains flagged |
| `candidate_valid`, `candidate_reason`, `candidate_loaded` | Fresh/numerically available calculation, reason code, positive candidate normal reaction >1 N |
| `candidate_normal_n`, `candidate_long_n`, `candidate_side_n` | Hypothesized support, terrain-plane longitudinal drag and lateral load; not qualified attachment stresses |
| `candidate_slip_long_ms`, `candidate_slip_side_ms` | Hypothesized contact-point terrain-relative velocity; not airspeed |
| `candidate_signed_power_w` | `-Ft dot vt`; negative values are retained as sign/timing diagnostics, not charged as positive work |
| `candidate_work_j`, `candidate_distance_m` | Cumulative candidate positive resisting work and tangential distance, integrated once per fresh loaded interval; **not measured shoe loss or structural absorption** |
| `candidate_drag_impulse_ns`, `candidate_side_impulse_ns` | Signed cumulative candidate tangential impulses; cancellation is possible, not per-axis peak load |
| `candidate_origin_mx_nm/my_nm/mz_nm` | Hypothesized `point cross force` about body origin; NOT strut-attachment stress or an injected aircraft torque |
| `negative_power_samples` | Fresh loaded intervals whose candidate signed power is negative beyond numerical tolerance |

No new physical range gate is imposed on existing contact-force admission.
Invalid point/metadata blocks only derived hypotheses as appropriate. A finite
force still reaches the unchanged damage policy. Latest tuples persist with age;
their work is never replayed without fresh source and contact callbacks. Repeated
callbacks keep the latest tuple for candidate integration and a separate maximum
resultant tuple for peak observation; no sum of duplicate work. This is a selected
sample quadrature, not a recovered exact native contact impulse/work history.

## Candidate hypothesis 1 — intentionally unqualified

The calculation assumes force/point are in local DCS axes, body velocity refers
to the body origin, point is relative to that same origin, the quaternion is an
active body-to-world rotation, and terrain is stationary. It uses:

```
vpoint = raw_body_velocity + raw_body_omega cross raw_point
nbody = inverse_rotate(normalize(quaternion), normalize(world_normal))
Ft = F - (F dot nbody) nbody
vt = vpoint - (vpoint dot nbody) nbody
long_axis = normalize(project(body_forward, terrain_plane))
side_axis = long_axis cross nbody
power = -Ft dot vt
work += max(0, power) * dt             # only fresh, loaded candidate intervals
```

Wind is recorded but **not subtracted**. CG is recorded but is not silently used
as a velocity origin or a gear attachment. With raw data, other origin/frame
hypotheses can be compared offline. World motion provides independent context;
the candidate does not claim world/body consistency has already been verified.

Candidate reason codes: 0 arithmetic available under hypothesis;1 missing/stale
source/contact;2 invalid force/point;3 invalid time/step;4 invalid motion/surface
numbers;5 quaternion norm invalid;6 unsupported surface/normal;7 numerical guard;
8 degenerate tangent basis. `valid=1, reason=0` still has `qualified=0`.

Required guards: finite data;0<dt<=0.1 s; quaternion norm within0.05 of1 then
normalized; upward terrain normal>=0.7; terrain/object heights agree within0.05m.
Candidate-only numerical bounds are1GN resultant,100m point radius,10km/s speed,
100rad/s angular rate. They are not structural thresholds or new force-admission
checks. Moving decks/objects, unknown local terrain and unverified contact points
remain outside physical interpretation even if a mathematical hypothesis can be
formed. Numeric `surface_type` alone does not establish asphalt/grass or wear rate.

## First qualification flights

Use short, separate captures: stationary support; same attitude at a90degree
heading change; wind at rest; slow forward/backward and left/right slides; yaw
with loaded contacts; gentle vertical landings; one-skid and mild slope cases.
Compare signs, units, points, source ages/order and resisting-power consistency.
Keep known-good vertical handling as a regression, not a target to weaken.

Do not infer abrasion coefficients, a break speed, native interface qualification,
true strain, snag geometry or rollover acceptance from these observations alone.
Any new damage implementation is a later, separately reviewed change.
