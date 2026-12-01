#pragma once
#include "ExperimentalFinWake.h"
#include "../ShadowRotorDisk.h"

namespace FlightModelProfiles {
    struct FinDirection {
        ShadowModels::Vector normal{};
        bool geometryValid=false;
    };
    inline FinDirection finDiskDirection(const double* beta,const double* psi,const double* lag,
        const double* health,int count,double radius,double hinge,double incidence){
        FinDirection out;out.normal={std::sin(incidence),0,std::cos(incidence)};
        if(count!=5)return out;
        for(int b=0;b<count;++b)if(!std::isfinite(health[b])||health[b]<.999999)return out;
        const auto disk=ShadowModels::fromBladeSamples(beta,psi,lag,count,radius,hinge,incidence);
        if(!disk.valid)return out;
        out.normal=disk.normal;out.geometryValid=true;return out;
    }
    struct FinVectorChange {
        double relativeY=0,relativeZ=0,angleDeg=0;
        TailSurface::Force delta{};
    };
    // X wake has already been supplied to EmpennageModule through wakeAtVT.
    // Recompute the entire fin force for lateral/vertical air, including the
    // changed XY section angle and its lift/drag coefficients, then apply once.
    template<class Polar>
    inline FinVectorChange finVectorWake(double vx,double vy,double vz,double airY,double airZ,
        double density,double area,double incidence,Polar polar){
        FinVectorChange out;out.relativeY=vy-airY;out.relativeZ=vz-airZ;
        const double degrees=57.29577951308232;
        auto evaluate=[&](double y,double z,double& angle){
            angle=TailSurface::sectionAngle(TailSurface::Plane::Vertical,vx,y,z)*degrees+incidence;
            double cl=0,cd=0;polar(angle,cl,cd);
            return TailSurface::forces(TailSurface::Plane::Vertical,vx,y,z,density,area,cl,cd);
        };
        double beforeAngle=0;
        const auto before=evaluate(vy,vz,beforeAngle),after=evaluate(out.relativeY,out.relativeZ,out.angleDeg);
        if(airY!=0||airZ!=0)out.delta={after.x-before.x,after.y-before.y,after.z-before.z};
        return out;
    }
}
