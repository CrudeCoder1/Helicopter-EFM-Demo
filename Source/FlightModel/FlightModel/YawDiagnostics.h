#pragma once
// Read-only observer: no state/control/force writes, file I/O or DCS integration.
#include <array>
#include <cmath>
#include <cstddef>
#include "Profiles/ExperimentalSubsteps.h"

namespace YawDiagnostics {
    enum Channel {Schema,Sequence,Time,FrameDt,Valid,GroupsValid,Mass,Cgx,Cgy,Cgz,Ixx,Iyy,Izz,
        Rho,AeroRho,Vx,Vy,Vz,P,Q,R,Pdot,Qdot,Rdot,Pitch,Roll,RawPedal,Pedal,PedalTrim,
        PedalTrimEnabled,Collective,Nr,TrPitch,TrThrust,TrDw,TrLambda,TrMuX,TrMuZ,TrLoadTorque,
        FinVx,FinVy,FinVz,FinBeta,FinAirY,FinAirZ,Fx,Fy,Fz,Mx,My,Mz,
        MrMy,FuseMy,HtMy,FinMy,TrMy,MrMx,FuseMx,HtMx,FinMx,TrMx,
        MrFz,FuseFz,HtFz,FinFz,TrFz,Substeps,SpeedGuard,TransportFallback,BudgetLimited,
        BladeScale,BladeInvalid,Count};
    inline const std::array<const char*,Count>& names(){
        static const std::array<const char*,Count> values{{
            "SCHEMA","SEQ","TIME","DT","VALID","GROUPS_VALID","MASS","CG_X","CG_Y","CG_Z",
            "I_XX","I_YY","I_ZZ","RHO","AERO_RHO","VX","VY","VZ","P","Q","R",
            "P_DOT","Q_DOT","R_DOT","PITCH","ROLL","RAW_PEDAL","PEDAL","PEDAL_TRIM",
            "PEDAL_TRIM_ENABLED","COLLECTIVE","NR","TR_PITCH","TR_THRUST","TR_DW","TR_LAMBDA",
            "TR_MUX","TR_MUZ","TR_LOAD_TORQUE","FIN_VX","FIN_VY","FIN_VZ","FIN_BETA","FIN_AIR_Y",
            "FIN_AIR_Z","FX","FY","FZ","MX","MY","MZ","MR_MY","FUSE_MY","HT_MY","FIN_MY",
            "TR_MY","MR_MX","FUSE_MX","HT_MX","FIN_MX","TR_MX","MR_FZ","FUSE_FZ","HT_FZ",
            "FIN_FZ","TR_FZ","SUBSTEPS","SPEED_GUARD","TRANSPORT_FALLBACK","BUDGET_LIMITED",
            "BLADE_SCALE","BLADE_INVALID"}};
        return values;
    }
    enum Group {MR,Fuselage,HT,Fin,TR,GroupCount};
    struct Frame {
        bool enabled=false,valid=true;
        unsigned samples=0;
        std::array<FlightModelProfiles::FrameWrench,GroupCount> groups{};
        explicit Frame(bool on):enabled(on){}
        template<class Force> static void addForce(FlightModelProfiles::FrameWrench& w,const Force& f){
            w.force.x+=f.dir.x;w.force.y+=f.dir.y;w.force.z+=f.dir.z;
            w.moment.x+=f.pos.y*f.dir.z-f.pos.z*f.dir.y;
            w.moment.y+=f.pos.z*f.dir.x-f.pos.x*f.dir.z;
            w.moment.z+=f.pos.x*f.dir.y-f.pos.y*f.dir.x;
        }
        template<class Forces,class Moments>
        void observe(const Forces& forces,const Moments& moments,std::size_t firstForce,std::size_t firstMoment){
            if(!enabled)return;
            ++samples;
            // Accepted update order: MR; two origin fuselage forces + one
            // fuselage moment; HT; fin; TR. Fail closed if the seam changes.
            if(forces.size()<firstForce+3+4*FULL_STRIPS||moments.size()<firstMoment+1){valid=false;return;}
            const auto tail=forces.size()-(3+4*FULL_STRIPS);
            for(std::size_t i=tail;i<tail+2;++i)
                if(forces[i].pos.x!=0||forces[i].pos.y!=0||forces[i].pos.z!=0){valid=false;return;}
            for(std::size_t i=firstForce;i<forces.size();++i){
                const auto group=i<tail?MR:i<tail+2?Fuselage:i<tail+2+FULL_STRIPS?HT:i<tail+2+4*FULL_STRIPS?Fin:TR;
                addForce(groups[group],forces[i]);
            }
            for(std::size_t i=firstMoment;i<moments.size();++i){
                auto& w=groups[i+1==moments.size()?Fuselage:MR];
                w.moment.x+=moments[i].x;w.moment.y+=moments[i].y;w.moment.z+=moments[i].z;
            }
        }
        double yaw(Group g) const {return samples?groups[g].moment.y/samples:0;}
        double roll(Group g) const {return samples?groups[g].moment.x/samples:0;}
        double lateral(Group g) const {return samples?groups[g].force.z/samples:0;}
    };
    struct Snapshot {
        std::array<double,Count> values{};
        bool finite=true;
        void set(Channel channel,double value){
            if(!std::isfinite(value)){finite=false;value=0;}
            values[channel]=value;
        }
    };
}
