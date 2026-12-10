// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <array>
#include <cmath>

// Ground-arrest inference, not a replacement collision solver. World-axis
// velocity avoids mistaking wind or body rotation for a vertical impact.
namespace GroundImpact {
using V = std::array<double,3>;
inline double dot(const V& a,const V& b) { return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]; }
inline double length(const V& a) { return std::hypot(a[0],std::hypot(a[1],a[2])); }
inline bool finite(const V& a) { return std::isfinite(a[0])&&std::isfinite(a[1])&&std::isfinite(a[2]); }
struct Motion {
    bool valid=false;
    int reason=1; // 1 missing, 2 invalid, 3 unsupported surface
    V position{},normal{{0,1,0}};
    double height=0,normalSpeed=0,speed=0,mass=0,surfaceHeight=0;
};
struct Input {
    V position{},velocity{},normal{};
    double terrain=0,surface=0;
    bool worldPending=false,surfacePending=false;
    void reset() { *this=Input{}; }
    void world(double px,double py,double pz,double vx,double vy,double vz) {
        position={{px,py,pz}};velocity={{vx,vy,vz}};worldPending=true;
    }
    void ground(double h,double hObj,double nx,double ny,double nz) {
        terrain=h;surface=hObj;normal={{nx,ny,nz}};surfacePending=true;
    }
    Motion consume(double mass) {
        Motion m;
        const bool fresh=worldPending&&surfacePending;
        worldPending=surfacePending=false;
        if(!fresh)return m;
        m.reason=2;
        if(!finite(position)||!finite(velocity)||!finite(normal)||!std::isfinite(terrain)
            ||!std::isfinite(surface)||!std::isfinite(mass)||mass<=0||mass>10000)return m;
        const double n=length(normal);
        if(!std::isfinite(n)||n<1e-6)return m;
        for(int i=0;i<3;++i)m.normal[i]=normal[i]/n;
        // A local terrain plane is not a moving deck/building/wall sensor.
        m.reason=3;
        if(m.normal[1]<.7||std::abs(surface-terrain)>.05)return m;
        m.position=position;m.surfaceHeight=surface;m.mass=mass;m.speed=length(velocity);
        m.height=(position[1]-surface)*m.normal[1];m.normalSpeed=dot(velocity,m.normal);
        if(!std::isfinite(m.height)||!std::isfinite(m.normalSpeed)||!std::isfinite(m.speed)||m.speed>10000) {m.reason=2;return m;}
        m.valid=true;m.reason=0;return m;
    }
};

// Conservative WIP gates: near-ground AND an abrupt loss of downward velocity.
// These are not certified landing limits. A sink rate alone never causes damage.
constexpr double SafeSinkMps=2.0;
constexpr double MinimumArrestAcceleration=3*9.80665;
constexpr double MaximumHeightM=2.0;
struct Detector {
    Motion previous{};
    bool previousValid=false,previousProtected=false,active=false,valid=false;
    double quiet=0,totalEnergyJ=0,lastEventEnergyJ=0,lastDeltaV=0;
    unsigned events=0;
    int reason=1;
    void reset() { *this=Detector{}; }
    double update(double dt,const Motion& m,bool protectedDamage) {
        valid=false;reason=m.reason;
        if(!m.valid||!std::isfinite(dt)||dt<=0||dt>.1||!finite(m.position)||!finite(m.normal)
            ||!std::isfinite(m.mass)||m.mass<=0||m.mass>10000||!std::isfinite(m.height)
            ||!std::isfinite(m.normalSpeed)||!std::isfinite(m.speed)||m.speed<0||m.speed>10000
            ||std::abs(m.normalSpeed)>m.speed+1e-6||std::abs(length(m.normal)-1)>.01||!std::isfinite(m.surfaceHeight)) {
            previousValid=active=false;
            if(m.valid)reason=2;
            return 0;
        }
        valid=true;reason=0;
        quiet+=dt;if(quiet>.2)active=false;
        const Motion old=previous;const bool hadPrevious=previousValid;
        previous=m;previousValid=true;
        const bool protectionChanged=hadPrevious&&previousProtected!=protectedDamage;
        previousProtected=protectedDamage;
        if(!hadPrevious)return 0;
        V move{{m.position[0]-old.position[0],m.position[1]-old.position[1],m.position[2]-old.position[2]}};
        if(protectionChanged||dot(m.normal,old.normal)<.98||std::abs(m.surfaceHeight-old.surfaceHeight)>.25
            ||length(move)>std::max(.5,2*std::max(m.speed,old.speed)*dt+.1)
            ||std::abs(m.mass-old.mass)>std::max(1.0,.01*old.mass)) {
            active=false;valid=false;reason=4;return 0; // discontinuity, never bridge it into impact
        }
        if(m.height<-.5||m.height>MaximumHeightM||old.height<-.5||old.height>MaximumHeightM+.5)return 0;
        const double before=std::max(0.0,-old.normalSpeed),after=std::max(0.0,-m.normalSpeed);
        const double loss=before-after;
        if(before<=SafeSinkMps||loss<=0||loss/dt<MinimumArrestAcceleration)return 0;
        // Count dissipated closing energy above the gentle-landing allowance.
        // Upward rebound is NOT charged again, nor are repeated held samples.
        const auto excess=[](double v){return std::max(0.0,v*v-SafeSinkMps*SafeSinkMps);};
        const double energy=.5*std::min(m.mass,old.mass)*(excess(before)-excess(after));
        if(!std::isfinite(energy)||energy<=0)return 0;
        if(!active) {++events;lastEventEnergyJ=0;}
        active=true;quiet=0;lastDeltaV=loss;lastEventEnergyJ+=energy;totalEnergyJ+=energy;
        return energy;
    }
};
}
