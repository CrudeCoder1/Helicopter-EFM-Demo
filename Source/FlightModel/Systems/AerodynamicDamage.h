// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <array>
#include <cmath>

namespace AerodynamicDamage {
// Provisional section mapping: equal thirds of the modeled lifting span, not
// measured EDM section boundaries. Average overlap avoids station-count jumps.
inline double spanIntegrity(double inner, double outer, double liftingRoot,
                            const std::array<double, 3>& health) {
    if (!std::isfinite(inner) || !std::isfinite(outer) || !std::isfinite(liftingRoot)
        || liftingRoot < 0 || liftingRoot >= 1 || inner < liftingRoot - 1e-9
        || outer > 1 + 1e-9 || outer <= inner) return 0;
    if (health[0] == 1 && health[1] == 1 && health[2] == 1) return 1;
    double result = 0;
    for (int section = 0; section < 3; ++section) {
        if (!std::isfinite(health[section])) return 0;
        const double lo = liftingRoot + (1 - liftingRoot) * section / 3;
        const double hi = liftingRoot + (1 - liftingRoot) * (section + 1) / 3;
        const double overlap = std::max(0.0, std::min(outer, hi) - std::max(inner, lo));
        result += overlap * std::clamp(health[section], 0.0, 1.0);
    }
    return std::clamp(result / (outer - inner), 0.0, 1.0);
}
}
