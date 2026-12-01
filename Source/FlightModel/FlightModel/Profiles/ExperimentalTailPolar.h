#pragma once
#include <algorithm>
#include <cmath>

namespace FlightModelProfiles {
    inline double periodicTailAngle(double angle){
        // Keep all in-domain inputs bit-identical. Only incidence-added angles
        // outside the full-circle table are mapped to their equivalent angle.
        return angle>=-180&&angle<=180?angle:std::remainder(angle,360.0);
    }
    struct TailPolar {double cl=0,cd=0,postStall=0;};
    template<class LiftLookup,class DragLookup>
    inline TailPolar experimentalTailPolar(double rawAngle,bool horizontal,double stall,double blendEnd,
        LiftLookup lift,DragLookup drag){
        const double angle=periodicTailAngle(rawAngle),absolute=std::abs(angle);
        TailPolar out;out.cl=lift(absolute);out.cd=drag(absolute);
        if(horizontal){
            out.postStall=std::max(0.0,std::min(1.0,(absolute-stall)/(blendEnd-stall)));
            out.cl=(1-out.postStall)*out.cl+out.postStall*std::abs(std::sin(2*angle*3.141592653589793/180));
        }
        if(angle<0)out.cl=-out.cl;
        return out;
    }
}
