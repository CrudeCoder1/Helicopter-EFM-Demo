#pragma once

namespace PowerTurbineLoss
{
    // Legacy unloaded N2 loss, reflected to MR speed (rad/s, ft-lb).
    // Preserve 25 ft-lb below 1 rad/s and 600 ft-lb at reference speed.
    // Do not saturate above reference speed: a constant loss cannot balance
    // residual idle torque and permits indefinite unloaded acceleration.
    // This is an extrapolation of an existing approximation, NOT C30 test data.
    inline double torque(double speed, double referenceSpeed)
    {
        if (referenceSpeed <= 1.0 || speed <= 1.0) return 25.0;
        return 25.0 + 575.0 * (speed - 1.0) / (referenceSpeed - 1.0);
    }
}
