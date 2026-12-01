#pragma once
#include <algorithm>
#include <cmath>
#include "../FlightModel/Freewheel.h"

// Candidate zone/severity approximations, not internal ballistics or certified
// structural lives. Native coupling is gated by AH6L_COMPONENT_DAMAGE_CANDIDATE.
namespace ComponentFailures
{
    inline double unit(double value) { return std::max(0.0, std::min(1.0, value)); }

    struct Policy
    {
        // Engineering ESTIMATES for the staged candidate, not RFM thresholds.
        bool progressLubrication = true;
        double emptyOilAtFullLeak_s = 180.0;
        double oilPickupFraction = 0.25;
        double fullStarvationLife_s = 60.0;

        // Off by default: operational limits are NOT structural breaking data.
        bool automaticOvertorqueFailure = false;
        double takeoffTorque_Nm = 59.6 * 7.209 * 550.0 / 49.7419 * 1.35581795;
        double continuousTorqueFraction = 48.9 / 59.6;
        double permittedTakeoffExposure_s = 300.0; // operating allowance only
        double estimatedOverrunLife_s = 600.0;

        bool valid() const
        {
            return std::isfinite(emptyOilAtFullLeak_s) && emptyOilAtFullLeak_s > 0.0
                && std::isfinite(oilPickupFraction) && oilPickupFraction > 0.0 && oilPickupFraction <= 1.0
                && std::isfinite(fullStarvationLife_s) && fullStarvationLife_s > 0.0
                && std::isfinite(takeoffTorque_Nm) && takeoffTorque_Nm > 0.0
                && std::isfinite(continuousTorqueFraction) && continuousTorqueFraction > 0.0 && continuousTorqueFraction < 1.0
                && std::isfinite(permittedTakeoffExposure_s) && permittedTakeoffExposure_s >= 0.0
                && std::isfinite(estimatedOverrunLife_s) && estimatedOverrunLife_s > 0.0;
        }
    };

    class State
    {
        Policy tuning;
        double core = 1.0;
        double compartment = 1.0;
        double oil = 1.0;
        double lubricationWear = 0.0;
        double driveWear = 0.0;
        double abuseWear = 0.0;
        double takeoffExposure = 0.0;
        bool disconnected = false;

        static double deficitPrimitive(double oilFraction, double pickup)
        {
            const double deficit = std::max(0.0, pickup - oilFraction);
            return deficit * deficit / (2.0 * pickup);
        }

    public:
        explicit State(const Policy& policy = Policy{}) : tuning(policy) {}
        void reset()
        {
            core = compartment = oil = 1.0;
            lubricationWear = driveWear = abuseWear = takeoffExposure = 0.0;
            disconnected = false;
        }
        void onDamage(int cell, double integrity)
        {
            if (!std::isfinite(integrity)) return;
            if (cell == 11) core = std::min(core, unit(integrity));
            if (cell == 12) compartment = std::min(compartment, unit(integrity));
        }
        void forceEngineOut() { core = 0.0; }
        void forceOilLeak() { compartment = 0.0; }
        void forceDriveDisconnect() { disconnected = true; }
        void applyEngineAbuse(double wear) { if(std::isfinite(wear)) abuseWear=std::max(abuseWear,unit(wear)); }

        void updateEngine(double dt, double n1Pct, bool immortal)
        {
            if (immortal || !tuning.valid() || !tuning.progressLubrication
                || !std::isfinite(dt) || dt <= 0.0 || dt > 3600.0 || !std::isfinite(n1Pct) || n1Pct < 0.0) return;
            const double oldOil = oil;
            const double leakRate = (1.0 - compartment) / tuning.emptyOilAtFullLeak_s;
            oil = std::max(0.0, oldOil - dt * leakRate);
            // Exact time integral of pickup starvation during linear depletion,
            // including crossing pickup/empty. Large and subdivided steps agree.
            double starvationTime = 0.0;
            if (leakRate > 0.0)
            {
                const double divisor = std::max(leakRate, 1e-20); // protect degenerate sub-resolution rates
                starvationTime = (deficitPrimitive(oil, tuning.oilPickupFraction)
                                 - deficitPrimitive(oldOil, tuning.oilPickupFraction)) / divisor;
                starvationTime += std::max(0.0, dt - oldOil / divisor);
            }
            else starvationTime = dt * starvationLevel();
            if (n1Pct > 58.0)
            {
                const double runningLoad = std::min(1.5, n1Pct * n1Pct / 10000.0);
                lubricationWear = unit(lubricationWear + starvationTime * runningLoad / tuning.fullStarvationLife_s);
            }
        }

        void updateDrive(double dt, double transmittedTorque_Nm, bool immortal)
        {
            if (immortal || !tuning.valid() || !tuning.automaticOvertorqueFailure || disconnected
                || !std::isfinite(dt) || dt <= 0.0 || dt > 3600.0 || !std::isfinite(transmittedTorque_Nm)) return;
            // Actual engine->rotor transfer only; no abs(negative torque), no
            // engine-gauge pressure or aerodynamic torque used as a substitute.
            const double ratio = std::max(0.0, transmittedTorque_Nm) / tuning.takeoffTorque_Nm;
            if (ratio <= tuning.continuousTorqueFraction)
            {
                takeoffExposure=0.0; // new permitted episode; physical wear NEVER heals
                return;
            }
            const double oldExposure = takeoffExposure;
            takeoffExposure = std::min(1e9, takeoffExposure + dt);
            const double overrun = std::max(0.0, takeoffExposure - tuning.permittedTakeoffExposure_s)
                                 - std::max(0.0, oldExposure - tuning.permittedTakeoffExposure_s);
            const double load = std::min(10.0,(ratio - tuning.continuousTorqueFraction) / (1.0 - tuning.continuousTorqueFraction));
            const double excess = std::min(10.0,std::max(0.0, ratio - 1.0));
            driveWear = unit(driveWear + (overrun * load * load + dt * 20.0 * excess * excess) / tuning.estimatedOverrunLife_s);
            if (driveWear >= 1.0) disconnected = true;
        }

        bool engineOut() const { return core <= 0.0 || lubricationWear >= 1.0 || abuseWear >= 1.0; }
        bool driveDisconnected() const { return disconnected; }
        double powerScale() const { return engineOut() ? 0.0 : core * (1.0 - 0.5 * lubricationWear) * (1.0 - 0.7 * abuseWear); }
        double engineAbuseDamage() const { return abuseWear; }
        double oilPressureScale() const { return std::min(1.0, oil / 0.30); }
        double starvationLevel() const { return tuning.valid() ? std::max(0.0, 1.0 - oil / tuning.oilPickupFraction) : 0.0; }
        double oilFraction() const { return oil; }
        double engineCoreIntegrity() const { return core; }
        double engineCompartmentIntegrity() const { return compartment; }
        double lubricationDamage() const { return lubricationWear; }
        double driveDamage() const { return driveWear; }
        double takeoffExposure_s() const { return takeoffExposure; }
        bool repairNeeded() const { return core < 1.0 || compartment < 1.0 || oil < 1.0 || lubricationWear > 0.0 || driveWear > 0.0 || abuseWear > 0.0 || disconnected; }
    };

    inline Freewheel::Result driveStep(bool disconnected, double engineSpeed, double rotorSpeed,
        double engineTorque, double rotorTorque, double engineInertia, double rotorInertia, double dt)
    {
        if (!disconnected)
            return Freewheel::step(engineSpeed, rotorSpeed, engineTorque, rotorTorque, engineInertia, rotorInertia, dt);
        Freewheel::Result result{engineSpeed, rotorSpeed, 0.0, 0.0, false};
        if (!std::isfinite(dt) || dt <= 0.0 || engineInertia <= 0.0 || rotorInertia <= 0.0) return result;
        result.engineSpeed += dt * engineTorque / engineInertia;
        result.rotorSpeed += dt * rotorTorque / rotorInertia;
        // Rotor keeps its inertia/aerodynamic drive; no seizure or brake is
        // invented when the engine-side drive coupling is disconnected.
        return result;
    }
}
