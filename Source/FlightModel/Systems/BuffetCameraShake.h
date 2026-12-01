#pragma once
#include <algorithm>
#include <cmath>

// Presentation-only observer. Reuses the sound's smoothed regime cue, not
// stick movement or rotor vibration. DCS generates the actual head motion.
namespace BuffetCameraShake {
struct State {
    double amplitude = 0.0;
    void reset() { amplitude = 0.0; }
    void update(double regimeLevel, double strengthPercent) {
        if (!std::isfinite(regimeLevel) || !std::isfinite(strengthPercent)) {
            reset();
            return;
        }
        const double cue = std::max(0.0, std::min(1.0, regimeLevel));
        const double strength = std::max(0.0, std::min(100.0, strengthPercent)) / 100.0;
        amplitude = cue * strength;
    }
};
}
