#pragma once
#include "../TailSurface.h"

namespace FlightModelProfiles
{
    struct FinWakeChange {
        double relativeZ=0;
        TailSurface::Force dragDelta{};
    };
    // The vertical fin's section is XY: adding induced Z air motion leaves its
    // section angle and sectional lift unchanged. Only full-vector drag changes.
    // Velocities are aircraft-relative air, ft/s; wakeZ is induced AIR, down-positive.
    inline FinWakeChange finVerticalWake(double vx,double vy,double vz,double wakeZ,
                                         double density,double area,double cd)
    {
        FinWakeChange out;out.relativeZ=vz-wakeZ;
        if(wakeZ==0)return out;
        const auto before=TailSurface::forces(TailSurface::Plane::Vertical,vx,vy,vz,density,area,0,cd);
        const auto after=TailSurface::forces(TailSurface::Plane::Vertical,vx,vy,out.relativeZ,density,area,0,cd);
        out.dragDelta={after.x-before.x,after.y-before.y,after.z-before.z};
        return out;
    }
    struct FinMomentChange {double pitch=0,roll=0,yaw=0;};
    inline FinMomentChange finWakeMoments(const TailSurface::Force& delta,double arm,double height)
    {
        return {delta.z*arm-delta.x*height,height*delta.y,arm*delta.y};
    }
    template<class Component>
    inline void applyFinWakeForce(Component& force,const TailSurface::Force& delta,double newtonsPerPound)
    {
        force.dir.x+=delta.x*newtonsPerPound;
        force.dir.y-=delta.z*newtonsPerPound;
        force.dir.z+=delta.y*newtonsPerPound;
    }
}
