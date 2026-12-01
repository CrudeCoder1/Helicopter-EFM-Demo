#pragma once
#include <cmath>

// Fuselage/hinge-load representation. DCS body axes: X forward, Y up, Z right.
// Shaft axis s=(-sin(tilt), cos(tilt), 0); drive reaction is -Q*s.
// Arguments and returned moments are ft-lb. Hinge moments exclude hub-to-CG arms.
namespace RotorReaction
{
    struct Result
    {
        double embedded;
        double target;
        double correction;
        double roll;
        double yaw;
        double residual;
    };

    inline Result singleCount(double hingeRoll, double hingeYaw, double drive,
                              double tilt, bool active)
    {
        if (!active) return {};
        const double sx = -std::sin(tilt);
        const double sy = std::cos(tilt);
        // Preserve the former torque guard on the NET shaft reaction. Clamping
        // the corrective moment independently would break single-count closure.
        const double transmitted = drive < 0.0 ? 0.0 : (drive > 5000.0 ? 5000.0 : drive);
        Result result{};
        result.embedded = sx * hingeRoll + sy * hingeYaw;
        result.target = -transmitted;
        result.correction = result.target - result.embedded;
        result.roll = sx * result.correction;
        result.yaw = sy * result.correction;
        result.residual = sx * (hingeRoll + result.roll)
                        + sy * (hingeYaw + result.yaw) - result.target;
        return result;
    }

    // Conventional r=-DCS omega_y. Negative Cnr dissipates energy for either sign.
    inline double fuselageYawDamping(double density, double speed, double area,
                                    double length, double cnr, double r)
    {
        if (speed <= 1.0) return 0.0;
        return -0.25 * density * speed * area * length * length * cnr * r;
    }
}
