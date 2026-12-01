#pragma once
#include "ShadowWake3D.h"
#include "ShadowDrivetrain.h"
#include "TailSurface.h"
#include "NACA0015_airfoil.h"

// A read-only observer of supplied snapshots. No reference/pointer to active FM
// state, controls, force containers, governor or rotor speed is accepted.
namespace ShadowModels
{
    enum Diagnostic {
        WakeTime,HubX,HubY,HubZ,HtX,HtY,HtZ,VtX,VtY,VtZ,TrX,TrY,TrZ,
        HtDelay,WakeValid,HistoryReady,HtPitch,VtYaw,UniformJ,MomentsValid,
        InertiaAccel,LossAccel,ShaftEngineAccel,ShaftRotorAccel,FrictionStep,
        EnergyResidual,ClutchDissipation,DriveValid,HtCoverage,SourceVi,StepDt,Count
    };
    inline const std::array<const char*,Count>& diagnosticNames(){
        static const std::array<const char*,Count> names{{
            "DBG_SH_WAKE_TIME","DBG_SH_HUB_X","DBG_SH_HUB_Y","DBG_SH_HUB_Z",
            "DBG_SH_HT_X","DBG_SH_HT_Y","DBG_SH_HT_Z","DBG_SH_VT_X","DBG_SH_VT_Y","DBG_SH_VT_Z",
            "DBG_SH_TR_X","DBG_SH_TR_Y","DBG_SH_TR_Z","DBG_SH_HT_DELAY","DBG_SH_WAKE_VALID",
            "DBG_SH_HISTORY_READY","DBG_SH_HT_PITCH","DBG_SH_VT_YAW","DBG_SH_UNIFORM_J","DBG_SH_MOMENTS_VALID",
            "DBG_SH_INERTIA_ACCEL","DBG_SH_LOSS_ACCEL","DBG_SH_SHAFT_ENGINE_ACCEL","DBG_SH_SHAFT_ROTOR_ACCEL",
            "DBG_SH_FRICTION_STEP","DBG_SH_ENERGY_RESIDUAL","DBG_SH_CLUTCH_DISSIPATION","DBG_SH_DRIVE_VALID",
            "DBG_SH_HT_COVERAGE","DBG_SH_SOURCE_VI","DBG_SH_STEP_DT"
        }};
        return names;
    }
    struct LabInput {
        double time=0,induced=0,radius=13.675,density=0;
        Vector hubVelocity{},diskDown{0,0,1},htPosition{},vtPosition{},trPosition{};
        Vector htBase{},vtBase{};
        double htArea=8.5,vtArea=9.6,htArm=0,htHeight=0,vtArm=0;
        double htIncidence=2,vtIncidence=2,htStall=15,htSeparated=25;
        DriveInput drive{};
    };
    inline double lookup(const double* xs,const double* ys,int n,double x){
        int i=1;while(i<n-1&&xs[i]<x)++i;
        return ys[i-1]+(ys[i]-ys[i-1])*(x-xs[i-1])/(xs[i]-xs[i-1]);
    }
    inline TailSurface::Force surface(Vector velocity,bool ht,const LabInput& in){
        const auto plane=ht?TailSurface::Plane::Horizontal:TailSurface::Plane::Vertical;
        const double alpha=TailSurface::sectionAngle(plane,velocity.x,velocity.y,velocity.z)*57.29577951308232
            +(ht?in.htIncidence:in.vtIncidence);
        double cl=lookup(_NACA0015full_AoA,_NACA0015_CL,_NACA0015full_Points,std::abs(alpha));
        const double cd=lookup(_NACA0015_AoA,_NACA0015_CD,_NACA0015_Points,std::abs(alpha));
        if(ht){
            const double w=std::max(0.0,std::min(1.0,(std::abs(alpha)-in.htStall)/(in.htSeparated-in.htStall)));
            cl=cl*(1-w)+w*std::abs(std::sin(2*alpha*0.017453292519943295));
        }
        if(alpha<0)cl=-cl;
        return TailSurface::forces(plane,velocity.x,velocity.y,velocity.z,in.density,ht?in.htArea:in.vtArea,cl,cd);
    }
    class FlightLab {
        SignedWake wake_;
        SignedWake::Sample ht_{},vt_{},tr_{};
        double lastWakeTime_=-1;
        std::array<double,Count> values_{};
    public:
        void reset(){wake_.reset();ht_={};vt_={};tr_={};lastWakeTime_=-1;values_.fill(0);}
        const std::array<double,Count>& update(const LabInput& in){
            if(!std::isfinite(in.time)){reset();return values_;}
            if(in.time<lastWakeTime_)reset();
            // Geometry/retarded loading at <=10 Hz; shaft counterfactuals and
            // local tail-force comparisons at the active simulation step.
            if(lastWakeTime_<0||in.time-lastWakeTime_>=0.1){
                lastWakeTime_=in.time;
                wake_.update(in.time,in.hubVelocity,in.diskDown,in.induced,in.radius);
                ht_=wake_.sample(in.htPosition);vt_=wake_.sample(in.vtPosition);tr_=wake_.sample(in.trPosition);
                values_[WakeTime]=in.time;
                values_[HubX]=in.hubVelocity.x;values_[HubY]=in.hubVelocity.y;values_[HubZ]=in.hubVelocity.z;
                values_[HtX]=ht_.air.x;values_[HtY]=ht_.air.y;values_[HtZ]=ht_.air.z;
                values_[VtX]=vt_.air.x;values_[VtY]=vt_.air.y;values_[VtZ]=vt_.air.z;
                values_[TrX]=tr_.air.x;values_[TrY]=tr_.air.y;values_[TrZ]=tr_.air.z;
                values_[HtDelay]=ht_.delay;values_[HtCoverage]=ht_.coverage;values_[SourceVi]=in.induced;
                values_[WakeValid]=ht_.valid&&vt_.valid&&tr_.valid?1:0;
                values_[HistoryReady]=ht_.historyReady&&vt_.historyReady&&tr_.historyReady?1:0;
            }
            if(values_[WakeValid]){
                const auto h=surface(in.htBase-ht_.air,true,in);
                const auto v=surface(in.vtBase-vt_.air,false,in);
                values_[HtPitch]=h.z*in.htArm-h.x*in.htHeight;
                values_[VtYaw]=v.y*in.vtArm;
            }else{values_[HtPitch]=values_[VtYaw]=0;}
            const auto drive=compare(in.drive);
            values_[StepDt]=in.drive.dt;
            values_[UniformJ]=drive.uniformJ;values_[MomentsValid]=drive.momentsValid?1:0;
            values_[InertiaAccel]=drive.inertiaOnly.rotorAccel;values_[LossAccel]=drive.lossOnly.rotorAccel;
            values_[ShaftEngineAccel]=drive.deliveredShaftOnly.engineAccel;
            values_[ShaftRotorAccel]=drive.deliveredShaftOnly.rotorAccel;
            values_[FrictionStep]=drive.frictionStep;values_[EnergyResidual]=drive.maxEnergyResidual;
            values_[ClutchDissipation]=drive.reference.clutchDissipation;values_[DriveValid]=drive.valid?1:0;
            for(double& v:values_)if(!std::isfinite(v)){v=0;values_[WakeValid]=values_[DriveValid]=0;}
            return values_;
        }
    };
}
