// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>
namespace ah6lcamera {
// Mechanical presentation only. Never changes power, page, NAV or sensor state.
struct MfdFold {
    static constexpr double duration=1.2; // model seconds per 90-degree swing
    double position[2]{0,0};
    bool stowed[2]{false,false};
    unsigned held[2]{0,0}; // separate keyboard/HOTAS and physical-nut owners
    double last=-1;
    void advance(double now){
        if(!std::isfinite(now))return;
        if(last<0 || now<last){last=now;return;}
        const double step=(now-last)/duration;last=now;
        for(unsigned side=0;side<2;++side)
            position[side]=stowed[side]?(std::min)(1.,position[side]+step):(std::max)(0.,position[side]-step);
    }
    bool command(unsigned side,float value,double now,unsigned owner=0){
        if(side>=2 || owner>=2 || !std::isfinite(value))return false;
        advance(now);
        const unsigned bit=1u<<owner;
        if(value<=0){held[side]&=~bit;return false;}
        if(held[side]&bit)return false;
        held[side]|=bit;stowed[side]=!stowed[side];return true;
    }
    bool ready(unsigned side,double drawn)const{
        // Re-enable only after the child actually applied the unfolded endpoint.
        return side<2 && !stowed[side] && position[side]==0 && std::isfinite(drawn) && drawn==0;
    }
};
}
