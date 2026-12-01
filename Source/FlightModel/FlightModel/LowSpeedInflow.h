#pragma once
#include <algorithm>
#include <cmath>

// Mean-inflow adaptation using the axial landmarks and velocity scaling in
// Johnson, NASA/TP-2005-213477, pp. 2-3, 14, Tables 3-4.
// NOT a reproduction of Table 3's full nonaxial fitting procedure.
// The Hermite joins / off-axis blend below are explicit modelling choices.
namespace LowSpeedInflow
{
    struct Target
    {
        double induced = 0.0;       // positive-thrust mean downwash / reference tip speed
        double lowSpeedWeight = 0.0;
        double descentWeight = 0.0;
        double axialOverHover = 0.0;
    };

    inline double smooth(double x)
    {
        x = std::max(0.0, std::min(1.0, x));
        return x*x*(3.0-2.0*x);
    }

    inline double hermite(double x, double a, double b,
                          double ya, double yb, double da, double db)
    {
        const double h=b-a, t=(x-a)/h;
        return (2*t*t*t-3*t*t+1)*ya + (t*t*t-2*t*t+t)*h*da
             + (-2*t*t*t+3*t*t)*yb + (t*t*t-t*t)*h*db;
    }

    // vi/vh for axisymmetric positive thrust. z=Vz/vh is climb-positive.
    inline double axial(double z)
    {
        const double D=-0.2, N=-0.45, X=-1.5, B=-2.1;
        if(z>=D) return 2.0/(std::sqrt(z*z+4.0)+z);
        if(z<=B) return 2.0/(-z+std::sqrt(z*z-4.0));

        // Interpolate TOTAL inflow (z+vi), not thrust or RPM. Johnson's axial
        // extrema: total inflow 0.85 at -0.45 and 1.25 at -1.5, with zero slope.
        const double atD = D + 2.0/(std::sqrt(D*D+4.0)+D);
        const double slopeD=0.5+D/(2.0*std::sqrt(D*D+4.0));
        const double atB = B + 2.0/(-B+std::sqrt(B*B-4.0));
        const double slopeB=0.5-B/(2.0*std::sqrt(B*B-4.0));
        double total;
        if(z>=N) total=hermite(z,N,D,0.85,atD,0.0,slopeD);
        else if(z>=X) total=hermite(z,X,N,1.25,0.85,0.0,0.0);
        else total=hermite(z,B,X,atB,1.25,slopeB,0.0);
        return total-z;
    }

    // Solve vi*sqrt(x^2+(z+vi)^2)=1 in the single-root domains used here:
    // climb, shallow descent z>=-0.2, or sufficiently large in-plane velocity.
    inline double momentum(double x,double z)
    {
        double lo=0.0, hi;
        if(z>=0.0) {
            const double speed=std::hypot(x,z);
            hi=speed>1.0 ? 1.0/speed : 1.0;
        } else if(x>=0.75) hi=1.0/x;
        else hi=2.0; // used only for shallow descent; no VRS root selection
        for(int i=0;i<56;++i) {
            const double mid=0.5*(lo+hi);
            if(mid*std::hypot(x,z+mid)<1.0) lo=mid; else hi=mid;
        }
        return 0.5*(lo+hi);
    }

    inline Target evaluate(double ct,double mu,double axialFlow)
    {
        Target result{};
        if(ct<=0.0) return result; // zero target/decay outside positive-thrust scope
        const double vh=std::sqrt(ct/2.0);
        const double x=std::abs(mu)/vh, z=axialFlow/vh;
        result.axialOverHover=z;
        // Johnson Table 4 M: Vx/vh=0.95. This is not a fixed knot/advance-ratio cutoff.
        const double edge=0.95;
        if(z>=-0.2 || x>=edge) {
            result.induced=vh*momentum(x,z);
            return result;
        }
        const double forwardBlend=smooth(x/edge);
        result.lowSpeedWeight=1.0-forwardBlend;
        result.descentWeight=smooth((-z-0.2)/0.25);

        // Regularize ONLY the forward comparator inside the empirical zone.
        // effectiveX >= edge*sqrt(3)/2 > 1/sqrt(2), avoiding multiple momentum
        // roots. At the edge it matches x in both value and first derivative.
        const double regularizer=(edge*edge-x*x)/edge;
        const double effectiveX=std::hypot(x,regularizer);
        const double blendTarget=(1.0-forwardBlend)*axial(z)
                                +forwardBlend*momentum(effectiveX,z);
        double target=blendTarget;
        if(result.descentWeight<1.0) {
            // Smooth activation from the normal branch at z=-0.2 to the first
            // axial extremum at -0.45, preserving hover and shallow-climb behavior.
            const double normal=momentum(x,z);
            // Preserve the axial landmark curve exactly at x=0. Blend only
            // the off-axis baseline mismatch; blending the whole axial curve
            // here would introduce a spurious extra minimum near z=-0.45.
            const double axialCorrection=(1.0-forwardBlend)*(axial(z)-momentum(0.0,z));
            const double matchedNormal=normal+axialCorrection;
            target=matchedNormal+(blendTarget-matchedNormal)*result.descentWeight;
        }
        result.induced=vh*target;
        return result;
    }
}
