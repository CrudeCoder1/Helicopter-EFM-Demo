#pragma once
// Provisional flight-test mean-inflow replacement, NOT validated AH-6L VRS.
// Table and window are engineering adaptations, not a published-model port.
#include "LowSpeedInflow.h"
#include <algorithm>
#include <cmath>
namespace VrsFlightTrial {
inline double smooth(double x){x=std::max(0.0,std::min(1.0,x));return x*x*(3-2*x);}
inline LowSpeedInflow::Target evaluate(double ct,double mu,double axial){
    auto out=LowSpeedInflow::evaluate(ct,mu,axial);
    if(!(std::isfinite(ct)&&ct>1e-10&&std::isfinite(mu)&&std::isfinite(axial)))return out;
    const double vh=std::sqrt(ct/2),x=std::abs(mu)/vh,z=axial/vh;
    if(x>=.95||z>=-.2||z<=-2.7)return out;
    const double weight=(1-smooth((x-.85)/.10))*smooth((-z-.2)/.15)*smooth((z+2.7)/.5);
    static const double grid[41][121]={
#include "VrsTrialTable.inc"
    };
    const double xx=x/.025,zz=(z+3)/.025;
    const int i=std::min(39,int(xx)),j=std::min(119,int(zz));
    const double a=xx-i,b=zz-j;
    const double tab=(1-a)*((1-b)*grid[i][j]+b*grid[i][j+1])+a*((1-b)*grid[i+1][j]+b*grid[i+1][j+1]);
    out.induced+=(vh*tab-out.induced)*weight;
    return out;
}
}
