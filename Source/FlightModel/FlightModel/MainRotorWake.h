#pragma once

#include <algorithm>
#include <cmath>
#include "LowSpeedInflow.h"
#include "VrsFlightTrial.h"

// Active dynamic inflow. update() uses conventional CT=T/(rho*A*Vtip_ref^2),
// climb-positive axial velocity, and positive downward induced velocity.
// Velocities share the fixed reference tip speed OmegaT*R.
class MainRotorWake
{
public:
    enum class Regime
    {
        Normal = 0,
        Descent = 1,
        WindmillBrake = 2,
        TurbulentWake = 3,
        ReverseThrust = 4, // outside the positive-thrust descent model
    };

    struct Output
    {
        double induced = 0.0;       // normalized downwash, positive through a lifting disk
        double inflow = 0.0;        // normalized flow at the disk
        double skewDeg = 0.0;       // wake skew from the shaft axis
        double tailWake = 0.0;      // attenuated wake magnitude at the tail station
        Regime regime = Regime::Normal;
        double targetInduced = 0.0;
        double empiricalBlend = 0.0;
        double axialOverHover = 0.0;
    };

    struct StationSample
    {
        double induced = 0.0;       // normalized local wake velocity at the station
        double attenuation = 0.0;   // local wake fraction relative to the rotor mean
        double axial = 0.0;         // normalized aft wake component, body X negative
        double downward = 0.0;      // normalized downward wake component, body Z positive

        // Components above describe AIR motion, not aircraft-relative velocity.
        // Consumers already have V_aircraft - V_ambient (including station rates).
        // Therefore V_relative = V_base - V_induced, in the same body axes.
        double relativeAxial(double base, double velocityScale) const
        {
            return base - axial * velocityScale;
        }
        double relativeDownward(double base, double velocityScale) const
        {
            return base - downward * velocityScale;
        }
    };

    void reset(double induced = 0.0)
    {
        induced_ = induced;
        lastSkewDeg_ = 0.0;
        regime_ = Regime::Normal;
    }

    Output update(double dt, double ct, double muX, double muY, double axialFlow)
    {
        const double mu = std::sqrt(muX * muX + muY * muY);
        // Positive-thrust descent only. For nonpositive thrust retain a zero
        // target and decay the existing wake; inverted-load physics is not validated.
        const auto target = VrsFlightTrial::evaluate(std::max(0.0, ct), mu, axialFlow);
        const double targetInduced = target.induced;
        const double empiricalBlend = target.lowSpeedWeight * target.descentWeight;
        Regime targetRegime = Regime::Normal;
        if (ct < 0.0) targetRegime = Regime::ReverseThrust;
        else if (ct > 0.0 && axialFlow < 0.0 && mu < 0.95 * std::sqrt(ct/2.0))
        {
            if (target.axialOverHover <= -2.1) targetRegime = Regime::WindmillBrake;
            else if (empiricalBlend > 0.0) targetRegime = Regime::TurbulentWake;
            else targetRegime = Regime::Descent;
        }
        // Preserve the previous response-time endpoints, but blend continuously.
        // Regime labels are diagnostics, not switches that freeze the state.
        const double timeConstant = 0.18 + 0.17 * empiricalBlend;
        const double blend = 1.0 - std::exp(-std::max(0.0, dt) / timeConstant);
        induced_ += (targetInduced - induced_) * blend;
        regime_ = targetRegime;

        Output output;
        output.induced = induced_;
        output.inflow = axialFlow + induced_;
        output.skewDeg = std::atan2(mu, std::max(0.01, std::abs(output.inflow))) * 57.29577951308232;
        output.tailWake = induced_ * tailWakeFactor(output.skewDeg);
        output.regime = regime_;
        output.targetInduced = targetInduced;
        output.empiricalBlend = empiricalBlend;
        output.axialOverHover = target.axialOverHover;
        lastSkewDeg_ = output.skewDeg;
        return output;
    }

    // EFM CTA is half conventional CT and MuZS is descent-positive.
    // Blade relative flow is upward-positive: LambdaMR = -output.inflow.
    Output updateFromEfm(double dt, double halfCt, double muX, double muY, double muZS)
    {
        return update(dt, 2.0 * halfCt, muX, muY, -muZS);
    }

    StationSample sampleStation(double aftDistanceR, double verticalOffsetR) const
    {
        // Contracted wake tube. Skew is measured from vertical, so a downstream
        // station sees a vertical wake drop proportional to cot(skew), not tan(skew).
        const double skewRad = lastSkewDeg_ * 0.017453292519943295;
        const double wakeDepthR = aftDistanceR / std::max(0.20, std::tan(skewRad));
        const double contractedRadiusR = 0.70 + 0.08 * std::min(1.5, aftDistanceR);
        const double spreadR = contractedRadiusR + 0.10 * std::sin(skewRad);
        const double verticalErrorR = verticalOffsetR + wakeDepthR;
        const double footprint = std::exp(-0.5 * std::pow(verticalErrorR / std::max(0.10, spreadR), 2));

        StationSample sample;
        sample.attenuation = std::max(0.0, std::min(1.0, footprint));
        sample.induced = induced_ * sample.attenuation;
        sample.axial = -sample.induced * std::sin(skewRad);
        sample.downward = sample.induced * std::cos(skewRad);
        return sample;
    }

private:
    static double tailWakeFactor(double skewDeg)
    {
        // The tail sees less wake as forward speed convects it aft/downward.
        return std::max(0.0, std::min(0.55, 0.55 - 0.005 * skewDeg));
    }

    double induced_ = 0.0;
    double lastSkewDeg_ = 0.0;
    Regime regime_ = Regime::Normal;
};
