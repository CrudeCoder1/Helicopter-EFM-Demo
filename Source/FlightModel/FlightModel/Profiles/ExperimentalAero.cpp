#include "../Aero.h"
#include "ExperimentalFinWake.h"
#include "ExperimentalFinDirection.h"
#include "ExperimentalTailPolar.h"

namespace {
    void publishTransport(EDPARAM& api,double delay,double weight,double current,double applied,bool ready,bool clamped)
    {
        static void* handles[]={
            api.getParamHandle("EXP_HT_TRANSPORT_DELAY"),api.getParamHandle("EXP_HT_TRANSPORT_WEIGHT"),
            api.getParamHandle("EXP_HT_SOURCE_CURRENT"),api.getParamHandle("EXP_HT_SOURCE_APPLIED"),
            api.getParamHandle("EXP_HT_HISTORY_READY"),api.getParamHandle("EXP_HT_TRANSPORT_CLAMPED")};
        const double values[]={delay,weight,current,applied,ready?1.0:0.0,clamped?1.0:0.0};
        for(int i=0;i<6;++i)api.setParamNumber(handles[i],values[i]);
    }
    void publishFinWake(EDPARAM& api,bool coupled,double baseZ,double airZ,double pitchDelta,double yawDelta)
    {
        static void* handles[]={
            api.getParamHandle("EXP_VT_WAKE_COUPLED"),api.getParamHandle("EXP_VT_WAKE_VZ_BASE"),
            api.getParamHandle("EXP_VT_WAKE_VERTICAL"),api.getParamHandle("EXP_VT_PITCH_DELTA"),
            api.getParamHandle("EXP_VT_YAW_DELTA")};
        const double values[]={coupled?1.0:0.0,baseZ,airZ,pitchDelta,yawDelta};
        for(int i=0;i<5;++i)api.setParamNumber(handles[i],values[i]);
    }
    void publishFinDirection(EDPARAM& api,const FlightModelProfiles::FinDirection& direction,double airY)
    {
        static void* handles[]={api.getParamHandle("EXP_VT_AIR_Y"),api.getParamHandle("EXP_VT_NORMAL_X"),
            api.getParamHandle("EXP_VT_NORMAL_Y"),api.getParamHandle("EXP_VT_NORMAL_Z"),api.getParamHandle("EXP_VT_GEOMETRY_VALID")};
        const double values[]={airY,direction.normal.x,direction.normal.y,direction.normal.z,direction.geometryValid?1.0:0.0};
        for(int i=0;i<5;++i)api.setParamNumber(handles[i],values[i]);
    }
}

void AH6LAero::resetExperimentalWakeTransport()
{
    experimentalWakeTransport.reset();
    experimentalFinAirY=0;
    fullMRNormal={0,0,1};fullMRAirTR={};
    publishTransport(cockpitAPI,0,0,0,0,false,false);
    publishFinWake(cockpitAPI,false,0,0,0,0);
    publishFinDirection(cockpitAPI,{},0);
    resetExperimentalSubstepDiagnostics();
}

void AH6LAero::applyExperimentalFinWake(std::size_t firstEmpennageForce)
{
    const double lVT=(FSVT-FSCG)/12.0,hVT=(WLVT-WLCG)/12.0;
    // Frozen EmpennageModule appends HT then VT. Check the seam rather than
    // assuming a global force index; never append a second fin force.
    if(aeroForces.size()!=firstEmpennageForce+2){
        publishFinWake(cockpitAPI,false,0,0,0,0);return;
    }
    auto& force=aeroForces[firstEmpennageForce+1];
    if(std::abs(force.pos.x+lVT*Convert::feetToMeter)>1e-5
        ||std::abs(force.pos.y-hVT*Convert::feetToMeter)>1e-5||std::abs(force.pos.z)>1e-5){
        publishFinWake(cockpitAPI,false,0,0,0,0);return;
    }
    const double tip=OmegaT*RMR;
    const double vx=wakeAtVT.relativeAxial(VXB*KQVT-q*hVT,tip);
    const double vy=VYB-r*lVT+p*hVT;
    const double vzBase=VZB+q*lVT;
    const double airZ=wakeAtVT.downward*tip;
    const double airY=experimentalFinAirY;
    const auto change=FlightModelProfiles::finVectorWake(vx,vy,vzBase,airY,airZ,p_EFMdata->rho_SlgFt3,SAVT,iVT,
        [&](double angle,double& cl,double& cd){
            const auto c=FlightModelProfiles::experimentalTailPolar(angle,false,HTStallAoA,HTPostStallBlendAoA,
                [&](double a){return fn_CL_NACA0015.interpnf1(a);},[&](double a){return fn_CD_NACA0015.interpnf1(a);});
            cl=c.cl;cd=c.cd;
        });
    const auto& d=change.delta;
    const auto moments=FlightModelProfiles::finWakeMoments(d,lVT,hVT);
    if(airY!=0||airZ!=0){
        // EFM body X/Y/Z = forward/right/down; DCS = forward/up/right.
        FlightModelProfiles::applyFinWakeForce(force,d,Convert::lbf_to_N);
        verticalTailXForce+=d.x;
        verticalTailPitchMoment+=moments.pitch;
        verticalTailRollMoment+=moments.roll;
        verticalTailYawMoment+=moments.yaw;
    }
    cockpitAPI.setParamNumber(DBG_VT_WAKE_VZ,change.relativeZ);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_VY,change.relativeY);
    const double baseAngle=TailSurface::sectionAngle(TailSurface::Plane::Vertical,VXB*KQVT-q*hVT,vy,vzBase)*Convert::radToDeg+iVT;
    cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA,change.angleDeg);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_BETA_DELTA,change.angleDeg-baseAngle);
    cockpitAPI.setParamNumber(DBG_VT_X_FORCE,verticalTailXForce);
    cockpitAPI.setParamNumber(DBG_VT_PITCH_MOMENT,verticalTailPitchMoment);
    cockpitAPI.setParamNumber(DBG_VT_ROLL_MOMENT,verticalTailRollMoment);
    cockpitAPI.setParamNumber(DBG_VT_YAW_MOMENT,verticalTailYawMoment);
    cockpitAPI.setParamNumber(DBG_VT_WAKE_MOMENT,verticalTailYawMoment);
    // labInput.vtBase intentionally remains the no-wake base captured by the
    // Classic module: the independent shadow field must not subtract wake twice.
    publishFinWake(cockpitAPI,true,vzBase,airZ,moments.pitch,moments.yaw);
}

void AH6LAero::updateExperimentalStep(double engtorque)
{
#if defined(AH6L_SEPARATION_CANDIDATE)
    p_Damage->syncSeparation();
#endif
    // Same sequencing as the frozen Classic update. r2 transports HT loading;
    // r4 directs the fin's accepted wake strength along the actual disk normal.
    MainRotorModule();
    const double tip=OmegaT*RMR;
    const double normalDistance=-(FSHT-FSMR)/12.0*sin(iS)-(WLHT-WLMR)/12.0*cos(iS);
    // LambdaMR is upward-positive relative through-disk flow. Its negative is
    // signed AIR convection along the downward shaft normal, normalized by tip.
    const auto transport=experimentalWakeTransport.update(p_EFMdata->time,DWMR,normalDistance,-LambdaMR*tip);
    if(transport.weight>0&&transport.applied!=DWMR){
        const double ratio=transport.applied/DWMR; // helper requires current > 1e-9
        wakeAtHT.induced*=ratio;
        wakeAtHT.axial*=ratio;
        wakeAtHT.downward*=ratio;
        cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT,wakeAtHT.induced);
        cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT_X,wakeAtHT.axial);
        cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT_Z,wakeAtHT.downward);
    }
    publishTransport(cockpitAPI,transport.delay,transport.weight,DWMR*tip,transport.applied*tip,
        transport.historyReady,transport.clamped);
    double health[NUM_BLADES];
    for(int b=0;b<NUM_BLADES;++b)health[b]=p_Damage->elementIntegrity[BLADE_1_CENTER+b*3];
    const auto direction=FlightModelProfiles::finDiskDirection(Beta,Psi,Delt,health,NUM_BLADES,RMR,e,iS);
    wakeAtVT.axial=wakeAtVT.induced*direction.normal.x;
    wakeAtVT.downward=wakeAtVT.induced*direction.normal.z;
    experimentalFinAirY=wakeAtVT.induced*tip*direction.normal.y;
    publishFinDirection(cockpitAPI,direction,experimentalFinAirY);
    fullMRNormal={direction.normal.x,direction.normal.y,direction.normal.z};
    const FullPackage::V mr{-(FSMR-FSCG)*.0254,0,-(WLMR-WLCG)*.0254};
    const FullPackage::V tr{-(FSTR-FSCG)*.0254,BLTR*.0254,-(WLTR-WLCG)*.0254};
    const FullPackage::V body{VXB*.3048,VYB*.3048,VZB*.3048},rates{p,q,r};
    fullMRAirTR=FULL_MR?FullPackage::rotorAir(tr,mr,fullMRNormal,RMR*.3048,DWMR*tip*.3048,body+FullPackage::cross(rates,mr)).velocity:FullPackage::V{};
    cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_VT_X,wakeAtVT.axial);
    cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_VT_Z,wakeAtVT.downward);
    FuselageModule();
    const auto firstEmpennageForce=aeroForces.size();
    ExperimentalEmpennageModule();
    // Fin forces already contain the complete spatial MR/TR field. No second wake pass.
#if defined(AH6L_SEPARATION_CANDIDATE)
    if (p_Damage->tailSeparated()) {
        // Remove both final tail forces AFTER fin-wake correction, so a later
        // wake pass cannot put a removed fin back into the applied force list.
        for (std::size_t i=firstEmpennageForce;i<aeroForces.size();++i) aeroForces[i].dir={0,0,0};
        horizontalTailXForce=horizontalTailPitchMoment=horizontalTailRollMoment=horizontalTailYawMoment=0;
        verticalTailXForce=verticalTailPitchMoment=verticalTailRollMoment=verticalTailYawMoment=0;
        void* channels[]={DBG_HT_X_FORCE,DBG_HT_ROLL_MOMENT,DBG_HT_YAW_MOMENT,DBG_HT_WAKE_MOMENT,
            DBG_VT_X_FORCE,DBG_VT_PITCH_MOMENT,DBG_VT_ROLL_MOMENT,DBG_VT_YAW_MOMENT,DBG_VT_WAKE_MOMENT,
            cockpitAPI.getParamHandle("DBG_M_HT")};
        for (auto channel:channels) cockpitAPI.setParamNumber(channel,0);
    }
#endif
    TailRotorModule();
    if(p_EFMdata->time>0.25){
        RotorDegreeOfFreedom(engtorque);
#if AH6LENABLE_SHADOW_LAB
        UpdateShadowLab();
#endif
    }
}
