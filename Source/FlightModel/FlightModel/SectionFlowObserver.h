#pragma once
// Read-only blade-section flow observer. No output feeds the flight model.
#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
namespace SectionFlowObserver {
constexpr int Blades=5,Stations=8,Metrics=7,Count=3+Stations*Metrics;
constexpr double MinSpeedFps=30.0,WindowSeconds=0.1;
struct Observer {
    struct Sample {double alpha=0;bool valid=false;};
    struct Window {double min=180,max=-180,speed=0,total=0,valid=0,reverse=0,rateMax=0,rateValid=0;};
    std::array<std::array<Sample,Stations>,Blades> previous{};
    std::array<Window,Stations> window{};
    std::array<double,Count> output{};
    double elapsed=0,lastTime=-1;unsigned sequence=0;bool dirty=false;
    void reset(){*this=Observer{};}
    void update(double time,double dt,const double (&alpha)[Blades][Stations],const double (&ut)[Blades][Stations],const double (&up)[Blades][Stations],const double (&ur)[Blades][Stations],double tip){
        if(!std::isfinite(time)||!std::isfinite(dt)||dt<=0||!std::isfinite(tip)||tip<=0)return;
        if(lastTime>=0 && time<=lastTime)reset();lastTime=time;
        for(int b=0;b<Blades;++b)for(int s=0;s<Stations;++s){
            const double speed=std::sqrt(ut[b][s]*ut[b][s]+up[b][s]*up[b][s]+ur[b][s]*ur[b][s])*tip;
            const bool finite=std::isfinite(speed)&&std::isfinite(alpha[b][s]);
            const bool valid=finite&&speed>=MinSpeedFps;
            auto& w=window[s];auto& old=previous[b][s];w.total+=dt;
            if(finite)w.speed+=speed*dt;
            if(valid){
                const double angle=alpha[b][s];w.valid+=dt;w.reverse+=(ut[b][s]<0?dt:0);
                w.min=std::min(w.min,angle);w.max=std::max(w.max,angle);
                if(old.valid){double delta=angle-old.alpha;while(delta>180)delta-=360;while(delta< -180)delta+=360;w.rateMax=std::max(w.rateMax,std::abs(delta/dt));w.rateValid+=dt;}
                old.alpha=angle;
            }
            old.valid=valid;
        }
        elapsed+=dt;if(elapsed+1e-12<WindowSeconds)return;
        output[0]=time;output[1]=double(++sequence);output[2]=1;
        for(int s=0;s<Stations;++s){const auto& w=window[s];const int n=3+s*Metrics;
            output[n]=w.valid>0?w.min:0;output[n+1]=w.valid>0?w.max:0;
            output[n+2]=w.total>0?w.speed/w.total:0;output[n+3]=w.rateMax;
            output[n+4]=w.total>0?w.valid/w.total:0;output[n+5]=w.valid>0?w.reverse/w.valid:0;
            output[n+6]=w.total>0?w.rateValid/w.total:0;
        }
        window={};elapsed=0;dirty=true;
    }
};
}
