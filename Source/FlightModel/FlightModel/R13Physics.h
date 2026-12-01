#pragma once
#include <algorithm>
#include <cmath>

// Experimental helpers; copied ONLY into generated, isolated R13 source builds.
// No accepted production source includes this file. Imperial rotor units.
namespace R13Physics {
    inline double approach(double value, double target, double rate, double dt) {
        if (!std::isfinite(value) || !std::isfinite(target) || !std::isfinite(rate)
            || !std::isfinite(dt) || dt <= 0 || rate < 0) return value;
        return value + std::max(-rate*dt, std::min(rate*dt, target-value));
    }

    // A bearing cannot acquire a different drag law merely because the fuel
    // lever crosses an engine-torque threshold. Preserve accepted RUNNING drag;
    // smoothly unload it near rest. No new measured coast-down time is claimed.
    inline double friction(double speed, double reference) {
        if (!(speed > 0) || !(reference > 0)) return 0;
        const double ratio = speed/reference;
        return (12.0 + 30.0*ratio)*std::min(1.0, ratio/.05);
    }

    struct DiskPower {
        double induced = 0, power = 0, residual = 0;
        bool unique = true, valid = true;
    };

    // T = 2 rho A vi sqrt(Vparallel^2 + (Vaxial-vi)^2).
    // Vaxial is surface motion along the positive induced-air direction, NOT
    // climb-positive inflow. Return normal-working-branch power T*(vi-Vaxial).
    // In a multiple-root axial/VRS domain do NOT silently select a fitted root:
    // report unsupported and let the caller retain its recorded model estimate.
    inline DiskPower diskPower(double thrust, double density, double area,
                                double parallel, double axial) {
        DiskPower out;
        if (!std::isfinite(thrust) || !std::isfinite(density) || !std::isfinite(area)
            || !std::isfinite(parallel) || !std::isfinite(axial) || density <= 0 || area <= 0) {
            out.valid = false; return out;
        }
        if (thrust == 0) return out;
        const double sign = thrust > 0 ? 1.0 : -1.0;
        const double t = std::abs(thrust), z = axial*sign, h = std::abs(parallel);
        auto load = [&](double vi) { return 2*density*area*vi*std::hypot(h,z-vi); };
        double lo=0, hi=std::sqrt(t/(2*density*area))+std::abs(z)+h+1;
        // A folded curve does NOT imply multiple solutions for every thrust.
        // Its stationary points follow analytically from
        // 2 vi^2 - 3 z vi + (z^2+h^2) = 0. Only loads BETWEEN the extrema
        // are ambiguous. Small positive axial motion in hover is still unique.
        if(z>0 && z*z>8*h*h) {
            const double discriminant=std::sqrt(z*z-8*h*h);
            const double atMax=(3*z-discriminant)/4, atMin=(3*z+discriminant)/4;
            const double maximum=load(atMax), minimum=load(atMin);
            if(t>=minimum && t<=maximum) {out.unique=false;return out;}
            if(t>maximum)lo=atMin;else hi=atMax;
        }
        for (int n=0; n<80; ++n) {
            const double mid=(lo+hi)*.5;
            if (load(mid) < t) lo=mid; else hi=mid;
        }
        const double vi=(lo+hi)*.5;
        out.induced=sign*vi;
        out.power=thrust*(out.induced-axial);
        out.residual=sign*load(vi)-thrust;
        out.valid=std::isfinite(out.power) && std::isfinite(out.induced);
        return out;
    }
}
