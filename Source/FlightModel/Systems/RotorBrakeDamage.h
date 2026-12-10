// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// Existing WIP brake/strap wear estimates, independent of physical brake torque.
// Owned by AH6LDamage so repair/init reset ALL damage and exposure explicitly.
namespace RotorBrakeDamage {
constexpr double NominalRpm = 475.0;
constexpr double BrakeLimitRpm = 195.0;

struct State {
    double overLimitTime = 0.0, strapTime = 0.0;
    double brakeWear = 0.0, strapWear = 0.0;
    bool rotorWasTurning = false, strapFailed = false;

    void reset() { *this = State{}; }
    double wear() const { return std::max(brakeWear, strapWear); }
    bool repairNeeded() const { return wear() > 0.0 || strapFailed; }
    static bool collectiveWithBrake(double rpm, bool engaged, double collective) {
        return engaged && rpm > .02 * NominalRpm && collective > .10;
    }
    void update(double dt, double rpm, bool engaged, double collective, bool protectedDamage) {
        if (!std::isfinite(dt) || dt <= 0.0 || dt > 3600.0 || !std::isfinite(rpm) || rpm < 0.0 ||
            !std::isfinite(collective) || protectedDamage) {
            overLimitTime = strapTime = 0.0;
            // Do not bridge a protected/invalid interval into a sudden-stop event.
            rotorWasTurning = false;
            return; // Accumulated damage never heals through protection.
        }
        // Preserve the existing thresholds/rates and timer cooldown semantics.
        if (engaged && rpm > BrakeLimitRpm) {
            overLimitTime += dt;
            if (overLimitTime > 3.0) brakeWear = std::min(1.0, brakeWear + .12 * dt);
        } else overLimitTime = std::max(0.0, overLimitTime - dt);

        if (rpm > .05 * NominalRpm) rotorWasTurning = true;
        else if (rpm <= .003 * NominalRpm && rotorWasTurning) {
            rotorWasTurning = false;
            if (engaged) brakeWear = std::max(brakeWear, .3);
        }
        if (collectiveWithBrake(rpm, engaged, collective)) {
            strapTime += dt;
            if (strapTime > 1.0) {
                strapWear = std::min(1.0, strapWear + .12 * dt);
                if (strapWear >= 1.0) strapFailed = true;
            }
        } else strapTime = std::max(0.0, strapTime - dt);
    }
    double bladeIntegrityLimit(int blade) const {
        return blade == 0 && strapFailed ? 0.0 : 1.0 - .7 * wear();
    }
    int warning(double rpm, bool engaged, double collective) const {
        if (strapFailed) return 5;
        if (strapWear > 0.0) return 4;
        if (collectiveWithBrake(rpm, engaged, collective)) return 3;
        if (brakeWear > 0.0) return 2;
        if (engaged && rpm > BrakeLimitRpm) return 1;
        if (engaged && rpm > .003 * NominalRpm && rpm < .025 * NominalRpm) return 6;
        return 0;
    }
};
}
