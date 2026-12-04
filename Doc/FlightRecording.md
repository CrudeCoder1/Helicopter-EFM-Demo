# Flight recording and engine status

Use the existing **Debug Readout On/Off** binding (default **LCtrl+LAlt+D**) to
record, and **Mark Debug CSV Event** (default **LCtrl+LAlt+M**) to mark manoeuvres.
Custom bindings take precedence. Toggle recording **off before leaving the mission**
so buffered rows are saved. Preserve `Logs/AH6L_EFM_Debug.csv` before another
capture can replace it; keep the matching unique `Logs/AH6L_Yaw_*.csv` files too.
Use the normal/default DCS profile unless another profile is explicitly requested.

## Appended engine-status block

Both CSVs preserve their existing columns and append the same 32-column block,
with prefix `engine_status_`. Existing yaw observation schema 1 is unchanged;
`engine_status_schema_revision` separately identifies this Lua block as revision 2.
The original 27 columns retain their positions; five rotor-overspeed fields are
appended after `pristine`. Historical schema-1 recordings remain valid evidence
of their original build; missing new columns are not zero-wear measurements.

| Suffix | Meaning |
|---|---|
| `valid` | 1 when finite, range-checked health telemetry is available; otherwise 0 |
| `sample_time_s` | Cockpit model time when the block was sampled |
| `n1_pct`, `n2_pct`, `torque_psi`, `tot_c`, `throttle_pct` | Engine operation and commanded throttle |
| `gross_torque_ftlb` | Model's gross engine torque, before its separate N2 loss |
| `atmospheric_power_available_pct` | Atmospheric/temperature chart allowance, **not** engine health |
| `ambient_temp_c` | Ambient temperature used by the model |
| `core_integrity`, `compartment_integrity` | Engine component integrity, 1 intact / 0 destroyed |
| `power_scale` | Component-health output multiplier, 1 full output / 0 none |
| `oil_fraction`, `oil_pressure_scale` | Remaining oil and model oil-pressure multiplier |
| `engine_out`, `drive_disconnected` | Boolean failure states |
| `drive_wear`, `lubrication_wear`, `abuse_wear`, `thermal_wear`, `n1_wear` | Accumulated model wear, 0 none / 1 maximum |
| `takeoff_exposure_s` | Drive model's current above-continuous-torque exposure; not an N1 timer |
| `damage_causes_enabled` | Whether automatic damage-cause modelling is enabled in this FM build |
| `effective_power_available_pct` | Atmospheric allowance multiplied by component `power_scale` |
| `pristine` | Valid, intact core/compartment, full oil/output and zero recorded engine/drive/rotor wear/failure flags |
| `rotor_overspeed_schema` | 1 when the new rotor policy publisher is available; missing/unsupported publication invalidates schema-2 samples |
| `rotor_overspeed_wear` | Separate cumulative rotor-overspeed fatigue index, 0 none / 1 failed; not an engine-power multiplier |
| `rotor_overspeed_exposure_s` | Current continuous time above 115% actual Nr, including the five-second allowance |
| `rotor_overspeed_critical_s` | Current continuous time at 120% actual Nr; failure latches after 0.5 seconds |
| `rotor_overspeed_failed` | Rotor-overspeed failure latch; its simplified consequence is main-drive disconnection |

For example, atmospheric allowance 100% with `power_scale=0.85` means reduced
engine output despite favourable atmosphere. It does not identify the cause by
itself; inspect integrity, oil and wear. Effective availability is **not actual
instantaneous shaft power**: N1, throttle/governor and actual shaft speed still
matter. Torque × actual shaft RPM gives mechanical power; some gauge conventions
use nominal RPM instead.

N1 up to 106% no longer adds permanent speed wear in the revised policy; the
legacy `n1_wear` field remains for extreme N1 above that range. Thermal/oil damage
and the separate drivetrain overtorque rule are unchanged. Rotor fatigue can be
present with `power_scale=1`; a failed drive can also leave the engine running.
See [damage-policy thresholds and limitations](DamageModel.md).

`valid=0` means do not interpret the block as a healthy or failed engine. Missing
parameters read as zero in DCS; the availability check rejects an all-zero missing
health block. Non-finite values are replaced with zero and invalidate the block
without discarding the existing aerodynamic row. This is a basic producer/range
check, not an atomic FM-frame snapshot or a new native compatibility check.

The engine fields are read-only cockpit samples. Their timestamp is explicit;
the high-rate recorder's native force/flow columns retain their existing frame
semantics. Appending engine fields does not make all channels 50-Hz physics
measurements or guarantee identical publication times. `pristine=1` describes the
recorded model state, **not** real-world airworthiness or full native acceptance.

## Clean comparisons

Start a **fresh mission/aircraft**, record a short baseline before manoeuvres,
and verify `valid=1`, `pristine=1`, `power_scale=1` and the expected atmospheric
allowance. Stop/review if health is already reduced. Toggling recording, placing
markers or restarting a recording does **not** repair the engine or reset wear.
Do not disable damage or force a prolonged limit condition merely to obtain data.

Preserve altitude, actual mass, speed definition (IAS/EAS versus TAS), power/RPM,
controls and event markers with the health fields. The recorders observe existing
FM parameters only: they do not dispatch controls, change damage policy, write
personal settings, or approve the installed trial.
