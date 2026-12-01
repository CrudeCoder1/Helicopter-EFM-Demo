#pragma once
#include <algorithm>
#include <cmath>
#include <limits>

// Offline-only mathematics. No manufacturer coefficients are introduced here.
namespace PostR14 {
    struct Inverse {double x=0;bool valid=false,extrapolated=false,plateau=false;};
    inline Inverse inverseDescending(const double* values,int count,double x0,double step,double value) {
        Inverse out;
        if(count<2 || !(step>0) || !std::isfinite(value))return out;
        for(int i=0;i<count;++i)
            if(!std::isfinite(values[i]) || (i && values[i]>values[i-1]))return out;
        int index=0;
        if(value>values[0])out.extrapolated=true;
        else if(value<values[count-1]){index=count-2;out.extrapolated=true;}
        else {
            while(index<count-2 && value<values[index+1])++index;
        }
        const double difference=values[index+1]-values[index];
        if(difference==0){out.plateau=true;out.x=x0+index*step;return out;}
        out.x=x0+(index+(value-values[index])/difference)*step;
        out.valid=std::isfinite(out.x);return out;
    }

    struct CoupledDisk {double induced=0,residual=0;bool valid=true,unique=true;};
    // Solve 2 vi sqrt(mu^2+(axial-vi)^2) + b vi = a.
    // This is signed blade-element CT = a-b*vi AND disk momentum simultaneously.
    // b>=0 is the existing inflow sensitivity including coning feedback.
    inline CoupledDisk coupledDisk(double a,double b,double mu,double axial) {
        CoupledDisk out;
        if(!std::isfinite(a)||!std::isfinite(b)||!std::isfinite(mu)||!std::isfinite(axial)||b<0){out.valid=false;return out;}
        if(a==0)return out;
        const double sign=a>0?1:-1,target=std::abs(a),z=sign*axial,h=std::abs(mu);
        auto load=[&](double v){return 2*v*std::hypot(h,z-v)+b*v;};
        auto derivative=[&](double v){const double r=std::hypot(h,z-v);return 2*r+2*v*(v-z)/r+b;};
        double lo=0,hi=std::abs(z)+h+std::sqrt(target/2)+1;
        double atMax=0,atMin=0;bool folded=false;
        if(z>0 && h==0 && b<2*z){atMax=(2*z+b)/4;atMin=z;folded=true;}
        else if(z>0 && h>0) {
            // H'' changes sign exactly once: its numerator is
            // 2(v-z)^3+(3v-2z)h^2, whose derivative is strictly positive.
            double left=0,right=z;
            for(int i=0;i<70;++i){const double v=(left+right)/2;
                const double numerator=2*std::pow(v-z,3)+(3*v-2*z)*h*h;
                if(numerator<0)left=v;else right=v;}
            const double minimumDerivativeAt=(left+right)/2;
            if(derivative(minimumDerivativeAt)<0) {
                folded=true;left=0;right=minimumDerivativeAt;
                for(int i=0;i<70;++i){const double v=(left+right)/2;if(derivative(v)>0)left=v;else right=v;}
                atMax=(left+right)/2;left=minimumDerivativeAt;right=hi;
                for(int i=0;i<70;++i){const double v=(left+right)/2;if(derivative(v)<0)left=v;else right=v;}
                atMin=(left+right)/2;
            }
        }
        if(folded) {
            const double maximum=load(atMax),minimum=load(atMin);
            if(target>=minimum && target<=maximum){out.unique=false;return out;}
            if(target>maximum)lo=atMin;else hi=atMax;
        }
        for(int i=0;i<80;++i){const double v=(lo+hi)/2;if(load(v)<target)lo=v;else hi=v;}
        const double v=(lo+hi)/2;out.induced=sign*v;out.residual=sign*load(v)-a;
        out.valid=std::isfinite(out.induced)&&std::isfinite(out.residual);return out;
    }
}
