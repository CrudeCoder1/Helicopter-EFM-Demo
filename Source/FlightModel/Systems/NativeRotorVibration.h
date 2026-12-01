#pragma once
#include <algorithm>
#include <cmath>

// Haptic observer only: never writes axes, trim, forces, moments or drivetrain.
// Adjustable immersion cue, not a calibrated model of cyclic vibration.
namespace NativeRotorVibration {
constexpr double NominalRpm = 475.0;
constexpr double DefaultPulsesPerRevolution = 5.0; // Original five-blade trial.
constexpr double BaseAmplitude = 0.10; // Request scale, not N m.
constexpr double MinimumFrequencyHz = 2.0;
constexpr double MaximumFrequencyHz = 60.0;

struct State {
    double amplitude = 0.0;
    double frequencyHz = 0.0;

    void reset() { *this = State{}; }
    void update(double dt, double rotorRpm, double strengthPercent,
        double pulsesPerRevolution = DefaultPulsesPerRevolution, double intensityMultiplier = 1.0) {
        // Invalid/missing options fail off. No effect below 60 RPM: avoid a
        // slow stick displacement during the first/last part of rotor rotation.
        if (!std::isfinite(dt) || dt <= 0.0 || dt > 1.0
            || !std::isfinite(rotorRpm) || rotorRpm <= 60.0 || rotorRpm > 1000.0
            || !std::isfinite(strengthPercent) || strengthPercent <= 0.0
            || !std::isfinite(pulsesPerRevolution) || pulsesPerRevolution <= 0.0
            || !std::isfinite(intensityMultiplier) || intensityMultiplier <= 0.0) {
            reset();
            return;
        }
        const double strength = std::min(100.0, strengthPercent) / 100.0;
        const double pulses = std::max(0.5, std::min(10.0, pulsesPerRevolution));
        const double speed = std::max(0.0, std::min(1.0,
            (rotorRpm - 60.0) / (NominalRpm - 60.0)));
        const double envelope = speed * speed * (3.0 - 2.0 * speed);
        // Calibration: no arbitrary ceiling on intensity or
        // amplitude. DCS/driver/device saturation may still limit felt force.
        const double target = BaseAmplitude * strength * intensityMultiplier * envelope;
        if (!std::isfinite(target)) { reset(); return; }
        amplitude += (target - amplitude) * (1.0 - std::exp(-dt / 0.20));
        // Overflow is invalid data, not a substitute high-strength request.
        if (!std::isfinite(amplitude)) { reset(); return; }
        // Requested in Hz; playback/scaling through DCS/device needs pilot test.
        frequencyHz = std::max(MinimumFrequencyHz,
            std::min(MaximumFrequencyHz, pulses * rotorRpm / 60.0));
    }
};
}
