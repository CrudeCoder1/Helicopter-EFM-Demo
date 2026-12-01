#pragma once
#include <cmath>

// Local tail forces in EFM axes: X forward, Y right, Z down.
// Inputs are SURFACE velocity relative to local air, including angular rates
// and induced air motion. No state or angle from another surface is used.
namespace TailSurface
{
    enum class Plane { Horizontal, Vertical };
    struct Force { double x = 0.0, y = 0.0, z = 0.0; };

    inline double sectionAngle(Plane plane, double vx, double vy, double vz)
    {
        const double normal = plane == Plane::Horizontal ? vz : vy;
        // Incidence is added by the caller. At zero chord-plane flow the angle
        // is undefined physically; choose zero, with zero sectional lift below.
        return vx == 0.0 && normal == 0.0 ? 0.0 : std::atan2(normal, vx);
    }

    inline Force forces(Plane plane, double vx, double vy, double vz,
                        double density, double area, double cl, double cd)
    {
        Force result;
        const double speed = std::hypot(std::hypot(vx, vy), vz);
        const double normal = plane == Plane::Horizontal ? vz : vy;
        const double sectionSpeed = std::hypot(vx, normal);
        // Sectional-lift approximation: spanwise motion does not generate 2-D
        // airfoil lift. Retain full-speed empirical drag magnitude, but orient
        // it against the actual local velocity, with the same reference area.
        const double dragScale = 0.5 * density * area * cd * speed;
        const double liftScale = 0.5 * density * area * cl * sectionSpeed;
        result.x = -dragScale * vx + liftScale * normal;
        result.y = -dragScale * vy;
        result.z = -dragScale * vz;
        if (plane == Plane::Horizontal) result.z -= liftScale * vx;
        else result.y -= liftScale * vx;
        // No normalization by speed: finite and continuous at zero total or
        // chord-plane velocity. Lift dot V=0; drag dot V=-q*S*CD*|V| <=0.
        return result;
    }
}
