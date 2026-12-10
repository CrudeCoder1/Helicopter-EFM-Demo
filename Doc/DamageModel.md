# Damage and exceedance policy — very early WIP

Operating-limit warnings and estimated damage thresholds are separate. This
fictional module is not a maintenance-life simulation or an approved AH-6J flight
envelope. In particular, the overspeed thresholds below do **not** make flight
at those RPM safe or permitted.

For collision names, component-to-physics mapping, repair/protection behaviour,
rotor-integrity reporting, planned-failure IDs and remaining battle-damage gaps,
see [DamageComponents.md](DamageComponents.md). The current offline development
changes do not establish simulator collision, debris or multiplayer acceptance.

## Engine N1 versus rotor Nr

N1 is gas-producer speed; Nr is actual main-rotor speed. N2 can turn independently
of the rotor when the freewheel disengages. Do not substitute either N1 or unloaded
N2 for Nr when interpreting rotor overspeed.

- N1 up to the engine model's **106%** maximum no longer accumulates permanent
  RPM-related engine wear. Existing **105% N1** operating-limit warnings remain,
  and exposure above that limit is still tracked internally.
- The existing extreme-N1 wear branch **above 106%** remains; normal governor
  commands are capped at 106%, so it is not a penalty for normal modelled power
  demand. Thermal damage is independent and can still occur under excessive heat.
- No engine rating, governor gain, available-power curve, rotor inertia, friction,
  lift model or speed guard is increased to compensate. A heavy aircraft can still
  exceed its available hover power and suffer rotor droop without any damage.

## Rotor-overspeed policy

| Actual Nr | Overspeed consequence |
| --- | --- |
| At or below **115%** | No overspeed wear; normal operating-limit warnings still apply. |
| Above **115%** | Five continuous seconds of allowance, then progressive fatigue. |
| At or above **120%** | Critical failure after **0.5 continuous seconds**, not a single-frame spike. |

The provisional fatigue rate after the allowance is
`((Nr_percent - 115) / 5)^2 / 120` wear units per second, capped at full severity.
Thus **60 damaging seconds**, following the five-second allowance, add **2% at
116% Nr**, **18% at 118%**, or **32% at 119%**. At nominal 475 RPM, 115% is about
546 RPM and 120% is 570 RPM. Rates and failure timing are module choices, not
manufacturer fatigue data.

Dropping to 115% or below resets the allowance timer, not accumulated wear.
Dropping below 120% resets the critical timer. Invalid/protected intervals reset
both timers without healing wear. Repair or a new aircraft initialization resets
the accumulated state.

The fatigue index is **not an engine-power multiplier**. At full fatigue, or the
critical trigger, the simplified consequence is a latched **main-drive
disconnection**: the engine no longer drives the rotor, but the rotor retains its
inertia and can freewheel. This does not add blade separation, a rotor seizure or
an artificial braking torque. The existing numerical 120% speed guard is unchanged;
the critical detector includes reaching that guard. These consequences require
actual simulator acceptance, including autorotation and restart/repair checks.

## Existing damage retained

The separate automatic **drivetrain overtorque rule is unchanged and enabled**:
it uses actual transmitted clutch torque, a five-minute above-continuous allowance,
and the existing severity-dependent wear curve. At the nominal takeoff-torque
reference, a fresh drive reaches its estimated failure after approximately 15
minutes of continuous exposure. More severe overtorque can add wear immediately.
The allowance references operating data; failure times remain estimates.

Hot-start and running-overtemperature wear, oil leaks/starvation, component hits,
planned failures, rotor-brake misuse and existing structural damage are retained.
Reducing N1-speed penalties does not disable these other mechanisms, repair damage
already accumulated in an older running mission or guarantee heavy-aircraft hover.

## Recordings and validation

Both CSV recorders append separate rotor fatigue/exposure/critical/failure fields
in engine-status schema 2; see [FlightRecording.md](FlightRecording.md). Keep
`rotor_overspeed_wear` separate from `n1_wear`, `thermal_wear` and the unchanged
overtorque `drive_wear`. Check both failure cause and drive-disconnected status.

Focused C++ tests cover thresholds, time integration, reset/protection, retained
thermal/oil/overtorque behaviour and actual-engine headers under maximum N1 demand
with a mocked cockpit API. They do not establish coupled hover performance,
structural life, autorotation handling, native debris or multiplayer acceptance.
