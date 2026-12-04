# Collective N2 governor control

Hold either collective's **N2** switch toward INCREASE or DECREASE to adjust the
governor reference; release it to stop adjusting. Keyboard/HOTAS actions are under
**Systems → Pilot N2 Governor / Copilot N2 Governor → Increase / Decrease (hold)**.
They are unassigned by default and do not change personal bindings.

The electric trim operates with the engine running, fuel available, throttle
above 95% travel and DC bus above 18 V. Power/fuel loss or throttle rollback
cancels a held command but retains the selected reference. A new cold, hot or
airborne-hot aircraft initialization restores the default. Same-direction crew
commands do not double the rate; opposing commands cancel until one is released.

## Model behaviour and limits

- Default base reference: **98%**. Adjustment range: **96–103%**, at **one percentage
  point per simulation second**. These are module settings, not a measured AH-6J
  trim-servo calibration or approved real-aircraft operating limits.
- The existing collective anticipation remains: **0–2 percentage points** are added
  to the base reference as collective rises from zero to 40% travel. Thus the
  internal target can reach **105%** at the upper trim stop. The trim-stop numbers
  are not a guarantee of indicated N2, rotor RPM or safe flight conditions.
- The switch changes the existing governor's N1 demand. It does **not** directly
  set shaft/rotor speed, increase the engine rating, bypass damage or guarantee
  RPM under excessive load. Monitor RPM, torque and temperature.
- Invalid inputs and invalid/nonpositive simulation steps or steps over 0.25 s
  cancel held commands without moving the reference.

For diagnostics, the FM publishes `N2_GOV_REFERENCE_PCT` (base) and
`N2_GOV_TARGET_PCT` (including collective anticipation). Neither is measured RPM.

## Verification boundary

`py -3 -B Build/build.py --tests-only` runs pure trim tests plus the actual
engine/electrical headers with cockpit API calls mocked. Public Python/Lua tests
exercise the command registry, both clickables, input profiles, routing, releases,
overlapping bindings and collective connector updates. These checks do not load
DCS or establish native click delivery, switch animation/direction, coupled RPM
response, handling or multiplayer acceptance. Those require an explicitly
deployed trial and user flight testing; compiling a DLL is not flight acceptance.
