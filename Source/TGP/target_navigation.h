// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "ground_lock.h"
namespace ah6lcamera {
enum class SlaveStatus {Idle=0,Accepted=1,Unavailable=2,Invalid=3,Unreachable=4,Stale=5};
struct NavSlaveRequest {double sequence=0,stamp=0;Vec point{};unsigned protocol=0;};
inline bool nav_point(Vec p){return finite(p)&&std::abs(p.x)<=1e8&&std::abs(p.z)<=1e8&&p.y>=-2000&&p.y<=30000;}
inline SlaveStatus check_request(const NavSlaveRequest& r,double now,bool enabled){
    if(r.protocol!=1||!std::isfinite(r.sequence)||r.sequence<=0||r.sequence>9007199254740991.||
       std::floor(r.sequence)!=r.sequence||!nav_point(r.point))return SlaveStatus::Invalid;
    if(!enabled)return SlaveStatus::Unavailable;
    if(!std::isfinite(now)||!std::isfinite(r.stamp)||now<r.stamp||now-r.stamp>.5)return SlaveStatus::Stale;
    return SlaveStatus::Accepted;
}
struct NavTarget {Vec point{};unsigned kind=0;bool valid=false;};
inline NavTarget navigation_target(const LockSolution& s,double terrain_range){
    NavTarget target;
    // A fresh intersection describes the current sampled LOS even while it is
    // moving. Never substitute an old lock anchor for masked/invalid terrain.
    if(!s.valid||!s.reachable||!std::isfinite(terrain_range)||terrain_range<1||terrain_range>20000)return target;
    if(s.selected){
        if(!std::isfinite(s.distance)||std::abs(terrain_range-s.distance)>std::fmax(1.,s.distance*.0001))return target;
        target.point=s.target;target.kind=1;
    }
    else {target.point=add(s.camera.point,mul(s.camera.forward,terrain_range));target.kind=2;}
    target.valid=nav_point(target.point);return target;
}
}
