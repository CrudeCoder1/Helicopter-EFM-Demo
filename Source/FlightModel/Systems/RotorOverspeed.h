// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// Provisional module damage policy, NOT an approved rotor operating envelope or
// measured fatigue life. Actual Nr only: never substitute N1 or unloaded N2.
namespace RotorOverspeed {
constexpr double WearThresholdPct = 115.0;
constexpr double CriticalThresholdPct = 120.0;
constexpr double AllowanceSeconds = 5.0;
constexpr double CriticalSeconds = 0.5;
constexpr double FullSeverityLifeSeconds = 120.0;

struct State {
    double exposure_s = 0.0;
    double critical_s = 0.0;
    double wear = 0.0;

    void reset() { *this = State{}; }
    bool failed() const { return wear >= 1.0; }
    void update(double dt, double nrPct, bool protectedFromDamage) {
        if (protectedFromDamage || !std::isfinite(dt) || dt <= 0.0 || dt > .25 ||
            !std::isfinite(nrPct) || nrPct < 0.0) {
            exposure_s = critical_s = 0.0;
            return; // Never heal wear or bridge an invalid/protected interval.
        }
        if (failed()) return;
        if (nrPct <= WearThresholdPct) {
            exposure_s = critical_s = 0.0;
            return;
        }
        const double previous = exposure_s;
        exposure_s = std::min(1e9, exposure_s + dt);
        const double damagingTime = std::max(0.0, exposure_s - AllowanceSeconds)
                                  - std::max(0.0, previous - AllowanceSeconds);
        const double severity = std::clamp((nrPct - WearThresholdPct) /
            (CriticalThresholdPct - WearThresholdPct), 0.0, 1.0);
        wear = std::min(1.0, wear + damagingTime * severity * severity / FullSeverityLifeSeconds);
        // The existing numerical speed guard lands on 120%; tolerate only its
        // floating-point roundoff. It is not a lowered practical RPM threshold.
        if (nrPct >= CriticalThresholdPct - 1e-9) critical_s += dt;
        else critical_s = 0.0;
        if (critical_s + 1e-12 >= CriticalSeconds) wear = 1.0;
    }
};
}
