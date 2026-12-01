#include "Aero.h"
#include <string>

void AH6LAero::publishYawObservation(const YawDiagnostics::Frame& observation,
    const FlightModelProfiles::SubstepFrame& frame)
{
    if(!observation.enabled)return;
    using namespace YawDiagnostics;
    static std::array<void*,Count> handles{};
    static double sequence=0;
    if(!handles[0])for(int i=0;i<Count;++i)
        handles[i]=cockpitAPI.getParamHandle((std::string("AH6L_YAW_")+names()[i]).c_str());
    Snapshot s;
    s.set(Schema,1);s.set(Sequence,++sequence);s.set(Time,p_EFMdata->time);s.set(FrameDt,p_EFMdata->deltaTime);
    s.set(GroupsValid,observation.valid&&observation.samples==unsigned(frame.plan.count)?1:0);
    s.set(Mass,p_EFMdata->mass_kg);
    s.set(Cgx,p_EFMdata->centerOfGravity.x);s.set(Cgy,p_EFMdata->centerOfGravity.y);s.set(Cgz,p_EFMdata->centerOfGravity.z);
    s.set(Ixx,p_EFMdata->inertia.x);s.set(Iyy,p_EFMdata->inertia.y);s.set(Izz,p_EFMdata->inertia.z);
    s.set(Rho,p_EFMdata->rho);s.set(AeroRho,p_EFMdata->rho_SlgFt3);
    s.set(Vx,VXB*Convert::feetToMeter);s.set(Vy,VYB*Convert::feetToMeter);s.set(Vz,VZB*Convert::feetToMeter);
    s.set(P,p);s.set(Q,q);s.set(R,r);s.set(Pdot,pDot);s.set(Qdot,qDot);s.set(Rdot,rDot);
    s.set(Pitch,ThetaB);s.set(Roll,PhiB);
    s.set(RawPedal,p_flightControl->PedalInput);s.set(Pedal,p_flightControl->pedalOutput);
    s.set(PedalTrim,p_flightControl->pedalTrim);s.set(PedalTrimEnabled,p_flightControl->pedalTrimEnabled?1:0);
    s.set(Collective,p_flightControl->CollectiveInput);s.set(Nr,Omega/OmegaT*100);
    s.set(TrPitch,p_flightControl->pedalOutput*16+9); // impressed pitch, not thrust-feedback-corrected pitch
    s.set(TrThrust,TTR);s.set(TrDw,DWTR);s.set(TrLambda,LambdaTR);s.set(TrLoadTorque,QTRfiltered);
    s.set(TrMuX,cockpitAPI.getParamNumber(DBG_TR_WAKE_MUX));s.set(TrMuZ,cockpitAPI.getParamNumber(DBG_TR_WAKE_MUZ));
    s.set(FinVx,cockpitAPI.getParamNumber(DBG_VT_WAKE_VX));s.set(FinVy,cockpitAPI.getParamNumber(DBG_VT_WAKE_VY));
    s.set(FinVz,cockpitAPI.getParamNumber(DBG_VT_WAKE_VZ));s.set(FinBeta,cockpitAPI.getParamNumber(DBG_VT_WAKE_BETA));
    s.set(FinAirY,experimentalFinAirY);s.set(FinAirZ,wakeAtVT.downward*OmegaT*RMR);
    s.set(Fx,frame.applied.force.x);s.set(Fy,frame.applied.force.y);s.set(Fz,frame.applied.force.z);
    s.set(Mx,frame.applied.moment.x);s.set(My,frame.applied.moment.y);s.set(Mz,frame.applied.moment.z);
    for(int i=0;i<GroupCount;++i){
        s.set(Channel(MrMy+i),observation.yaw(Group(i)));
        s.set(Channel(MrMx+i),observation.roll(Group(i)));
        s.set(Channel(MrFz+i),observation.lateral(Group(i)));
    }
    static void* speed=cockpitAPI.getParamHandle("EXP_NUM_SPEED_GUARD");
    static void* transport=cockpitAPI.getParamHandle("EXP_NUM_TRANSPORT_FALLBACK");
    static void* scale=cockpitAPI.getParamHandle("EXP_NUM_BLADE_SCALE");
    static void* invalid=cockpitAPI.getParamHandle("EXP_NUM_BLADE_INVALID");
    s.set(Substeps,frame.plan.count);s.set(SpeedGuard,cockpitAPI.getParamNumber(speed));
    s.set(TransportFallback,cockpitAPI.getParamNumber(transport));s.set(BudgetLimited,frame.plan.budgetLimited?1:0);
    s.set(BladeScale,cockpitAPI.getParamNumber(scale));s.set(BladeInvalid,cockpitAPI.getParamNumber(invalid));
    s.set(Valid,s.finite&&frame.plan.valid&&s.values[GroupsValid]>.5&&p_EFMdata->time>.25?1:0);
    // Negative sequence invalidates an in-progress write. Readers require the
    // same positive sequence before/after reading (old positive alone is unsafe).
    cockpitAPI.setParamNumber(handles[Sequence],-s.values[Sequence]);
    for(int i=0;i<Count;++i)if(i!=Sequence)cockpitAPI.setParamNumber(handles[i],s.values[i]);
    cockpitAPI.setParamNumber(handles[Sequence],s.values[Sequence]);
}
