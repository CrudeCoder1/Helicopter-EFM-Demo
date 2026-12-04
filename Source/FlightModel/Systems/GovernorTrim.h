// SPDX-License-Identifier: GPL-3.0-only
// Pilot-commanded governor reference only; never sets shaft speed or adds power.
#pragma once
#include <algorithm>
#include <array>
#include <cmath>

namespace N2Governor {
// Append-only Lua device_commands identities; parity is checked by test_governor.py.
constexpr int PilotCommand = 3146;
constexpr int CopilotCommand = 3147;
constexpr double DefaultReference = 98.0;
constexpr double MinimumReference = 96.0;
constexpr double MaximumReference = 103.0;
// Module implementation choice, not a measured AH-6J servo calibration.
constexpr double RatePercentPerSecond = 1.0;

class Trim {
    double reference_ = DefaultReference;
    std::array<int, 2> held_{};
public:
    void reset() { reference_ = DefaultReference; release(); }
    void release() { held_.fill(0); }
    double reference() const { return reference_; }
    int direction() const { return std::clamp(held_[0] + held_[1], -1, 1); }
    bool command(int id, double value) {
        const int side = id == PilotCommand ? 0 : id == CopilotCommand ? 1 : -1;
        if (side < 0) return false;
        // Physical clicks carry device + (value + 2)/8, as in ed_fm_set_command.
        if (std::isfinite(value) && value > 1.0) value = (value - std::floor(value))*8.0 - 2.0;
        held_[side] = std::isfinite(value) && std::abs(std::abs(value)-1.0) < 1e-6 ? (value > 0 ? 1 : -1) : 0;
        return true;
    }
    void advance(double dt, bool enabled) {
        if (!enabled || !std::isfinite(dt) || dt <= 0.0 || dt > .25) { release(); return; }
        reference_ = std::clamp(reference_ + direction()*RatePercentPerSecond*dt,
                                MinimumReference, MaximumReference);
    }
};
}
