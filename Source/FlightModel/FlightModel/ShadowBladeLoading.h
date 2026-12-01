#pragma once
#include "ShadowRotorDisk.h"
#include <cstdint>

// Read-only diagnostics of the ACTUAL blade-element inputs/forces. No result
// from this observer is supplied to the rotor, drivetrain or tail forces.
namespace RotorLoading
{
    constexpr int Blades=5,Stations=8;
    enum Channel {WindowTime=0,Sequence,Ready,Health,ReverseFraction,GroundGain,ForceError,ThrustError,
        Nx,Ny,Nz,OriginX,OriginY,OriginZ,PlaneRms,PlaneValid,
        GammaMean=16,GammaCos=24,GammaSin=32,SpanResidual=40,
        SpanThrustDelta=48,SpanTorqueDelta,TorqueError,UnresolvedGamma,Count};
    inline const std::array<const char*,Count>& names(){
        static const std::array<const char*,Count> n{{
            "DBG_BL_TIME","DBG_BL_SEQUENCE","DBG_BL_READY","DBG_BL_HEALTH","DBG_BL_REVERSE","DBG_BL_GE",
            "DBG_BL_FORCE_ERROR","DBG_BL_THRUST_ERROR","DBG_BL_NX","DBG_BL_NY","DBG_BL_NZ",
            "DBG_BL_ORIGIN_X","DBG_BL_ORIGIN_Y","DBG_BL_ORIGIN_Z","DBG_BL_PLANE_RMS","DBG_BL_PLANE_VALID",
            "DBG_BL_G0_0","DBG_BL_G0_1","DBG_BL_G0_2","DBG_BL_G0_3","DBG_BL_G0_4","DBG_BL_G0_5","DBG_BL_G0_6","DBG_BL_G0_7",
            "DBG_BL_GC_0","DBG_BL_GC_1","DBG_BL_GC_2","DBG_BL_GC_3","DBG_BL_GC_4","DBG_BL_GC_5","DBG_BL_GC_6","DBG_BL_GC_7",
            "DBG_BL_GS_0","DBG_BL_GS_1","DBG_BL_GS_2","DBG_BL_GS_3","DBG_BL_GS_4","DBG_BL_GS_5","DBG_BL_GS_6","DBG_BL_GS_7",
            "DBG_BL_RES_0","DBG_BL_RES_1","DBG_BL_RES_2","DBG_BL_RES_3","DBG_BL_RES_4","DBG_BL_RES_5","DBG_BL_RES_6","DBG_BL_RES_7",
            "DBG_BL_SPAN_THRUST","DBG_BL_SPAN_TORQUE","DBG_BL_TORQUE_ERROR","DBG_BL_UNRESOLVED"
        }};return n;
    }
    struct Section {
        double ut=0,ur=0,up=0,rho=0,chord=0,width=0,cl=0,cd=0;
        double fp=0,ft=0,fr=0; // original source signs, before blade health/Kge/inertia
    };
    struct Projection {
        double gamma=0,residual2=0,lift2=0,forceError=0;
        double rebuiltP=0,rebuiltT=0,rebuiltR=0,deltaP=0,deltaT=0,deltaR=0;
        bool valid=false;
    };
    inline Projection project(const Section& s){
        Projection o;
        const double values[]={s.ut,s.ur,s.up,s.rho,s.chord,s.width,s.cl,s.cd,s.fp,s.ft,s.fr};
        for(double v:values)if(!std::isfinite(v))return o;
        if(s.rho<=0||s.chord<=0||s.width<=0||std::abs(s.ut)<1e-8||s.cd<0)return o;
        const double speed=std::hypot(std::hypot(s.ut,s.ur),s.up);
        const double cg=std::abs(s.ut)/std::hypot(s.ut,s.ur);
        const double k=.5*s.rho*s.chord*s.width*speed;
        const double dp=k*s.cd*s.up,dt=k*s.cd*s.ut,dr=k*s.cd*s.ur;
        o.rebuiltP=k*s.cl*s.ut/cg+dp;
        o.rebuiltT=-k*s.cl*s.up*cg+dt;
        o.rebuiltR=-k*s.cl*(s.up/s.ut)*cg*s.ur+dr;
        o.forceError=std::max({std::abs(o.rebuiltP-s.fp),std::abs(o.rebuiltT-s.ft),std::abs(o.rebuiltR-s.fr)});
        const double lp=s.fp-dp,lt=s.ft-dt,lr=s.fr-dr;
        // Source FT is resisting-positive. In the right-handed (radial-out,
        // tangent, blade-up) basis, U_air=(UR,-UT,UP), F_lift=(LR,-LT,LP).
        // A radial bound vortex predicts (LP,LT,LR)=rho*dr*Gamma*(UT,-UP,0).
        const double chord2=s.ut*s.ut+s.up*s.up;
        o.gamma=(lp*s.ut-lt*s.up)/(s.rho*s.width*chord2);
        const double pp=s.rho*s.width*o.gamma*s.ut,pt=-s.rho*s.width*o.gamma*s.up;
        o.residual2=(lp-pp)*(lp-pp)+(lt-pt)*(lt-pt)+lr*lr;
        o.lift2=lp*lp+lt*lt+lr*lr;
        o.deltaP=pp+dp-s.fp;o.deltaT=pt+dt-s.ft;o.deltaR=dr-s.fr;
        o.valid=std::isfinite(o.gamma*o.gamma)&&std::isfinite(o.residual2)&&std::isfinite(o.lift2)
            &&std::isfinite(o.forceError)&&std::isfinite(o.deltaP)&&std::isfinite(o.deltaT)&&std::isfinite(o.deltaR);
        return o;
    }
    class Observer {
        static constexpr double Pi=3.141592653589793;
        std::array<double,Count> output_{},frame_{},sum_{};
        std::array<double,Stations> frameResidual_{},frameLift_{},frameGamma2_{},sumResidual_{},sumLift_{},sumGamma2_{},width_{};
        std::array<double,Blades> beta_{},psi_{},lag_{};
        std::uint64_t seen_=0;
        double phase_=0,lastTime_=0,frameThrust_=0,frameTorque_=0;
        double minHealth_=1,maxForceError_=0,maxThrustError_=0,maxTorqueError_=0;
        bool frameValid_=true,dirty_=true;
        unsigned long long cycles_=0;
        void clearWindow(){
            phase_=0;sum_.fill(0);sumResidual_.fill(0);sumLift_.fill(0);sumGamma2_.fill(0);
            minHealth_=1;maxForceError_=maxThrustError_=maxTorqueError_=0;
        }
        void invalidate(){
            clearWindow();if(output_[Ready]!=0){output_[Ready]=output_[PlaneValid]=0;dirty_=true;}
        }
    public:
        void reset(){output_.fill(0);clearWindow();lastTime_=0;cycles_=0;dirty_=true;beginFrame();}
        void beginFrame(){
            frame_.fill(0);frameResidual_.fill(0);frameLift_.fill(0);frameGamma2_.fill(0);
            frame_[Health]=1;seen_=0;frameValid_=true;frameThrust_=frameTorque_=0;
        }
        void add(int blade,int station,const Section& s,double psi,double beta,double lag,double hinge,double arm,double health){
            if(blade<0||blade>=Blades||station<0||station>=Stations){frameValid_=false;return;}
            const auto bit=std::uint64_t(1)<<(blade*Stations+station);
            if(seen_&bit){frameValid_=false;return;}seen_|=bit;
            if(!(std::isfinite(psi)&&std::isfinite(beta)&&std::isfinite(lag)&&std::isfinite(health)
                &&std::isfinite(hinge)&&std::isfinite(arm))||health<0||health>1){frameValid_=false;return;}
            const auto p=project(s);if(!p.valid){frameValid_=false;return;}
            if(station==0){beta_[blade]=beta;psi_[blade]=psi;lag_[blade]=lag;}
            frame_[Health]=std::min(frame_[Health],health);width_[station]=s.width;
            const double gamma=p.gamma*health;
            frame_[GammaMean+station]+=gamma/Blades;
            frame_[GammaCos+station]+=2*gamma*std::cos(psi)/Blades;
            frame_[GammaSin+station]+=2*gamma*std::sin(psi)/Blades;
            frameGamma2_[station]+=gamma*gamma/Blades;
            frameResidual_[station]+=health*health*p.residual2;
            frameLift_[station]+=health*health*p.lift2;
            frame_[ForceError]=std::max(frame_[ForceError],p.forceError*health);
            if(s.ut<0)frame_[ReverseFraction]+=1.0/(Blades*Stations);
            const double sb=std::sin(beta),cb=std::cos(beta),sd=std::sin(lag),cd=std::cos(lag);
            frameThrust_+=(p.rebuiltP*cb+p.rebuiltR*sb)*health;
            frameTorque_+=(-hinge*(p.rebuiltR*cb*sd-p.rebuiltT*cd-p.rebuiltP*sb*sd)+arm*p.rebuiltT*cb)*health;
            frame_[SpanThrustDelta]+=(p.deltaP*cb+p.deltaR*sb)*health;
            frame_[SpanTorqueDelta]+=(-hinge*(p.deltaR*cb*sd-p.deltaT*cd-p.deltaP*sb*sd)+arm*p.deltaT*cb)*health;
        }
        void finish(double time,double dt,double omega,double radius,double hinge,double incidence,
                    double groundGain,double thrustReference,double torqueReference){
            if(!std::isfinite(time)||!std::isfinite(dt)||!std::isfinite(omega)||dt<=0||omega<=0){invalidate();return;}
            if(time<lastTime_){output_.fill(0);clearWindow();cycles_=0;dirty_=true;}lastTime_=time;
            const auto all=(std::uint64_t(1)<<(Blades*Stations))-1;
            if(!frameValid_||seen_!=all||omega*dt>2*Pi||!std::isfinite(thrustReference)||!std::isfinite(torqueReference)
                ||!std::isfinite(groundGain)){invalidate();return;}
            const auto disk=ShadowModels::fromBladeSamples(beta_.data(),psi_.data(),lag_.data(),Blades,radius,hinge,incidence);
            if(!disk.valid){invalidate();return;}
            frame_[Nx]=disk.normal.x;frame_[Ny]=disk.normal.y;frame_[Nz]=disk.normal.z;
            frame_[OriginX]=disk.origin.x;frame_[OriginY]=disk.origin.y;frame_[OriginZ]=disk.origin.z;
            frame_[PlaneRms]=disk.residualRms*disk.residualRms;
            frame_[GroundGain]=groundGain;
            frame_[ThrustError]=std::abs(frameThrust_-thrustReference);
            frame_[TorqueError]=std::abs(frameTorque_-torqueReference);
            double remaining=omega*dt;
            while(remaining>1e-12){ // <= two pieces: normal step bounded to one revolution
                const double portion=std::min(remaining,2*Pi-phase_);
                for(int k=0;k<Count;++k)sum_[k]+=frame_[k]*portion;
                for(int s=0;s<Stations;++s){sumResidual_[s]+=frameResidual_[s]*portion;sumLift_[s]+=frameLift_[s]*portion;sumGamma2_[s]+=frameGamma2_[s]*portion;}
                minHealth_=std::min(minHealth_,frame_[Health]);
                maxForceError_=std::max(maxForceError_,frame_[ForceError]);
                maxThrustError_=std::max(maxThrustError_,frame_[ThrustError]);
                maxTorqueError_=std::max(maxTorqueError_,frame_[TorqueError]);
                phase_+=portion;remaining-=portion;
                if(phase_>=2*Pi-1e-10){
                    for(int k=0;k<Count;++k)output_[k]=sum_[k]/phase_;
                    output_[WindowTime]=time-remaining/omega;output_[Sequence]=double(++cycles_);output_[Ready]=1;
                    output_[Health]=minHealth_;output_[PlaneValid]=minHealth_>=.999999?1:0;
                    const double length=std::hypot(std::hypot(output_[Nx],output_[Ny]),output_[Nz]);
                    for(int k=Nx;k<=Nz;++k)output_[k]/=length;
                    output_[PlaneRms]=std::sqrt(std::max(0.0,output_[PlaneRms]));
                    output_[ForceError]=maxForceError_;output_[ThrustError]=maxThrustError_;output_[TorqueError]=maxTorqueError_;
                    double gammaEnergy=0,higher=0;
                    for(int s=0;s<Stations;++s){
                        output_[SpanResidual+s]=sumLift_[s]>1e-20?std::sqrt(std::max(0.0,sumResidual_[s]/sumLift_[s])):0;
                        const double square=sumGamma2_[s]/phase_,g=output_[GammaMean+s],gc=output_[GammaCos+s],gs=output_[GammaSin+s];
                        gammaEnergy+=width_[s]*square;
                        higher+=width_[s]*std::max(0.0,square-g*g-.5*(gc*gc+gs*gs));
                    }
                    output_[UnresolvedGamma]=gammaEnergy>1e-20?std::sqrt(higher/gammaEnergy):0;
                    dirty_=true;clearWindow();
                }
            }
        }
        bool dirty()const{return dirty_;}
        const std::array<double,Count>& values()const{return output_;}
        void published(){dirty_=false;}
    };
}
