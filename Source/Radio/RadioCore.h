// SPDX-License-Identifier: GPL-3.0-only
// Original AH-6L radio policy. No DCS declarations, binary layouts or OS access.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>

namespace ah6l::radio {

inline bool unit_value(double value, double& output) noexcept {
    if (!std::isfinite(value)) return false;
    output = std::clamp(value, 0.0, 1.0);
    return true;
}

struct FrequencyPlan {
    double minimum = 10e6;
    double maximum = 400e6;
    double step = 25e3;
    double grid_tolerance = .01;

    bool valid() const noexcept {
        return std::isfinite(minimum) && std::isfinite(maximum) &&
            std::isfinite(step) && std::isfinite(grid_tolerance) &&
            minimum >= 0 && maximum >= minimum && maximum <= 2147483647.0 &&
            step > 0 && grid_tolerance > 0 && grid_tolerance < .5;
    }

    bool accepts(double hz) const noexcept {
        if (!valid() || !std::isfinite(hz) || hz < minimum || hz > maximum) return false;
        const double channel = (hz - minimum) / step;
        return std::isfinite(channel) && std::abs(channel - std::round(channel)) < grid_tolerance;
    }
};

inline constexpr FrequencyPlan arc186_plan{30e6, 151.975e6, 25e3, .01};
inline constexpr FrequencyPlan arc182_plan{108e6, 399.975e6, 25e3, .01};

enum class Modulation : std::uint8_t { AM = 0, FM = 1 };

class RadioState {
    FrequencyPlan plan_{};
    double frequency_ = 262e6;
    double volume_ = 1;
    Modulation modulation_ = Modulation::AM;
    bool on_ = false;
    bool squelch_ = false;
public:
    // Configuration is explicit and atomic. No native object is constructed.
    bool configure(FrequencyPlan plan, double initial_hz) noexcept {
        if (!plan.accepts(initial_hz)) return false;
        const double rounded = std::round(initial_hz);
        if (rounded < plan.minimum || rounded > plan.maximum) return false;
        plan_ = plan;
        frequency_ = rounded;
        volume_ = 1;
        modulation_ = Modulation::AM;
        on_ = squelch_ = false;
        return true;
    }
    bool set_frequency(double hz) noexcept {
        if (!plan_.accepts(hz)) return false;
        const double rounded = std::round(hz);
        if (rounded < plan_.minimum || rounded > plan_.maximum) return false;
        frequency_ = rounded;
        return true;
    }
    // Native binding will retain AM/FM only; unsupported enum values never
    // cross into DCS. Lua-number conversion belongs to that binding, not here.
    bool set_modulation(double value) noexcept {
        if (value != 0 && value != 1) return false;
        modulation_ = value == 0 ? Modulation::AM : Modulation::FM;
        return true;
    }
    bool set_volume(double value) noexcept { return unit_value(value, volume_); }
    void set_on(bool value) noexcept { on_ = value; }
    void set_squelch(bool value) noexcept { squelch_ = value; }
    const FrequencyPlan& plan() const noexcept { return plan_; }
    double get_frequency() const noexcept { return frequency_; }
    Modulation get_modulation() const noexcept { return modulation_; }
    double volume() const noexcept { return volume_; }
    bool is_on() const noexcept { return on_; }
    bool squelch() const noexcept { return squelch_; }
};

class IntercomState {
    double master_ = .8;
    std::array<double, 4> monitors_{.9, .9, .9, .9};
    unsigned mode_ = 1;
public:
    bool set_master_volume(double value) noexcept { return unit_value(value, master_); }
    // Zero-based policy slot; the Lua receiver1_Volume binding maps to slot 0.
    // Slots 2/3 are retained as settings, not fictitious installed radios.
    bool set_receiver_volume(std::size_t slot, double value) noexcept {
        return slot < monitors_.size() && unit_value(value, monitors_[slot]);
    }
    bool set_mode(double value) noexcept {
        if (!std::isfinite(value) || value < 0 || value > 4 || std::trunc(value) != value) return false;
        mode_ = static_cast<unsigned>(value);
        return true;
    }
    double master_volume() const noexcept { return master_; }
    double monitor_volume(std::size_t slot) const noexcept {
        return slot < monitors_.size() ? monitors_[slot] : 0;
    }
    unsigned mode() const noexcept { return mode_; }
    double receiver_gain(std::size_t slot) const noexcept { return master_ * monitor_volume(slot); }
    double audible_gain(std::size_t slot, const RadioState& radio) const noexcept {
        return radio.is_on() ? radio.volume() * receiver_gain(slot) : 0;
    }
};

// Explicit proposed PTT safety policy, NOT a declaration of DCS's internal PTT
// ABI. A later audited adapter must translate these events to engine services.
enum class Destination : int { None = -2, Intercom = -1, Radio1 = 0, Radio2 = 1, Radio3 = 2, Radio4 = 3 };
enum class TalkAction { Start, Stop };
struct TalkEvent { TalkAction action; Destination destination; };
struct TalkEvents {
    std::array<TalkEvent, 1> events{};
    std::size_t count = 0;
};

class PttRouter {
    std::array<bool, 5> available_{};
    Destination selected_ = Destination::None;
    Destination owner_ = Destination::None;
    bool held_ = false;

    static int slot(Destination destination) noexcept {
        const int value = static_cast<int>(destination);
        return value >= -1 && value <= 3 ? value + 1 : -1;
    }
    TalkEvents stop() noexcept {
        if (owner_ == Destination::None) return {};
        TalkEvents result{{TalkEvent{TalkAction::Stop, owner_}}, 1};
        owner_ = Destination::None;
        return result;
    }
public:
    TalkEvents select(Destination destination) noexcept {
        if (slot(destination) < 0) destination = Destination::None;
        if (destination == selected_) return {};
        const auto result = stop();
        selected_ = destination;
        // held_ remains latched: changing channel must not start a new talk.
        return result;
    }
    TalkEvents set_available(Destination destination, bool value) noexcept {
        const int index = slot(destination);
        if (index < 0) return {};
        available_[static_cast<std::size_t>(index)] = value;
        return !value && destination == owner_ ? stop() : TalkEvents{};
    }
    TalkEvents press() noexcept {
        if (held_) return {};
        held_ = true;
        const int index = slot(selected_);
        if (index < 0 || !available_[static_cast<std::size_t>(index)]) return {};
        owner_ = selected_;
        return {{TalkEvent{TalkAction::Start, owner_}}, 1};
    }
    TalkEvents release() noexcept { held_ = false; return stop(); }
    TalkEvents shutdown() noexcept {
        const auto result = stop();
        held_ = false;
        available_.fill(false);
        selected_ = Destination::None;
        return result;
    }
    Destination selected() const noexcept { return selected_; }
    Destination owner() const noexcept { return owner_; }
    bool held() const noexcept { return held_; }
    static Destination destination_for_mode(unsigned mode) noexcept {
        return mode <= 4 ? static_cast<Destination>(static_cast<int>(mode) - 1) : Destination::None;
    }
};

} // namespace ah6l::radio
