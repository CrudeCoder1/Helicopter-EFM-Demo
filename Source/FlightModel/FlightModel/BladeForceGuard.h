#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>

// Numerical protection, not an aircraft load limit. A common scale retains
// instantaneous cancellation and the force/moment relationship across blades.
namespace BladeForceGuard {
struct Vector {double x=0,y=0,z=0;};
struct Blade {Vector force,position;}; // force lb; position ft
struct Result {double scale=1;bool invalid=false;};
inline Result apply(Blade* blades,std::size_t count,double forceBound=100000.0,double positionBound=100.0){
    if(!blades||count==0||!std::isfinite(forceBound)||forceBound<=0||!std::isfinite(positionBound)||positionBound<=0)
        return {0,true};
    double peak=0;bool valid=true;
    for(std::size_t i=0;i<count;++i){
        const auto& f=blades[i].force;const auto& p=blades[i].position;
        valid=valid&&std::isfinite(f.x)&&std::isfinite(f.y)&&std::isfinite(f.z)
            &&std::isfinite(p.x)&&std::isfinite(p.y)&&std::isfinite(p.z)
            &&std::abs(p.x)<=positionBound&&std::abs(p.y)<=positionBound&&std::abs(p.z)<=positionBound;
        if(valid)peak=std::max(peak,std::max(std::abs(f.x),std::max(std::abs(f.y),std::abs(f.z))));
    }
    if(!valid){for(std::size_t i=0;i<count;++i)blades[i]={};return {0,true};}
    const double scale=peak>forceBound?forceBound/peak:1.0;
    if(scale<1)for(std::size_t i=0;i<count;++i){blades[i].force.x*=scale;blades[i].force.y*=scale;blades[i].force.z*=scale;}
    return {scale,false};
}
}
