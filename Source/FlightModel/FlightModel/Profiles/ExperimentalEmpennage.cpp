#include "../Aero.h"
#include "ExperimentalTailPolar.h"

// Separate Experimental backend: same local-flow/force/ledger equations as the
// frozen EmpennageModule, with periodic full-circle polar inputs. Classic keeps
// its original module and interpolation semantics.
void AH6LAero::ExperimentalEmpennageModule()
{
    fullPackageEmpennage();return;
    const double lHT=(FSHT-FSCG)/12.0,hHT=(WLHT-WLCG)/12.0;
    const double KQHT=1.0; // OFFLINE shielding ablation, not calibrated
    const double scale=OmegaT*RMR;
    const double xb=VXB*KQHT-q*hHT,y=VYB-r*lHT+p*hHT,zb=VZB+q*lHT;
    const double x=wakeAtHT.relativeAxial(xb,scale),z=wakeAtHT.relativeDownward(zb,scale);
    const double flow=std::atan2(VZB,VXB*KQHT)*Convert::radToDeg;
    const double rate=std::atan2(zb,xb)*Convert::radToDeg-flow;
    const double baseAngle=std::atan2(zb,xb)*Convert::radToDeg+iHT;
    const double angle=TailSurface::sectionAngle(TailSurface::Plane::Horizontal,x,y,z)*Convert::radToDeg+iHT;
    auto lift=[&](double a){return fn_CL_NACA0015.interpnf1(a);};
    auto drag=[&](double a){return fn_CD_NACA0015.interpnf1(a);};
    const auto hp=FlightModelProfiles::experimentalTailPolar(angle,true,HTStallAoA,HTPostStallBlendAoA,lift,drag);
    const auto hf=TailSurface::forces(TailSurface::Plane::Horizontal,x,y,z,p_EFMdata->rho_SlgFt3,SAHT,hp.cl,hp.cd);
    ForceComponent ht;
    ht.dir.x=hf.x*Convert::lbf_to_N;ht.dir.y=-hf.z*Convert::lbf_to_N;ht.dir.z=hf.y*Convert::lbf_to_N;
    ht.pos.x=-lHT*Convert::feetToMeter;ht.pos.y=hHT*Convert::feetToMeter;ht.pos.z=0;
    aeroForces.push_back(ht);
    horizontalTailXForce=hf.x;horizontalTailPitchMoment=hf.z*lHT-hf.x*hHT;
    horizontalTailRollMoment=hHT*hf.y;horizontalTailYawMoment=lHT*hf.y;
    cockpitAPI.setParamNumber(DBG_HT_X_FORCE,horizontalTailXForce);
    cockpitAPI.setParamNumber(DBG_HT_ROLL_MOMENT,horizontalTailRollMoment);
    cockpitAPI.setParamNumber(DBG_HT_YAW_MOMENT,horizontalTailYawMoment);
    static void* htMoment=cockpitAPI.getParamHandle("DBG_M_HT");
    static void* htAngle=cockpitAPI.getParamHandle("DBG_A_HT");
    static void* fuseAngle=cockpitAPI.getParamHandle("DBG_A_F");
    cockpitAPI.setParamNumber(htMoment,horizontalTailPitchMoment);
    cockpitAPI.setParamNumber(htAngle,angle);cockpitAPI.setParamNumber(fuseAngle,alphaF_deg);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_AOA_BASE,baseAngle);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_AOA,angle);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_AOA_DELTA,angle-baseAngle);
    cockpitAPI.setParamNumber(DBG_HT_FLOW_AOA,flow);cockpitAPI.setParamNumber(DBG_HT_RATE_AOA,rate);
    cockpitAPI.setParamNumber(DBG_HT_INCIDENCE,iHT);cockpitAPI.setParamNumber(DBG_HT_POSTSTALL_BLEND,hp.postStall);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_VX_BASE,xb);cockpitAPI.setParamNumber(DBG_HT_WAKE_VZ_BASE,zb);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_VX,x);cockpitAPI.setParamNumber(DBG_HT_WAKE_VY,y);cockpitAPI.setParamNumber(DBG_HT_WAKE_VZ,z);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_MOMENT,horizontalTailPitchMoment);
    cockpitAPI.setParamNumber(DBG_AERO_DENSITY,p_EFMdata->rho_SlgFt3);cockpitAPI.setParamNumber(DBG_HT_SHIELD_FACTOR,KQHT);

    const double lVT=(FSVT-FSCG)/12.0,hVT=(WLVT-WLCG)/12.0;
    KQVT=1.0;
    const double vxb=VXB*KQVT-q*hVT,vy=VYB-r*lVT+p*hVT,vz=VZB+q*lVT;
    const double vx=wakeAtVT.relativeAxial(vxb,scale);
    const double vbase=TailSurface::sectionAngle(TailSurface::Plane::Vertical,vxb,vy,vz)*Convert::radToDeg+iVT;
    const double vangle=TailSurface::sectionAngle(TailSurface::Plane::Vertical,vx,vy,vz)*Convert::radToDeg+iVT;
    const auto vp=FlightModelProfiles::experimentalTailPolar(vangle,false,HTStallAoA,HTPostStallBlendAoA,lift,drag);
    const auto vf=TailSurface::forces(TailSurface::Plane::Vertical,vx,vy,vz,p_EFMdata->rho_SlgFt3,SAVT,vp.cl,vp.cd);
    ForceComponent vt;
    vt.dir.x=vf.x*Convert::lbf_to_N;vt.dir.y=-vf.z*Convert::lbf_to_N;vt.dir.z=vf.y*Convert::lbf_to_N;
    vt.pos.x=-lVT*Convert::feetToMeter;vt.pos.y=hVT*Convert::feetToMeter;vt.pos.z=0;
    aeroForces.push_back(vt);
    verticalTailXForce=vf.x;verticalTailPitchMoment=vf.z*lVT-vf.x*hVT;
    verticalTailRollMoment=hVT*vf.y;verticalTailYawMoment=lVT*vf.y;
    cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA_BASE,vbase);cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA,vangle);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA_DELTA,vangle-vbase);cockpitAPI.setParamNumber(DBG_VT_INCIDENCE,iVT);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_MOMENT,verticalTailYawMoment);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_VX,vx);cockpitAPI.setParamNumber(DBG_VT_WAKE_VY,vy);cockpitAPI.setParamNumber(DBG_VT_WAKE_VZ,vz);
    cockpitAPI.setParamNumber(DBG_VT_PITCH_MOMENT,verticalTailPitchMoment);cockpitAPI.setParamNumber(DBG_VT_X_FORCE,verticalTailXForce);
    cockpitAPI.setParamNumber(DBG_VT_ROLL_MOMENT,verticalTailRollMoment);cockpitAPI.setParamNumber(DBG_VT_YAW_MOMENT,verticalTailYawMoment);
#if AH6LENABLE_SHADOW_LAB
    labInput.htBase={xb,y,zb};labInput.vtBase={vxb,vy,vz};
#endif
}

// Active coupled-tail backend. Removed surfaces must leave its circulation solve.
void AH6LAero::fullPackageEmpennage()
{
    using namespace FullPackage;
    constexpr double ft=.3048,lbf=4.4482216152605;
    const V body{VXB*ft,VYB*ft,VZB*ft},rates{p,q,r};
    const V mr{-(FSMR-FSCG)*.0254,0,-(WLMR-WLCG)*.0254};
    const V tr{-(FSTR-FSCG)*.0254,BLTR*.0254,-(WLTR-WLCG)*.0254};
    const V ht{-(FSHT-FSCG)*.0254,0,-(WLHT-WLCG)*.0254};
    const V vt{-(FSVT-FSCG)*.0254,0,-(WLVT-WLCG)*.0254};
    // Surfaces generated from the hash-pinned conditional photo hypothesis.
    static const std::array<Surface,4> surfaces{{
        {{-4.8259999999999996,0,-1.02616},1.6599999999999999,0.78967584000000013,0.034906585039886591,true},
        {{-4.6770167495728936,0,-0.39254556098443139},1.7318021232683805,0.65058027282827968,0.034906585039886591,false},
        {{-5.1327123393447716,0.82999999999999996,-1.1351042919775267},0.32065787832322284,0.057586766087597163,0.034906585039886591,false},
        {{-5.1327123393447716,-0.82999999999999996,-1.1351042919775267},0.32065787832322284,0.057586766087597163,0.034906585039886591,false}
    }};
    static const Tail tail(surfaces,FULL_STRIPS,FULL_ENDPLATES!=0);
    const double tip=OmegaT*RMR*ft,rho=p_EFMdata->rho_SlgFt3*lbf/std::pow(ft,4);
    double trInduced=postTRInduced*ft;
    if(!p_Damage->tailDriveConnected()||p_Damage->tailRotorBladeIntegrity()==0)trInduced=0;
    std::vector<V> velocities;double grazing=0;
    for(const auto& panel:tail.panels){
        V relative=body+cross(rates,panel.center);
        if(FULL_MR){
            const auto air=rotorAir(panel.center,mr,fullMRNormal,RMR*ft,DWMR*tip,body+cross(rates,mr));
            relative=relative-air.velocity;grazing=std::max(grazing,air.grazing);
        }else{
            const auto& wake=panel.horizontal?wakeAtHT:wakeAtVT;
            const V oldAir=panel.horizontal?V{wake.axial*tip,0,wake.downward*tip}:
                V{wake.axial*tip,experimentalFinAirY*ft,wake.downward*tip};
            relative=relative-oldAir;
        }
        if(FULL_TR_FIN){
            // One native substep lag; rotor/engine states are advanced only ONCE.
            const auto air=rotorAir(panel.center,tr,{0,-1,0},RTR*ft,trInduced,body+cross(rates,tr)-fullMRAirTR);
            relative=relative-air.velocity;grazing=std::max(grazing,air.grazing);
        }
        velocities.push_back(relative);
    }
    const auto result=tail.evaluate(velocities,rho,[&](double angle,bool horizontal){
        const auto c=FlightModelProfiles::experimentalTailPolar(angle,horizontal,HTStallAoA,HTPostStallBlendAoA,
            [&](double a){return fn_CL_NACA0015.interpnf1(a);},[&](double a){return fn_CD_NACA0015.interpnf1(a);});
        return Polar{c.cl,c.cd};
    },FULL_FINITE!=0,p_Damage->tailSurfaceIntegrity());
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_SCHEMA"),1);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_VALID"),result.valid?1:0);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_RESIDUAL"),result.residual);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_INDUCED_WORK"),result.inducedWork);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_GRAZING"),grazing);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("FULL_PACKAGE_TR_LAG_VI_MS"),trInduced);
    horizontalTailXForce=horizontalTailPitchMoment=horizontalTailRollMoment=horizontalTailYawMoment=0;
    verticalTailXForce=verticalTailPitchMoment=verticalTailRollMoment=verticalTailYawMoment=0;
    V htForce,vtForce,htMoment,vtMoment,htVelocity,vtVelocity;
    for(std::size_t i=0;i<tail.panels.size();++i){
        const auto& panel=tail.panels[i];const V f=result.valid?result.forces[i]:V{};
        // Invalid math is visible and disqualifies this prototype; never emit NaN.
        ForceComponent force;force.dir={f.x,-f.z,f.y};
        force.pos={panel.center.x,-panel.center.z,panel.center.y};aeroForces.push_back(force);
        if(panel.horizontal){htForce=htForce+f;htMoment=htMoment+cross(panel.center,f);htVelocity=htVelocity+velocities[i]*(panel.area/surfaces[0].area);}
        else{vtForce=vtForce+f;vtMoment=vtMoment+cross(panel.center,f);vtVelocity=vtVelocity+velocities[i]*(panel.area/(SAVT*ft*ft));}
    }
    horizontalTailXForce=htForce.x/lbf;horizontalTailPitchMoment=htMoment.y/(ft*lbf);
    horizontalTailRollMoment=htMoment.x/(ft*lbf);horizontalTailYawMoment=-htMoment.z/(ft*lbf);
    verticalTailXForce=vtForce.x/lbf;verticalTailPitchMoment=vtMoment.y/(ft*lbf);
    verticalTailRollMoment=vtMoment.x/(ft*lbf);verticalTailYawMoment=-vtMoment.z/(ft*lbf);
    auto publish=[&](const char* name,double value){cockpitAPI.setParamNumber(cockpitAPI.getParamHandle(name),value);};
    const double ha=std::atan2(htVelocity.z,htVelocity.x)*180/pi+iHT,va=std::atan2(vtVelocity.y,vtVelocity.x)*180/pi+iVT;
    publish("DBG_M_HT",horizontalTailPitchMoment);publish("DBG_A_HT",ha);publish("DBG_A_F",alphaF_deg);
    cockpitAPI.setParamNumber(DBG_HT_X_FORCE,horizontalTailXForce);
    cockpitAPI.setParamNumber(DBG_HT_ROLL_MOMENT,horizontalTailRollMoment);cockpitAPI.setParamNumber(DBG_HT_YAW_MOMENT,horizontalTailYawMoment);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_MOMENT,horizontalTailPitchMoment);cockpitAPI.setParamNumber(DBG_HT_WAKE_AOA,ha);
    cockpitAPI.setParamNumber(DBG_HT_WAKE_VX,htVelocity.x/ft);cockpitAPI.setParamNumber(DBG_HT_WAKE_VY,htVelocity.y/ft);cockpitAPI.setParamNumber(DBG_HT_WAKE_VZ,htVelocity.z/ft);
    cockpitAPI.setParamNumber(DBG_HT_SHIELD_FACTOR,1);cockpitAPI.setParamNumber(DBG_HT_INCIDENCE,iHT);
    const double blend=std::max(0.0,std::min(1.0,(std::abs(std::remainder(ha,360.0))-HTStallAoA)/(HTPostStallBlendAoA-HTStallAoA)));
    cockpitAPI.setParamNumber(DBG_HT_POSTSTALL_BLEND,blend);
    cockpitAPI.setParamNumber(DBG_VT_X_FORCE,verticalTailXForce);cockpitAPI.setParamNumber(DBG_VT_PITCH_MOMENT,verticalTailPitchMoment);
    cockpitAPI.setParamNumber(DBG_VT_ROLL_MOMENT,verticalTailRollMoment);cockpitAPI.setParamNumber(DBG_VT_YAW_MOMENT,verticalTailYawMoment);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_MOMENT,verticalTailYawMoment);cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA,va);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_VX,vtVelocity.x/ft);cockpitAPI.setParamNumber(DBG_VT_WAKE_VY,vtVelocity.y/ft);cockpitAPI.setParamNumber(DBG_VT_WAKE_VZ,vtVelocity.z/ft);
    cockpitAPI.setParamNumber(DBG_VT_INCIDENCE,iVT);cockpitAPI.setParamNumber(DBG_AERO_DENSITY,p_EFMdata->rho_SlgFt3);
    KQVT=1;
}
