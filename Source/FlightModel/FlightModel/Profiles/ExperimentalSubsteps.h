#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <array>

namespace FlightModelProfiles {
    enum FrameChannel {FrameSteps=0,FrameSubDt,FrameDt,FrameFx,FrameFy,FrameFz,FrameMx,FrameMy,FrameMz,
        FrameEngineImpulse,FrameRotorImpulse,FrameEngineResidual,FrameRotorResidual,FrameSpeedGuard,
        FrameTransportFallback,FrameBudgetLimited,FrameValid,FrameEngineStart,FrameRotorStart,
        FrameForceCount,FrameMomentCount,FrameBladeScale,FrameBladeInvalid,FrameChannelCount};
    inline const std::array<const char*,FrameChannelCount>& frameChannelNames(){
        static const std::array<const char*,FrameChannelCount> names{{
            "EXP_NUM_STEPS","EXP_NUM_SUB_DT","EXP_NUM_FRAME_DT","EXP_NUM_FX","EXP_NUM_FY","EXP_NUM_FZ",
            "EXP_NUM_MX","EXP_NUM_MY","EXP_NUM_MZ","EXP_NUM_ENGINE_IMPULSE","EXP_NUM_ROTOR_IMPULSE",
            "EXP_NUM_ENGINE_RESIDUAL","EXP_NUM_ROTOR_RESIDUAL","EXP_NUM_SPEED_GUARD","EXP_NUM_TRANSPORT_FALLBACK",
            "EXP_NUM_BUDGET_LIMITED","EXP_NUM_VALID","EXP_NUM_ENGINE_START","EXP_NUM_ROTOR_START",
            "EXP_NUM_FORCE_COUNT","EXP_NUM_MOMENT_COUNT","EXP_NUM_BLADE_SCALE","EXP_NUM_BLADE_INVALID"}};return names;
    }
    struct SubstepPlan {int count=0;double dt=0;bool valid=false,budgetLimited=false;};
    inline SubstepPlan planSubsteps(double frameDt,double maximumStep=.001,int budget=64){
        SubstepPlan out;
        if(!std::isfinite(frameDt)||frameDt<=0||!std::isfinite(maximumStep)||maximumStep<=0||budget<1)return out;
        const double wanted=std::max(1.0,std::ceil(frameDt/maximumStep-1e-12));
        out.budgetLimited=wanted>budget;out.count=out.budgetLimited?budget:int(wanted);
        out.dt=frameDt/out.count;out.valid=true;return out;
    }
    struct FrameVector {double x=0,y=0,z=0;};
    struct FrameWrench {FrameVector force{},moment{};};
    template<class Forces,class Moments>
    inline void weightAppendedForces(Forces& forces,Moments& moments,std::size_t firstForce,std::size_t firstMoment,
        double weight,FrameWrench& wrench){
        for(std::size_t i=firstForce;i<forces.size();++i){
            auto& f=forces[i];f.dir.x*=weight;f.dir.y*=weight;f.dir.z*=weight;
            wrench.force.x+=f.dir.x;wrench.force.y+=f.dir.y;wrench.force.z+=f.dir.z;
            // Preserve each component's original position. Averaging positions
            // separately would lose the correlation between moving blades and force.
            wrench.moment.x+=f.pos.y*f.dir.z-f.pos.z*f.dir.y;
            wrench.moment.y+=f.pos.z*f.dir.x-f.pos.x*f.dir.z;
            wrench.moment.z+=f.pos.x*f.dir.y-f.pos.y*f.dir.x;
        }
        for(std::size_t i=firstMoment;i<moments.size();++i){
            auto& m=moments[i];m.x*=weight;m.y*=weight;m.z*=weight;
            wrench.moment.x+=m.x;wrench.moment.y+=m.y;wrench.moment.z+=m.z;
        }
    }
    template<class Data> struct FrameClock {
        Data& data;double end,dt;
        explicit FrameClock(Data& d):data(d),end(d.time),dt(d.deltaTime){}
        ~FrameClock(){data.time=end;data.deltaTime=dt;}
    };
    struct SubstepFrame {SubstepPlan plan{};FrameWrench applied{};};
    template<class Data,class Forces,class Moments,class Advance>
    inline SubstepFrame integrateAeroFrame(Data& data,Forces& forces,Moments& moments,Advance advance,
        double maximumStep=.001,int budget=64){
        SubstepFrame out;out.plan=planSubsteps(data.deltaTime,maximumStep,budget);
        if(!std::isfinite(data.time)){out.plan.valid=false;out.plan.count=0;return out;}
        if(!out.plan.valid)return out;
        FrameClock<Data> clock(data);
        const double weight=1.0/out.plan.count;
        for(int i=0;i<out.plan.count;++i){
            data.deltaTime=out.plan.dt;
            data.time=i+1==out.plan.count?clock.end:clock.end-clock.dt+(i+1)*out.plan.dt;
            const auto firstForce=forces.size(),firstMoment=moments.size();
            advance();
            weightAppendedForces(forces,moments,firstForce,firstMoment,weight,out.applied);
        }
        return out;
    }
}
