// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "camera_math.h"
#include <algorithm>
#include <cstdint>
namespace ah6lcamera {
inline double dot_product(Vec a,Vec b){return a.x*b.x+a.y*b.y+a.z*b.z;}
inline Vec subtract(Vec a,Vec b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
inline bool finite(Vec a){return std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.z);}
// Continuous 360-degree bearing, represented canonically as [-180,180).
// Wrap the increment before addition to keep even large finite commands safe.
inline double wrap_azimuth(double degrees){
    const double a=std::fmod(degrees,360.0);
    return a>=180?a-360:a< -180?a+360:a;
}
struct LockSolution {
    Pose camera{};
    Vec target{};
    double azimuth=0,elevation=0,distance=-1;
    bool selected=false,reachable=false,valid=false;
};
struct GroundSlewProposal {
    Pose camera{};
    std::uint64_t revision=0;
    bool valid=false;
};
// Pure geometry/state only. Caller synchronizes it across simulation/render.
// No native imports, terrain access, laser calls or changes to aircraft physics.
class GroundLock {
    bool selected_=false,rejected_=false;
    Vec target_{};
    double azimuth_=0,elevation_=0;
    std::uint64_t revision_=0;
public:
    bool selected()const{return selected_;}
    bool rejected()const{return rejected_;}
    std::uint64_t revision()const{return revision_;}
    LockSolution solve(const Pose& body,Vec mount)const {
        LockSolution s;s.selected=selected_;s.target=target_;
        s.azimuth=azimuth_;s.elevation=elevation_;
        s.camera=aim(body,mount,s.azimuth,s.elevation);
        if(!finite(body.point)||!finite(body.forward)||!finite(body.up)||!finite(body.right)||!finite(mount))return s;
        if(!selected_){s.valid=true;s.reachable=true;return s;}
        const Vec delta=subtract(target_,s.camera.point);
        s.distance=std::sqrt(dot_product(delta,delta));
        if(!finite(target_)||!std::isfinite(s.distance)||s.distance<1)return s;
        const Vec direction=mul(delta,1/s.distance);
        const double x=dot_product(direction,body.forward),y=dot_product(direction,body.up),z=dot_product(direction,body.right);
        constexpr double degrees=180/3.14159265358979323846;
        const double az=std::atan2(z,x)*degrees,el=std::atan2(y,std::hypot(x,z))*degrees;
        s.azimuth=wrap_azimuth(az);s.elevation=std::clamp(el,-85.0,30.0);
        s.valid=true;s.reachable=el>=-85 && el<=30 && s.distance<=20000;
        s.camera=aim(body,mount,s.azimuth,s.elevation);return s;
    }
    bool acquire(const Pose& body,Vec mount,double terrain_distance) {
        const auto s=solve(body,mount);
        if(!s.valid||!std::isfinite(terrain_distance)||terrain_distance<1||terrain_distance>20000){rejected_=true;return false;}
        target_=add(s.camera.point,mul(s.camera.forward,terrain_distance));
        selected_=true;rejected_=false;++revision_;return true;
    }
    bool acquire_world(const Pose& body,Vec mount,Vec target) {
        // Explicit pre-point only: no terrain, laser, weapon or aircraft action.
        // Validate a copy so an unreachable request cannot destroy the old anchor.
        auto trial=*this;trial.target_=target;trial.selected_=true;
        const auto s=trial.solve(body,mount);
        if(!s.valid||!s.reachable)return false;
        target_=target;selected_=true;rejected_=false;++revision_;return true;
    }
    void release(const Pose& body,Vec mount) {
        // Preserve CURRENT compensated angles, not the original pre-lock angles.
        const auto s=solve(body,mount);
        azimuth_=s.azimuth;elevation_=s.elevation;selected_=false;rejected_=false;++revision_;
    }
    void slew(const Pose& body,Vec mount,double azimuth,double elevation) {
        // Body-relative motion is ONLY for the unlocked camera. Never detach
        // a world anchor implicitly; locked motion needs a terrain transaction.
        if(selected_ || !std::isfinite(azimuth) || !std::isfinite(elevation))return;
        azimuth_=wrap_azimuth(azimuth_+wrap_azimuth(azimuth));
        elevation_=std::clamp(elevation_+elevation,-85.0,30.0);
        rejected_=false;++revision_;
    }
    GroundSlewProposal propose_slew(const Pose& body,Vec mount,double horizontal,double vertical)const {
        GroundSlewProposal p;p.revision=revision_;
        const auto s=solve(body,mount);
        if(!selected_ || !s.valid || !s.reachable || !std::isfinite(horizontal) || !std::isfinite(vertical))return p;
        // Deflect around the CURRENT compensated LOS in its screen-right/up
        // basis, not around aircraft boresight or the original acquisition pose.
        p.camera=aim(s.camera,{0,0,0},horizontal,vertical);
        const double length=std::sqrt(dot_product(p.camera.forward,p.camera.forward));
        if(!std::isfinite(length)||length<.5)return p;
        p.camera.forward=mul(p.camera.forward,1/length);
        auto trial=*this;trial.target_=add(p.camera.point,mul(p.camera.forward,s.distance));
        const auto check=trial.solve(body,mount);
        p.valid=check.valid&&check.reachable;return p;
    }
    bool commit_slew(const Pose& body,Vec mount,const GroundSlewProposal& p,double terrain_distance) {
        // A failed/sky/out-of-limits ray retains the LAST valid world point.
        // Revision checks also prevent an old terrain result restoring a lock
        // after explicit untarget/cage/power-off or a newer anchor selection.
        if(!selected_ || !p.valid || p.revision!=revision_ || !finite(p.camera.point) || !finite(p.camera.forward) ||
           !std::isfinite(terrain_distance) || terrain_distance<1 || terrain_distance>20000)return false;
        auto trial=*this;trial.target_=add(p.camera.point,mul(p.camera.forward,terrain_distance));
        const auto check=trial.solve(body,mount);
        if(!check.valid||!check.reachable)return false;
        target_=trial.target_;rejected_=false;++revision_;return true;
    }
    void cage(){selected_=false;rejected_=false;azimuth_=0;elevation_=0;++revision_;}
};
}
