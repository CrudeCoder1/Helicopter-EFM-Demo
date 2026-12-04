#pragma once
#include <algorithm>
#include <cmath>

// WIP cumulative abuse policy. RFM operating envelopes are referenced below;
// wear rates / damage life are explicit engineering estimates, NOT engine lives.
namespace EngineAbuse
{
    struct State
    {
        double runningHot_s=0.0, runningTransient_s=0.0, n1High_s=0.0;
        double startHot_s=0.0, startPeak_s=0.0;
        double thermalWear=0.0, speedWear=0.0;
        bool wasStarting=false;

        void reset() { *this=State{}; }
        static double beyond(double& exposure, double dt, double allowance)
        {
            const double before=exposure;
            exposure=std::min(1e9,exposure+dt);
            return std::max(0.0,exposure-allowance)-std::max(0.0,before-allowance);
        }
        static double sqLoad(double value) { value=std::max(0.0,std::min(10.0,value));return value*value; }
        double wear() const { return std::min(1.0,thermalWear+speedWear); }
        void update(double dt,double n1,double tot,bool starting,bool running,bool immortal)
        {
            if(immortal || !std::isfinite(dt) || dt<=0.0 || dt>3600.0
                || !std::isfinite(n1) || n1<0.0 || !std::isfinite(tot)) return;
            // A new ignition attempt has its own start transient allowance;
            // accumulated physical wear NEVER resets without repair/init.
            if(starting && !wasStarting) startHot_s=startPeak_s=0.0;
            wasStarting=starting;
            if(starting)
            {
                // CSP-FF-1 §2-7: start/shutdown 826..927 C <=10 s;
                // momentary 927 C <=1 s. Do not use the 768 C flight limit here.
                if(tot>826.0)
                    thermalWear+=beyond(startHot_s,dt,10.0)*sqLoad((tot-826.0)/101.0)/60.0;
                if(tot>=927.0)
                    thermalWear+=beyond(startPeak_s,dt,1.0)*sqLoad(1.0+(tot-927.0)/100.0)/15.0;
            }
            else if(running)
            {
                // 694 C continuous, 768 C /5 min, 768..905 C transient /12 s.
                if(tot>694.0)
                    thermalWear+=beyond(runningHot_s,dt,300.0)*sqLoad((tot-694.0)/74.0)/600.0;
                else runningHot_s=0.0;
                if(tot>768.0)
                    thermalWear+=beyond(runningTransient_s,dt,12.0)*sqLoad(1.0+(tot-768.0)/137.0)/60.0;
                else runningTransient_s=0.0;
                if(tot>905.0) thermalWear+=dt*sqLoad((tot-905.0)/100.0)/15.0;
                // Retain exposure tracking, but the model governor is allowed to
                // demand up to 106% N1. Do not invent permanent power loss merely
                // for using that normal modelled range. Operating-limit warnings
                // remain unchanged; only N1 beyond 106% retains extreme-speed wear.
                if(n1>105.0) n1High_s=std::min(1e9,n1High_s+dt);
                else n1High_s=0.0;
                if(n1>106.0) speedWear+=dt*sqLoad(n1-106.0)/30.0;
            }
            if(!running) runningHot_s=runningTransient_s=n1High_s=0.0;
            thermalWear=std::min(1.0,thermalWear);
            speedWear=std::min(1.0,speedWear);
        }
    };
}
