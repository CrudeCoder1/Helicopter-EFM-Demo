#pragma once
#include "Freewheel.h"
#include <algorithm>
#include <cmath>

namespace ShadowModels
{
    struct BladeMass {
        double weight=40,gravity=32.174,hingeOffset=0.46,rootFromHinge=1.125,tipFromHinge=13.215;
        double firstMoment=3.5,hingeInertia=85;
        int blades=5;
        double mass()const{return weight/gravity;}
        bool admissibleMoments()const{
            if(weight<=0||gravity<=0||tipFromHinge<=0||firstMoment<0||hingeInertia<0)return false;
            // Conservative support [0,tip]: allow grip mass inside root cutoff.
            return firstMoment<=mass()*tipFromHinge
                &&firstMoment*firstMoment<=mass()*hingeInertia+1e-10
                &&hingeInertia<=tipFromHinge*firstMoment+1e-10;
        }
        double rotorFromDeclaredMoments()const{
            return blades*(hingeInertia+2*hingeOffset*firstMoment+hingeOffset*hingeOffset*mass());
        }
        double uniformRotor()const{
            const double a=hingeOffset+rootFromHinge,b=hingeOffset+tipFromHinge;
            return blades*mass()*(a*a+a*b+b*b)/3.0;
        }
        double linearDensityRotor(double taper)const{
            // dM/dx proportional to 1+taper*(2x-1), x in [0,1]. Nonnegative
            // for |taper|<=1; a scenario family, not measured AH-6 blade data.
            if(std::abs(taper)>1)return 0;
            const double a=hingeOffset+rootFromHinge,b=hingeOffset+tipFromHinge;
            return uniformRotor()+blades*mass()*taper*(b*b-a*a)/6.0;
        }
    };
    inline double reflectedInertia(double inertia,double speedRatio){return inertia*speedRatio*speedRatio;}
    inline double kineticEnergy(double inertia,double speed){return 0.5*inertia*speed*speed;}

    // Passive rotor-side loss, independent of engine power or clutch state.
    // Constants deliberately anchor to the existing running law near nominal
    // speed; this is a sensitivity case, NOT a measured coast-down fit.
    inline double passiveRotorLoss(double speed,double reference){
        if(reference<=0)return 0;
        return 12.0*speed/std::hypot(speed,1.0)+30.0*speed/reference;
    }
    inline double legacyShutdownLoss(double speed,double inertia,double reference=49.7419){
        if(speed<=0)return 0;
        return std::max(0.0,(inertia/600.0)*(24+0.79*speed*speed)-0.24*speed*speed)
            +(inertia/600.0)*60*std::max(0.0,1-speed/(0.05*reference));
    }
    struct DriveStep {
        Freewheel::Result state{0,0,0,0,false};
        double engineAccel=0,rotorAccel=0,clutchDissipation=0,energyResidual=0;
        bool valid=false;
    };
    inline DriveStep step(double we,double wr,double qe,double qr,double je,double jr,double dt)
    {
        DriveStep o;
        if(!(std::isfinite(we)&&std::isfinite(wr)&&std::isfinite(qe)&&std::isfinite(qr)
            &&std::isfinite(je)&&std::isfinite(jr)&&std::isfinite(dt))||dt<=0||je<=0||jr<=0)return o;
        o.state=Freewheel::step(we,wr,qe,qr,je,jr,dt);
        o.engineAccel=(o.state.engineSpeed-we)/dt;o.rotorAccel=(o.state.rotorSpeed-wr)/dt;
        const double freeE=we+dt*qe/je,freeR=wr+dt*qr/jr;
        if(o.state.engaged)o.clutchDissipation=0.5*(je*jr/(je+jr))*std::pow(freeE-freeR,2);
        // Exact work for constant external torques during free evolution, then
        // the dissipative clutch projection. No clipping is hidden in the ledger.
        const double work=dt*(qe*(we+freeE)/2+qr*(wr+freeR)/2);
        o.energyResidual=kineticEnergy(je,o.state.engineSpeed)+kineticEnergy(jr,o.state.rotorSpeed)
            -kineticEnergy(je,we)-kineticEnergy(jr,wr)-work+o.clutchDissipation;
        o.valid=o.state.engineSpeed>=0&&o.state.rotorSpeed>=0&&std::isfinite(o.energyResidual);
        return o;
    }
    struct DriveInput {
        double engineSpeed=0,rotorSpeed=0,engineGross=0,engineLoss=0;
        double mainDrive=0,tailLoad=0,brakeLoad=0,frictionLoad=0;
        double engineJ=150,rotorJ=350,reference=49.7419,dt=0;
        BladeMass blade{};
    };
    struct DriveStudy {
        DriveStep reference,inertiaOnly,lossOnly,deliveredShaftOnly,combined;
        double uniformJ=0,frictionStep=0,maxEnergyResidual=0;
        bool momentsValid=false,valid=false;
    };
    inline DriveStudy compare(const DriveInput& in)
    {
        DriveStudy o;
        if(!(in.reference>0&&in.blade.gravity>0&&in.blade.weight>0&&in.blade.blades>0
            &&in.blade.tipFromHinge>in.blade.rootFromHinge))return o;
        o.uniformJ=in.blade.uniformRotor();o.momentsValid=in.blade.admissibleMoments();
        const double qe=in.engineGross-in.engineLoss;
        const double qr=in.mainDrive+in.tailLoad+in.brakeLoad+in.frictionLoad;
        const double passiveQr=in.mainDrive+in.tailLoad+in.brakeLoad-passiveRotorLoss(in.rotorSpeed,in.reference);
        o.reference=step(in.engineSpeed,in.rotorSpeed,qe,qr,in.engineJ,in.rotorJ,in.dt);
        o.inertiaOnly=step(in.engineSpeed,in.rotorSpeed,qe,qr,in.engineJ,o.uniformJ,in.dt);
        o.lossOnly=step(in.engineSpeed,in.rotorSpeed,qe,passiveQr,in.engineJ,in.rotorJ,in.dt);
        // Bracket a different interpretation of reported shaft power. Dropping
        // the legacy internal loss requires a governor/engine revalidation;
        // this counterfactual must NEVER be silently activated.
        o.deliveredShaftOnly=step(in.engineSpeed,in.rotorSpeed,in.engineGross,qr,in.engineJ,in.rotorJ,in.dt);
        o.combined=step(in.engineSpeed,in.rotorSpeed,in.engineGross,passiveQr,in.engineJ,o.uniformJ,in.dt);
        o.frictionStep=legacyShutdownLoss(in.rotorSpeed,in.rotorJ,in.reference)
            -(in.rotorSpeed>0?12+30*in.rotorSpeed/in.reference:0);
        o.valid=o.reference.valid&&o.inertiaOnly.valid&&o.lossOnly.valid&&o.deliveredShaftOnly.valid&&o.combined.valid;
        o.maxEnergyResidual=std::max({std::abs(o.reference.energyResidual),std::abs(o.inertiaOnly.energyResidual),
            std::abs(o.lossOnly.energyResidual),std::abs(o.deliveredShaftOnly.energyResidual),std::abs(o.combined.energyResidual)});
        return o;
    }
}
