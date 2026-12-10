// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// Modern-MFD engine advisory, NOT the real aircraft's XMSN OIL PRESS switch.
// CSP-FF-1 (369FF), section 2-7: minimum 50 psi below 79% N1, 90 psi at
// 79%, 115 psi at/above 94%. Linear interpolation between the latter points,
// 2 psi onset margin, .5 s debounce and 2 s running qualification are declared
// simulation annunciation policy, not manual-specified switch characteristics.
namespace EngineOilWarning {
inline double minimumPsi(double n1) {
    if (n1 < 79) return 50;
    return n1 >= 94 ? 115 : 90 + (n1 - 79) * (25.0 / 15.0);
}
struct State {
    double runningTime = 0, lowTime = 0;
    bool valid = true, qualified = false, low = false;
    void reset() { *this = State{}; }
    void update(double dt, double n1, double pressure, bool running) {
        if (!std::isfinite(dt) || dt <= 0 || dt > 1 || !std::isfinite(n1)
            || n1 < 0 || n1 > 120 || !std::isfinite(pressure) || pressure < 0 || pressure > 1000) {
            reset(); valid = false; return;
        }
        valid = true;
        if (!running || n1 < 59) { reset(); return; }
        const double previous = runningTime;
        runningTime = std::min(3.0, runningTime + dt);
        qualified = runningTime >= 2.0 - 1e-9;
        const double eligible = std::max(0.0, runningTime - 2.0) - std::max(0.0, previous - 2.0);
        // Once qualified, do not stop timing when the bounded running timer fills.
        const double step = previous >= 2.0 ? dt : eligible;
        if (!qualified) return;
        const double minimum = minimumPsi(n1);
        if (low) {
            if (pressure >= minimum) { low = false; lowTime = 0; }
        } else {
            lowTime = pressure < minimum - 2 ? std::min(1.0, lowTime + step) : 0;
            if (lowTime >= .5 - 1e-9) low = true;
        }
    }
};
}
