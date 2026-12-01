#pragma once
// Provisional shared-rotor flight-test adapter, NOT validated AH-6L physics.
// Two paper-coordinate inflow models share inputs; their difference alone is
// applied. Axes and zero hub-moment forcing remain experimental assumptions.
#include "ShadowRotorDisk.h"
#include <algorithm>
#include <array>
#include <cmath>
namespace SharedWakeCurvature {
using ShadowModels::Vector;
struct Output {double mean=0,sine=0,cosine=0,gate=0,skew=0,diskQ=0,diskP=0;bool active=false,limited=false;};
inline double smooth(double t){t=std::max(0.0,std::min(1.0,t));return t*t*(3-2*t);}
inline bool solve(double a[3][3],double b[3],double out[3]){
    for(int i=0;i<3;++i){int pivot=i;for(int j=i+1;j<3;++j)if(std::abs(a[j][i])>std::abs(a[pivot][i]))pivot=j;
        if(!(std::isfinite(a[pivot][i])&&std::abs(a[pivot][i])>1e-10))return false;
        for(int k=0;k<3;++k)std::swap(a[i][k],a[pivot][k]);std::swap(b[i],b[pivot]);
        const double d=a[i][i];for(int k=i;k<3;++k)a[i][k]/=d;b[i]/=d;
        for(int j=0;j<3;++j)if(j!=i){const double m=a[j][i];for(int k=i;k<3;++k)a[j][k]-=m*a[i][k];b[j]-=m*b[i];}}
    for(int i=0;i<3;++i){out[i]=b[i];if(!std::isfinite(out[i]))return false;}return true;
}
inline void matrix(double x,double kc,double ks,double a[3][3]){
    const double c=15*3.141592653589793/64,k=3.8;
    a[0][0]=.5;a[0][1]=k*ks/2;a[0][2]=k*kc/2-c*x;
    a[1][0]=k*ks/2;a[1][1]=2*(1+x*x);a[1][2]=0;
    a[2][0]=k*kc/2+c*x;a[2][1]=0;a[2][2]=2*(1-x*x);
}
inline bool advance(std::array<double,3>& state,double ct,double vm,double v,double x,double kc,double ks,double omega,double dt){
    double L[3][3];matrix(x,kc,ks,L);double inv[3][3]{};
    for(int j=0;j<3;++j){double a[3][3],b[3]{},o[3]{};for(int i=0;i<3;++i)for(int k=0;k<3;++k)a[i][k]=L[i][k];b[j]=1;
        if(!solve(a,b,o))return false;for(int i=0;i<3;++i)inv[i][j]=o[i];}
    const double pi=3.141592653589793,m[]={128/(75*pi),16/(45*pi),16/(45*pi)},vel[]={vm,v,v},h=omega*dt;
    double A[3][3],b[3],o[3];for(int i=0;i<3;++i){for(int j=0;j<3;++j)A[i][j]=(i==j?m[i]:0)+h*vel[i]*inv[i][j];b[i]=m[i]*state[i]+h*(i==0?ct:0);}
    if(!solve(A,b,o))return false;for(int i=0;i<3;++i){if(std::abs(o[i])>.5)return false;state[i]=o[i];}return true;
}
class Model {
    std::array<double,3> base_{},curved_{};double kc_=0,ks_=0,filteredQ_=0,filteredP_=0;
    Vector previous_{};bool planeReady_=false,statesReady_=false;
    Output output_{};
public:
    void reset(){*this=Model{};}
    Output update(const double* beta,const double* psi,const double* lag,int blades,double radius,double hinge,double incidence,
        double p,double q,double r,double omega,double omegaRef,double ctHalf,double muX,double muY,double muZ,double induced,double dt){
        Output out;const auto plane=ShadowModels::fromBladeSamples(beta,psi,lag,blades,radius,hinge,incidence);
        if(!(plane.valid&&std::isfinite(dt)&&dt>0&&dt<.1&&std::isfinite(omega)&&omega>.7*omegaRef&&omegaRef>0
             &&std::isfinite(ctHalf)&&ctHalf>0&&std::isfinite(induced)&&induced>0)){
            reset();return output_;}
        const auto n=plane.normal;
        if(!planeReady_){previous_=n;planeReady_=true;return output_;}
        const auto relative=(n-previous_)*(1/dt);previous_=n;
        const auto rate=ShadowModels::cross(n,relative+ShadowModels::cross(Vector{p,q,r},n));
        if(!ShadowModels::finite(rate)){reset();return output_;}
        const double shaftP=rate.x*std::cos(incidence)-rate.z*std::sin(incidence),shaftQ=rate.y;
        const double filter=1-std::exp(-dt/.1);filteredP_+=(shaftP-filteredP_)*filter;filteredQ_+=(shaftQ-filteredQ_)*filter;
        const double scale=omegaRef/omega,mu=std::hypot(muX,muY)*scale,vi=induced*scale,vc=-muZ*scale,ct=2*ctHalf*scale*scale;
        const double vm=std::hypot(mu,vi+vc);if(!(vm>1e-5)){reset();return output_;}
        const double v=(mu*mu+(2*vi+vc)*(vi+vc))/vm,x=std::tan(.5*std::atan2(mu,vi+vc));
        out.skew=x;out.diskP=filteredP_;out.diskQ=filteredQ_;
        if(!(std::isfinite(v)&&v>1e-5&&std::isfinite(x)&&x>=0&&x<1.42&&std::abs(filteredQ_)<3&&std::abs(filteredP_)<3)){
            reset();return output_;}
        out.gate=1-smooth((x-1.25)/.17);
        if(!statesReady_){const double a=15*3.141592653589793/64;base_={{.5*ct/vm,0,a*x*ct/vm}};curved_=base_;kc_=ks_=0;statesReady_=true;}
        const double tau=32/(15*3.141592653589793*v*omega),gain=1-std::exp(-dt/tau);
        kc_+=(filteredQ_/omega/vm-kc_)*gain;ks_+=(filteredP_/omega/vm-ks_)*gain;
        auto b=base_,c=curved_;
        if(!advance(b,ct,vm,v,x,0,0,omega,dt)||!advance(c,ct,vm,v,x,kc_,ks_,omega,dt)){
            reset();return output_;}
        base_=b;curved_=c;
        // Convert actual tip-speed normalization to the rotor's reference basis.
        const double factor=(omega/omegaRef)*out.gate;
        out.mean=(c[0]-b[0])*factor;out.sine=(c[1]-b[1])*factor;out.cosine=(c[2]-b[2])*factor;
        const double magnitude=std::abs(out.mean)+std::hypot(out.sine,out.cosine);
        if(magnitude>.01){const double s=.01/magnitude;out.mean*=s;out.sine*=s;out.cosine*=s;out.limited=true;}
        out.active=out.gate>0;output_=out;return output_;
    }
};
}
