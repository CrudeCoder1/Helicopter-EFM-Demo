#pragma once
#include <algorithm>
#include <cmath>
#include "../FlightModel/LowSpeedInflow.h"

// Shared audio observer. Never feeds forces, moments, controls or drivetrain state.
// BuffetCue.lua is retained as the equal-cadence test reference.
namespace BuffetAudio {
// Wire format shared with AH6L_Engine.lua. Keep this stable across DLL/Lua updates.
constexpr unsigned LevelCount=1024;
constexpr unsigned PayloadCount=LevelCount*LevelCount;
constexpr unsigned CarrierTag=5;
constexpr unsigned CarrierScale=8*PayloadCount;
inline bool finite(double x) { return std::isfinite(x) && std::abs(x)<1e6; }
inline double smooth(double x) { return LowSpeedInflow::smooth(x); }
struct Inputs {
    double pitch=0, roll=0, nr=0, ct=0, mu=0, axialOverHover=0, target=0;
    double tailAngle=0, tailVx=0, tailVz=0;
};
struct State {
    double cyclic=0, regime=0, rateX=0, rateY=0, lastPitch=0, lastRoll=0;
    bool haveLast=false;
    void reset() { *this=State{}; }
    void update(double dt,const Inputs& in) {
        if(!finite(dt) || dt<=0) { reset(); return; }
        const bool sane=finite(in.pitch) && finite(in.roll) && finite(in.nr)
            && in.nr>=50 && std::abs(in.pitch)<=1.1 && std::abs(in.roll)<=1.1;
        if(!sane) { haveLast=false; rateX=rateY=0; }
        else {
            if(!haveLast) { lastPitch=in.pitch; lastRoll=in.roll; haveLast=true; }
            const double k=1-std::exp(-dt/.025);
            rateX+=((in.pitch-lastPitch)/dt-rateX)*k;
            rateY+=((in.roll-lastRoll)/dt-rateY)*k;
            lastPitch=in.pitch; lastRoll=in.roll;
        }
        const double desiredCyclic=sane?smooth((std::hypot(rateX,rateY)-1)/2):0;
        cyclic+=(desiredCyclic-cyclic)*(1-std::exp(-dt/(desiredCyclic>cyclic?.04:.016)));

        double vrs=0,tail=0;
        if(finite(in.ct) && finite(in.mu) && finite(in.axialOverHover)
            && finite(in.target) && finite(in.nr) && in.ct>1e-8 && in.nr>=50 && in.target>0) {
            const double vh=std::sqrt(in.ct/2), x=std::abs(in.mu)/vh, z=in.axialOverHover;
            if(z<-.2 && x<.95) {
                const double baseline=LowSpeedInflow::evaluate(in.ct,in.mu,z*vh).induced;
                vrs=smooth(((in.target-baseline)/vh-.01)/.18);
            }
            if(finite(in.tailAngle) && finite(in.tailVx) && finite(in.tailVz))
                tail=smooth((in.tailAngle-11)/8)*(1-smooth((in.tailAngle-35)/25))
                    *smooth((std::hypot(in.tailVx,in.tailVz)-20)/25);
        }
        // ETL stays disabled. Tail/VRS cues are provisional, not stall physics.
        const double desiredRegime=std::max(vrs,tail*.85);
        regime+=(desiredRegime-regime)*(1-std::exp(-dt/(desiredRegime>regime?.35:.8)));
        if(!finite(in.nr) || in.nr<10) cyclic=regime=0;
    }
    double carrier() const {
        // Two 10-bit levels and a tag, exactly representable as float32.
        // The reserved thrust fields carry audio metadata, NOT physical thrust.
        const auto bin=[](double value) { return static_cast<unsigned>(std::round(
            std::max(0.0,std::min(1.0,value))*(LevelCount-1))); };
        return (CarrierTag*PayloadCount+bin(cyclic)+LevelCount*bin(regime))/static_cast<double>(CarrierScale);
    }
};
}
