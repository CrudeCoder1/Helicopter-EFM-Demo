#pragma once
#include "ShadowWake3D.h"
#include <array>

// Stateless geometry shared by offline studies, the blade-loading observer and
// Experimental r4 fin direction. Classic never consumes this fitted plane.
namespace ShadowModels
{
    struct DiskPlane {
        Vector normal{0,0,1}; // shaft/body Z-down normal, not force-vector direction
        Vector origin{};    // intersection of fitted plane with shaft axis
        double residualRms=0,radiusRms=0;
        bool valid=false;
    };
    inline Vector shaftToBody(Vector v,double incidence){
        return {v.x*std::cos(incidence)+v.z*std::sin(incidence),v.y,
            -v.x*std::sin(incidence)+v.z*std::cos(incidence)};
    }
    inline Vector bladeTip(double radius,double hinge,double beta,double psi,double lag=0){
        // Source azimuth: hinge X=-e*cos(psi), Y=+e*sin(psi).
        // Positive flapping raises the blade (negative shaft Z).
        const double span=(radius-hinge)*std::cos(beta);
        return {-hinge*std::cos(psi)-span*std::cos(psi+lag),
            hinge*std::sin(psi)+span*std::sin(psi+lag),-(radius-hinge)*std::sin(beta)};
    }
    inline DiskPlane fitDisk(const Vector* points,int count){
        DiskPlane out;
        if(count<3||count>512)return out;
        Vector mean{};
        for(int i=0;i<count;++i){if(!finite(points[i]))return out;mean=mean+points[i];}
        mean=mean*(1.0/count);
        double xx=0,xy=0,yy=0,xz=0,yz=0;
        for(int i=0;i<count;++i){
            const auto p=points[i]-mean;
            xx+=p.x*p.x;xy+=p.x*p.y;yy+=p.y*p.y;xz+=p.x*p.z;yz+=p.y*p.z;
        }
        // Vertical least squares z=A*x+B*y+C. Appropriate to the bounded,
        // near-horizontal rotor slopes, not a general vertical-plane PCA fit.
        const double det=xx*yy-xy*xy;
        if(!(xx>1e-12&&yy>1e-12&&det>1e-10*xx*yy))return out;
        const double a=(xz*yy-yz*xy)/det,b=(yz*xx-xz*xy)/det;
        const double c=mean.z-a*mean.x-b*mean.y;
        out.normal=Vector{-a,-b,1}*(1.0/std::hypot(std::hypot(a,b),1.0));
        out.origin={0,0,c};
        double residual=0,radius=0;
        for(int i=0;i<count;++i){
            const auto d=points[i]-out.origin;const double height=dot(d,out.normal);
            residual+=height*height;radius+=std::max(0.0,dot(d,d)-height*height);
        }
        out.residualRms=std::sqrt(residual/count);out.radiusRms=std::sqrt(radius/count);
        out.valid=finite(out.normal)&&finite(out.origin)&&std::isfinite(out.residualRms);
        return out;
    }
    inline DiskPlane fromBladeSamples(const double* beta,const double* psi,const double* lag,
                                     int count,double radius,double hinge,double incidence){
        DiskPlane invalid;
        if(count<3||count>512||!(radius>hinge&&hinge>=0)||!std::isfinite(incidence))return invalid;
        std::array<Vector,512> points{};
        for(int i=0;i<count;++i)points[i]=bladeTip(radius,hinge,beta[i],psi[i],lag?lag[i]:0);
        auto out=fitDisk(points.data(),count);
        out.normal=shaftToBody(out.normal,incidence);out.origin=shaftToBody(out.origin,incidence);
        return out;
    }
    inline DiskPlane fromHarmonics(double coning,double a1,double b1,double radius,double hinge,double incidence,int samples=128){
        DiskPlane invalid;if(samples<8||samples>512)return invalid;
        std::array<double,512> beta{},psi{};
        const double pi=3.141592653589793;
        for(int i=0;i<samples;++i){
            psi[i]=2*pi*i/samples;
            // Matches a1=-2/N sum(beta*cos(psi)), b1=-2/N sum(beta*sin(psi)).
            beta[i]=coning-a1*std::cos(psi[i])-b1*std::sin(psi[i]);
        }
        return fromBladeSamples(beta.data(),psi.data(),nullptr,samples,radius,hinge,incidence);
    }
}
