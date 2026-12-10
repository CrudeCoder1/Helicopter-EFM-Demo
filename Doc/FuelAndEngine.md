# Fuel and engine model

This is a provisional AH-6L module calibration, not an approved aircraft engine
deck, operating checklist or validated performance envelope.

## Fuel delivery

- One aggregate main reservoir and one aft auxiliary are modelled: **401 lb /
  412 lb usable** at the configured fuel density. A smaller auxiliary loadout
  supplies its declared quantity; no automatic tank-type discovery is added.
- Engine feed requires main fuel, open shutoff, throttle out of cutoff, start
  pump ON and **at least 18 V DC**. This is an instantaneous procedural gate;
  voltage threshold, pump curve, suction feed and line-pressure delays have not
  been measured. Unlimited fuel and invulnerability do not bypass the controls.
- Cold starts leave pump OFF/cutoff selected; hot and airborne-hot starts enable
  the pump. Keyboard/HOTAS **Fuel → Start Fuel Pump** actions are unassigned by
  default. Existing binding IDs are preserved.
- The auxiliary handle's **physically AFT (+1)** position transfers to MAIN at the retained
  nominal **197 kg/h**. OFF and FWD do not transfer the aft tank. There is no
  second forward auxiliary or detailed inter-cell hydraulics. Physically FWD is
  argument -1; mouse and named keyboard/HOTAS controls use the same convention,
  with existing named binding IDs retained.
- Transfer includes the final partial quantity. Full-main overflow vents
  overboard before burn; it is not returned to the auxiliary. Only actual burned,
  vented or leaked mass is reported, once. Main refuelling preserves auxiliary
  contents. The existing aggregate-origin/zero-inertia mass approximation remains;
  tank-specific CG and inertia migration are not validated.
- Existing damage leak rates, protection and repair policies are unchanged.
  Repair stops leakage without restoring lost fuel. The MFD still requires
  observed auxiliary depletion before including it in endurance estimates.

## Power, consumption and operating allowances

The model remains a C30-family approximation. Revised high-N1 shaft power and a
low-order spool/load/atmosphere fuel formula replace the old installation tuning;
these are engineering approximations, not digitized manufacturer engine data.
Nominal torque conversion is **7.209 hp/psi**; maximum scheduled shaft power is
approximately **577 hp**, before environmental and existing damage reductions.
The schedule is not a guarantee of power in a particular flight condition.

Torque allowances are **59 psi continuous**, **63 psi / 30 s**, and **80 psi /
10 s**. Consecutive time above 59 psi consumes the 30-second allowance; time
above 63 psi also consumes the 10-second allowance. Reducing to a band's lower
boundary resets that band's timer. Exceeding maximum torque or either allowance
sets the combined warning. Mission initialization resets these timers. The old
five-minute torque channel is retired to zero, not silently repurposed.

The attributed temperature lookup in `C30Data.h` is retained. Environmental power
headroom now uses the existing **905°C transient** reference rather than imposing
the five-minute temperature ceiling on every demand. High-load extrapolation,
the N1 schedule and atmospheric fuel correction remain provisional. Retained
continuous/five-minute temperature warnings and physical thermal wear still
apply; there is no automatic timer-based power cut or new damage threshold.
High torque held too long can still cause existing thermal damage. Engine-off
gas-producer spin-down supplies no combustion torque; rotor/freewheel inertia
remains in the drivetrain model.

## Verification boundary

Actual-source numerical regressions cover feed controls, invalid input, lifecycle,
burn/transfer/overflow/leak conservation, torque exposure and retained thermal
consequences. Mocked Lua checks exercise packed pump/selector dispatch, appended
bindings and MFD transfer recognition. Recorder revision 8 and the existing
448-field engine-status block/fuel observation schema 1 are unchanged; feed
availability is not independently validated recorder telemetry.

These checks do not establish native input delivery, start reliability, fuel
endurance, hover/cruise performance, thermal accuracy, handling or runtime cost.
Those require a separately authorized deployment and flight trial. No installation
or personal settings change is part of ordinary build/test commands.
