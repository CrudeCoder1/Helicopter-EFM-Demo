// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>
namespace ah6lcamera {
// WESCAM MX-15D March 2018 published configuration: 1080p daylight zoom and
// 1280x1024 cooled MWIR option. These model field geometry, NOT real thermal
// radiometry, resolution or undocumented lens/motor performance.
struct SensorSpec {double wide,narrow,aspect;};
inline constexpr SensorSpec eo_spec{31.2,1.8,16./9.};
inline constexpr SensorSpec ir_spec{35.5,1.2,5./4.};
class SensorOptics {
    double fields_[2]{eo_spec.wide,ir_spec.wide},last_time_=0;
    bool keys_[2]{},clock_valid_=false;
    unsigned channel_=0;
public:
    // Chosen operator response, not a claim about manufacturer motor speed.
    static constexpr double zoom_octaves_per_second=.75;
    unsigned channel()const{return channel_;}
    const SensorSpec& spec()const{return channel_==0?eo_spec:ir_spec;}
    double fov()const{return fields_[channel_];}
    double aspect()const{return spec().aspect;}
    bool moving()const{return keys_[0]!=keys_[1];}
    bool advance(double now){
        if(!std::isfinite(now))return false;
        if(!clock_valid_){last_time_=now;clock_valid_=true;return false;}
        const double dt=std::clamp(now-last_time_,0.,.1);last_time_=now;
        const int direction=int(keys_[1])-int(keys_[0]); // in negative, out positive
        if(dt==0 || direction==0)return false;
        constexpr double rad=3.14159265358979323846/180.;
        const double tangent=std::tan(fov()*rad/2)*std::exp2(direction*zoom_octaves_per_second*dt);
        const double next=std::clamp(2*std::atan(tangent)/rad,spec().narrow,spec().wide);
        const bool changed=std::abs(next-fov())>1e-12;fields_[channel_]=next;return changed;
    }
    void key(unsigned key,bool down,double now){advance(now);if(key<2)keys_[key]=down;}
    void stop(double now){advance(now);keys_[0]=keys_[1]=false;}
    void reset_active(double now){stop(now);fields_[channel_]=spec().wide;}
    void select(unsigned channel,double now){
        advance(now);
        if(channel>1 || channel==channel_)return;
        channel_=channel;keys_[0]=keys_[1]=false; // never carry held zoom into another camera
    }
};
}
