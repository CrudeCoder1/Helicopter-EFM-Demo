#pragma once
#include <cmath>

// Lumped two-inertia overrunning clutch. Both speeds/inertias/torques are
// reflected to the main-rotor shaft: rad/s, slug-ft^2, ft-lb, seconds.
// Positive engineTorque and rotorTorque accelerate their respective shafts.
// Rotor aerodynamic drive is allowed: rotorTorque is not assumed negative.
namespace Freewheel
{
    struct Result
    {
        double engineSpeed;
        double rotorSpeed;
        double transmittedTorque; // step-average, nonnegative, engine -> rotor
        double transferImpulse;   // ft-lb*s, includes catch-up within this step
        bool engaged;
    };

    inline Result step(double engineSpeed, double rotorSpeed,
                       double engineTorque, double rotorTorque,
                       double engineInertia, double rotorInertia, double dt)
    {
        Result result{engineSpeed, rotorSpeed, 0.0, 0.0, false};
        if (dt <= 0.0 || engineInertia <= 0.0 || rotorInertia <= 0.0) return result;
        // Free evolution with external torques held constant over this step.
        const double freeEngine = engineSpeed + dt * engineTorque / engineInertia;
        const double freeRotor = rotorSpeed + dt * rotorTorque / rotorInertia;
        result.engineSpeed = freeEngine;
        result.rotorSpeed = freeRotor;
        if (freeEngine > freeRotor)
        {
            // Enforce omega_engine <= omega_rotor with a nonnegative transfer.
            // Conservation of reflected angular momentum fixes the common speed.
            // This also captures within-step catch-up; no speed-copy reset and
            // no abs(negative engine torque) creating positive engine power.
            const double common = (engineInertia * freeEngine + rotorInertia * freeRotor)
                                / (engineInertia + rotorInertia);
            result.transferImpulse = (freeEngine - freeRotor)
                                   * engineInertia * rotorInertia / (engineInertia + rotorInertia);
            result.transmittedTorque = result.transferImpulse / dt;
            result.engineSpeed = common;
            result.rotorSpeed = common;
            result.engaged = true;
        }
        // Physical non-reversal / overspeed guards are applied by the caller,
        // with a diagnostic flag so guard-limited data is not used for balances.
        return result;
    }

    inline double filterLoad(double previous, double target, double dt)
    {
        // Match the legacy 1/25-per-frame response at its nominal 0.006 s step.
        const double tau = -0.006 / std::log(24.0 / 25.0);
        if (dt <= 0.0) return previous;
        return previous + (-std::expm1(-dt / tau)) * (target - previous);
    }
}
