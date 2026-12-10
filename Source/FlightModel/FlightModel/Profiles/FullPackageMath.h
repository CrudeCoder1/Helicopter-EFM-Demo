#define FULL_FINITE 1
#define FULL_ENDPLATES 1
#define FULL_MR 1
#define FULL_TR_FIN 1
#define FULL_STRIPS 6
#pragma once
// Finite-tail and rotor-interference mathematics for the current flight model.
// SI units; body X forward, Y right, Z down. No mutable state or simulator API.
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

namespace FullPackage {
constexpr double pi=3.14159265358979323846;
struct V {double x=0,y=0,z=0;};
inline V operator+(V a,V b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
inline V operator-(V a,V b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
inline V operator*(V a,double s){return {a.x*s,a.y*s,a.z*s};}
inline double dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
inline V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
inline double norm(V a){return std::sqrt(dot(a,a));}
inline bool finite(V a){return std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.z);}
inline V segment(V point,V a,V b,double core){
    const V edge=b-a;const double length=norm(edge);
    if(length<1e-12)return {};
    const V direction=edge*(1/length),r=point-a,radial=cross(direction,r);
    const double h=dot(r,direction),q=dot(radial,radial)+core*core;
    return radial*((h/std::sqrt(q+h*h)-(h-length)/std::sqrt(q+(h-length)*(h-length)))/(q*4*pi));
}
inline V horseshoe(V p,V a,V b,V wake,double core){
    return segment(p,a+wake,a,core)+segment(p,a,b,core)+segment(p,b,b+wake,core);
}
struct Surface {V center;double span=1,area=1,incidence=0;bool horizontal=true;};
struct Panel {V center,a,b;double area=0,chord=0,incidence=0;int surface=0;bool horizontal=true;};
inline V normal(bool horizontal){return horizontal?V{0,0,1}:V{0,1,0};}
inline V sectionForce(V v,double density,double area,double cl,double cd,bool horizontal){
    const double vn=horizontal?v.z:v.y;
    const double lift=.5*density*area*cl*std::hypot(v.x,vn),drag=.5*density*area*cd*norm(v);
    V f=v*(-drag);f.x+=lift*vn;
    if(horizontal)f.z-=lift*v.x;else f.y-=lift*v.x;
    return f;
}
struct Air {V velocity;double grazing=0;};
inline Air rotorAir(V point,V origin,V axis,double radius,double induced,V relative){
    // Signed prescribed actuator footprint. The signed inverse is regularized
    // at grazing convection, not switched/reoriented when induction reverses.
    // .05 is a declared numerical angular width, NOT a fitted airframe gain.
    Air out;const double n=norm(axis);
    if(n<1e-9||radius<=0||!finite(relative)||!std::isfinite(induced))return out;
    axis=axis*(1/n);const V convection=axis*induced-relative,offset=point-origin;
    const double speed2=dot(convection,convection),d=dot(convection,axis);
    const double denominator=d*d+.0025*speed2+1e-12;
    const double quality=d*d/denominator,travel=dot(offset,axis)*d/denominator;
    V radial=offset-convection*travel;radial=radial-axis*dot(radial,axis);
    const double s=travel*std::sqrt(speed2)/radius,development=1+s/std::hypot(1.0,s);
    const double width2=radius*radius/(1+std::max(0.0,s)/std::hypot(1.0,s));
    out.velocity=axis*(induced*quality*development*std::exp(-2*dot(radial,radial)/width2));
    out.grazing=1-quality;return out;
}
struct Polar {double cl=0,cd=0;};
struct Result {std::vector<V> forces;bool valid=true;double residual=0,inducedWork=0;};
class Tail {
    std::vector<std::vector<V>> influence_;
public:
    std::vector<Panel> panels;
    Tail(const std::array<Surface,4>& surfaces,int count=6,bool endplates=true,double core=.02){
        for(int s=0;s<4;++s){
            const auto& f=surfaces[s];const V span=f.horizontal?V{0,1,0}:V{0,0,-1};
            for(int i=0;i<count;++i){
                const double lo=f.span*(-.5+double(i)/count),hi=lo+f.span/count;
                panels.push_back({f.center+span*((lo+hi)/2),f.center+span*lo,f.center+span*hi,
                    f.area/count,f.area/f.span,f.incidence,s,f.horizontal});
            }
        }
        for(const auto& target:panels){
            std::vector<V> row;
            for(const auto& source:panels){
                V air=horseshoe(target.center,source.a,source.b,{-30*surfaces[source.surface].span,0,0},core*source.chord);
                if(!endplates&&target.surface!=source.surface)air={};
                row.push_back(air);
            }
            influence_.push_back(row);
        }
    }
    template<class Lookup> Result evaluate(const std::vector<V>& velocities,double rho,Lookup polar,bool finiteWing=true,
                                           const std::array<double,4>& health={{1,1,1,1}})const{
        Result out;const auto n=panels.size();out.forces.resize(n);
        if(velocities.size()!=n||!std::isfinite(rho)||rho<=0){out.valid=false;return out;}
        for(double h:health)if(!std::isfinite(h)||h<0||h>1){out.valid=false;return out;}
        std::vector<Polar> coefficients(n);std::vector<double> gate(n),rhs(n),gamma(n);
        std::vector<std::vector<double>> matrix(n,std::vector<double>(n+1));
        for(std::size_t i=0;i<n;++i){
            const auto& p=panels[i];const V v=velocities[i];
            // A missing surface has zero circulation, including its influence
            // on surviving panels. Keep zero force slots for recorder ordering.
            if(health[p.surface]==0){matrix[i][i]=1;continue;}
            if(!finite(v)){out.valid=false;return out;}
            const double vn=dot(v,normal(p.horizontal)),angle=std::remainder(std::atan2(vn,v.x)+p.incidence,2*pi);
            const double planar=std::hypot(v.x,vn),forward=std::max(0.0,v.x);
            coefficients[i]=polar(angle*180/pi,p.horizontal);const auto c=coefficients[i];
            if(!std::isfinite(c.cl)||!std::isfinite(c.cd)||c.cd<0){out.valid=false;return out;}
            // Positive secant closure, not an attached negative-slope iteration.
            // The ORIGINAL periodic section polar remains the nonlinear load.
            // Forward projected circulation fades C1 to the section-only model
            // in crossflow/reverse. No claim of resolved separated vortices.
            gate[i]=finiteWing?forward*forward/(dot(v,v)+1e-12):0;
            const double secant=std::abs(angle)<1e-7?polar(.001,p.horizontal).cl/(.001*pi/180):std::max(0.0,c.cl/angle);
            rhs[i]=.5*p.chord*planar*c.cl*health[p.surface];matrix[i][n]=rhs[i];
            for(std::size_t j=0;j<n;++j)
                matrix[i][j]=.5*p.chord*secant*gate[i]*dot(influence_[i][j],normal(p.horizontal))*health[p.surface]+(i==j?1:0);
        }
        const auto original=matrix;
        for(std::size_t i=0;i<n;++i){
            std::size_t pivot=i;
            for(std::size_t j=i+1;j<n;++j)if(std::abs(matrix[j][i])>std::abs(matrix[pivot][i]))pivot=j;
            if(!std::isfinite(matrix[pivot][i])||std::abs(matrix[pivot][i])<1e-10){out.valid=false;return out;}
            std::swap(matrix[i],matrix[pivot]);const double scale=matrix[i][i];
            for(std::size_t k=i;k<=n;++k)matrix[i][k]/=scale;
            for(std::size_t j=i+1;j<n;++j){const double v=matrix[j][i];
                for(std::size_t k=i;k<=n;++k)matrix[j][k]-=v*matrix[i][k];}
        }
        for(std::size_t ii=n;ii-->0;){gamma[ii]=matrix[ii][n];
            for(std::size_t j=ii+1;j<n;++j)gamma[ii]-=matrix[ii][j]*gamma[j];}
        for(std::size_t i=0;i<n;++i){
            const auto& p=panels[i];const V v=velocities[i];const auto c=coefficients[i];
            if(health[p.surface]==0)continue;
            double residual=-original[i][n];V air;
            for(std::size_t j=0;j<n;++j){residual+=original[i][j]*gamma[j];air=air+influence_[i][j]*gamma[j];}
            out.residual=std::max(out.residual,std::abs(residual));
            const V base=sectionForce(v,rho,p.area,c.cl,c.cd,p.horizontal)*health[p.surface];
            // Both lift reduction and induced drag use the same circulation.
            // Profile drag is not reused as an induced-drag term.
            const V force=cross((v-air*gate[i])*(-1),p.b-p.a)*(rho*gamma[i]);
            const V rawLift=cross(v*(-1),p.b-p.a)*(rho*rhs[i]);
            out.forces[i]=base+(force-rawLift)*gate[i];
            out.inducedWork+=dot((force-rawLift)*gate[i],v);
            if(!finite(out.forces[i]))out.valid=false;
        }
        if(out.residual>1e-8)out.valid=false;
        return out;
    }
};
}
