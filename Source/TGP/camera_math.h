// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <cmath>
namespace ah6lcamera {
struct Vec {double x,y,z;};
inline Vec add(Vec a,Vec b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
inline Vec mul(Vec a,double s){return {a.x*s,a.y*s,a.z*s};}
struct Pose {Vec forward,up,right,point;};
inline Vec local(const Pose& b,Vec v){return add(add(mul(b.forward,v.x),mul(b.up,v.y)),mul(b.right,v.z));}
inline Pose aim(const Pose& b,Vec mount,double azimuth,double elevation){
    const double k=3.14159265358979323846/180;
    const double ca=std::cos(azimuth*k),sa=std::sin(azimuth*k);
    const double ce=std::cos(elevation*k),se=std::sin(elevation*k);
    return {local(b,{ce*ca,se,ce*sa}),local(b,{-se*ca,ce,-se*sa}),
            local(b,{-sa,0,ca}),add(b.point,local(b,mount))};
}
}
