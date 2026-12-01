// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>
namespace ah6lcamera {
// Pure input/time policy, independent of DCS/render frequency. Inputs are
// velocities, never absolute gimbal positions. Positive X right, Y up.
class SlewControl {
    bool keys[4]{}; // left, right, up, down: independent releases/opposites
    double axes[2]{},last_time=0;
    bool clock_valid=false;
public:
    static constexpr double screens_per_second=0.30; // requested 2.5x r21 maximum
    void reset(double now){for(auto& k:keys)k=false;axes[0]=axes[1]=0;last_time=now;clock_valid=std::isfinite(now);}
    void key(unsigned direction,bool down){if(direction<4)keys[direction]=down;}
    void axis(unsigned axis,double value){if(axis<2)axes[axis]=std::isfinite(value)?std::clamp(value,-1.,1.):0;}
    double input(unsigned axis)const {
        const bool digital=axis==0?(keys[0]||keys[1]):(keys[2]||keys[3]);
        const double key=axis==0?double(keys[1])-double(keys[0]):double(keys[2])-double(keys[3]);
        return digital?key:axes[axis]; // digital overrides that axis, never adds speed
    }
    struct Step{double x=0,y=0;};
    Step advance(double now,double horizontal_fov,double aspect=4./3.) {
        if(!std::isfinite(now))return {};
        if(!clock_valid){last_time=now;clock_valid=true;return {};}
        const double dt=std::clamp(now-last_time,0.,0.1);last_time=now;
        if(!std::isfinite(horizontal_fov)||!std::isfinite(aspect)||aspect<.5||aspect>4)return {};
        constexpr double rad=3.14159265358979323846/180.;
        // Pinhole projection at image centre: approximately constant pixels/s,
        // not constant degrees/s. Y matches the active SENSOR, not MFD aspect.
        const double tangent=2*std::tan(std::clamp(horizontal_fov,.1,40.)*rad/2);
        // Integrate the centre-image angular derivative, not atan(per-frame
        // displacement): the latter makes total movement depend on frame rate.
        return {tangent*screens_per_second*input(0)*dt/rad,
                 tangent/aspect*screens_per_second*input(1)*dt/rad};
    }
};
}
