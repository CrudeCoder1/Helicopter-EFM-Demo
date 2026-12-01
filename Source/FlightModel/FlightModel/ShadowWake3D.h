#pragma once
#include <algorithm>
#include <array>
#include <cmath>

// Research-only prescribed wake. NEVER feed this field into active forces.
// Body axes X forward, Y right, Z down; distances ft, velocities ft/s, time s.
namespace ShadowModels
{
    struct Vector { double x=0,y=0,z=0; };
    inline Vector operator+(Vector a,Vector b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
    inline Vector operator-(Vector a,Vector b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
    inline Vector operator*(Vector a,double s){return {a.x*s,a.y*s,a.z*s};}
    inline double dot(Vector a,Vector b){return a.x*b.x+a.y*b.y+a.z*b.z;}
    inline Vector cross(Vector a,Vector b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
    inline double norm(Vector a){return std::hypot(std::hypot(a.x,a.y),a.z);}
    inline bool finite(Vector a){return std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.z);}

    class SignedWake
    {
        struct Record {double time=0,vi=0;};
        std::array<Record,512> history_{};
        int head_=0,count_=0;
        double time_=0,vi_=0,radius_=1;
        Vector normal_{0,0,1},convection_{};
        bool valid_=false;
    public:
        struct Sample {
            Vector air{};
            double delay=0,coverage=0;
            bool valid=false,historyReady=false;
        };
        void reset(){head_=count_=0;time_=vi_=0;valid_=false;}
        void update(double time,Vector aircraftRelativeVelocity,Vector diskDown,
                    double induced,double radius)
        {
            valid_=std::isfinite(time)&&finite(aircraftRelativeVelocity)&&finite(diskDown)
                &&std::isfinite(induced)&&induced>=0&&std::isfinite(radius)&&radius>0&&norm(diskDown)>1e-8;
            if(!valid_)return;
            if(count_&&time<time_)reset();
            normal_=diskDown*(1.0/norm(diskDown));radius_=radius;vi_=induced;time_=time;
            // Signed AIR convection relative to hub, distinct from induced AIR
            // velocity. No abs(axial flow), and lateral/rearward travel survives.
            convection_=normal_*induced-aircraftRelativeVelocity;
            // A source-plane extrusion is undefined for grazing convection.
            // Report that domain explicitly rather than invent a tube direction.
            valid_=norm(convection_)>1e-5&&std::abs(dot(convection_,normal_))>1e-4*std::max(1.0,norm(convection_));
            if(count_&&history_[(head_+511)%512].time==time){
                history_[(head_+511)%512].vi=induced;return;
            }
            history_[head_]={time,induced};head_=(head_+1)%512;count_=std::min(count_+1,512);
        }
        Vector convection()const{return convection_;}
        double sourceInduced()const{return vi_;}
        Sample sample(Vector positionFromHub)const
        {
            Sample out;
            if(!valid_||!finite(positionFromHub)||!count_)return out;
            const double speed=norm(convection_);
            // Backtrace to the ROTOR plane. A circular section perpendicular to
            // the skewed convection ray would incorrectly give the wake nearly
            // a full rotor-radius vertical thickness in fast forward flight.
            const double travel=dot(positionFromHub,normal_)/dot(convection_,normal_);
            const double along=travel*speed;
            Vector radial=positionFromHub-convection_*travel;
            radial=radial-normal_*dot(radial,normal_);
            const double s=along/radius_;
            // Actuator-disk-inspired axial development (1 at disk, 2 downstream)
            // and hover contraction endpoints. Gaussian footprint and this skewed
            // extension are explicit engineering choices, NOT an AH-6 wake fit.
            const double development=1.0+s/std::hypot(1.0,s);
            const double width2=radius_*radius_/(1.0+std::max(0.0,s)/std::hypot(1.0,s));
            out.coverage=std::exp(-2.0*dot(radial,radial)/width2);
            out.delay=std::max(0.0,travel);
            const double sourceTime=time_-out.delay;
            const int oldest=(head_+512-count_)%512;
            double delayedVi=history_[oldest].vi;
            out.historyReady=sourceTime>=history_[oldest].time;
            // Retarded loading only. Geometry is prescribed from CURRENT flow;
            // this is not historical curved-packet advection or a free wake.
            for(int k=1;k<count_;++k){
                const auto& a=history_[(oldest+k-1)%512];
                const auto& b=history_[(oldest+k)%512];
                if(sourceTime>=b.time){delayedVi=b.vi;continue;}
                if(sourceTime>=a.time){
                    const double f=(sourceTime-a.time)/(b.time-a.time);
                    delayedVi=a.vi+f*(b.vi-a.vi);
                }
                break;
            }
            out.air=normal_*(delayedVi*development*out.coverage);
            out.valid=finite(out.air)&&std::isfinite(out.delay);
            return out;
        }
    };
}
