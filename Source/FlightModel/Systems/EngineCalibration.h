// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// AH-6L installation calibration. Engineering approximation, not a full engine
// deck or a structural-life model. Keep operating allowances out of Damage.h.
namespace EngineCalibration {
constexpr double HpPerPsi = 7.209;
constexpr double ContinuousPsi = 59.0;
constexpr double ThirtySecondPsi = 63.0;
constexpr double MaximumPsi = 80.0;
constexpr double ContinuousTotC = 694.0;
constexpr double FiveMinuteTotC = 768.0;
constexpr double TransientTotC = 905.0;
constexpr double MaximumHp = MaximumPsi * HpPerPsi;

// Independent low-order fuel model in lb/hr: compressor/spool overhead plus
// shaft-load cost. Atmospheric correction acts on overhead, not on all fuel.
// Coefficients are provisional; high-load/altitude flight acceptance is pending.
inline double fuelFlow(double n1Pct, double torquePsi, double pressurePa, double oatC) {
    if (!std::isfinite(n1Pct) || !std::isfinite(torquePsi) || !std::isfinite(pressurePa)
        || !std::isfinite(oatC) || n1Pct < 0 || torquePsi < 0) return 0;
    const double delta = pressurePa > 0 ? std::clamp(pressurePa / 101325.0, .1, 1.2) : 1.0;
    const double theta = std::clamp((oatC + 273.15) / 288.15, .7, 1.3);
    const double spool = std::clamp((n1Pct - 64.0) / 11.0, 0.0, 1.0);
    const double overhead = (78.0 + 27.0 * spool) * std::pow(delta, .35) * std::sqrt(theta);
    const double governed = overhead + 2.75 * torquePsi;
    const double idle = 78.0 * std::pow(delta, .35) * std::sqrt(theta);
    return idle + spool * (governed - idle);
}

// Consecutive exposure, not cumulative physical wear and not an automatic
// power cut. A higher band consumes the lower-band allowance as well.
struct TorqueExposure {
    double aboveContinuous = 0, aboveThirtySecond = 0;
    void reset() { *this = {}; }
    void update(double dt, double psi) {
        if (!std::isfinite(dt) || dt <= 0 || dt > 3600 || !std::isfinite(psi)) return;
        aboveContinuous = psi > ContinuousPsi ? std::min(1e9, aboveContinuous + dt) : 0;
        aboveThirtySecond = psi > ThirtySecondPsi ? std::min(1e9, aboveThirtySecond + dt) : 0;
    }
    bool expired() const { return aboveContinuous > 30.0 || aboveThirtySecond > 10.0; }
};
}
