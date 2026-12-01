#pragma once
#include <array>
#include <cmath>
#include <algorithm>

// Presentation only. Never consumed by the rotor integrator or force equations.
namespace RotorVisualAnimation
{
    constexpr double pi = 3.14159265358979323846;
    constexpr double radians = pi / 180.0;

    inline double finite(double value) { return std::isfinite(value) ? value : 0.0; }
    inline double bounded(double value, double low, double high) {
        return std::max(low, std::min(high, finite(value)));
    }

    inline float argument(double elevationDegrees) {
        // Pilot-verified visible polarity: positive model argument lowers a blade.
        // Pick the range AFTER reversing the angle: arg -1 raises 3 degrees,
        // arg +1 lowers 11 degrees. The former sign-only fix picked it before.
        const double modelAngle = -bounded(elevationDegrees, -11.0, 3.0);
        return static_cast<float>(modelAngle / (modelAngle < 0.0 ? 3.0 : 11.0));
    }

    inline std::array<float, 5> coneBlades(double coneDegrees) {
        // An unloaded running rotor should look nearly flat, not like parked
        // droop. Arg 36 still owns the original stopped-blade droop animation.
        const double cone = std::tan(bounded(coneDegrees, -0.25, 11.0) * radians);
        // Preserve the accepted cone mapping, independently of cyclic/rotor phase.
        double gain = 1.0;
        if (cone > std::tan(3.0 * radians))
            gain = std::min(gain, std::tan(3.0 * radians) / cone);
        std::array<float, 5> result{};
        result.fill(argument(std::atan(gain * cone) / radians));
        return result;
    }

    struct Tilt { float pitch = 0.0f, roll = 0.0f; };
    inline Tilt tilt(double pitchOutput, double rollOutput, double rotorSpeedRatio) {
        // Cosmetic, aircraft-fixed disk orientation, not blade feathering/flap
        // physics. Processed controls include the existing trim. Hub parents
        // 285/286 have +/-8-degree keys and precede all spin/blur samples.
        const double running = bounded(rotorSpeedRatio, 0.0, 1.0);
        Tilt result;
        result.pitch = static_cast<float>(bounded(pitchOutput, -1.0, 1.0) * running);
        result.roll = static_cast<float>(bounded(rollOutput, -1.0, 1.0) * running);
        return result;
    }
}
