#include "../Aero.h"
#include "ExperimentalSubsteps.h"
#include "PostR14Ledger.h"

namespace {
    void publishFrame(EDPARAM& api,const std::array<double,FlightModelProfiles::FrameChannelCount>& values){
        static std::array<void*,FlightModelProfiles::FrameChannelCount> handles{};
        if(!handles[0])for(int i=0;i<FlightModelProfiles::FrameChannelCount;++i)handles[i]=api.getParamHandle(FlightModelProfiles::frameChannelNames()[i]);
        for(int i=0;i<FlightModelProfiles::FrameChannelCount;++i)api.setParamNumber(handles[i],values[i]);
    }
}
void AH6LAero::resetExperimentalSubstepDiagnostics(){publishFrame(cockpitAPI,{});}

void AH6LAero::updateExperimental(double engtorque){
    using namespace FlightModelProfiles;
    const double engineStart=OmegaE,rotorStart=Omega,frameDt=p_EFMdata->deltaTime;
    const auto firstForce=aeroForces.size(),firstMoment=aeroMoments.size();
    double engineImpulse=0,rotorImpulse=0,bladeScale=1;bool speedGuard=false,transportFallback=false,bladeInvalid=false;
    static void* transportClamped=cockpitAPI.getParamHandle("EXP_HT_TRANSPORT_CLAMPED");
    static void* bladeScaleHandle=cockpitAPI.getParamHandle("BLADE_FORCE_GUARD_SCALE");
    static void* bladeInvalidHandle=cockpitAPI.getParamHandle("BLADE_FORCE_GUARD_INVALID");
    // Engine/governor advances at the original outer-frame rate. Gross torque
    // and DCS body inputs are held over this internal aero/drivetrain integration.
    YawDiagnostics::Frame yawObservation(cockpitAPI.getParamNumber(cockpitAPI.getParamHandle("AH6L_YAW_RECORD_ENABLE"))>.5);
    PostR14::Ledger postLedger;int postEngineRest=0,postOtherGuard=0;
    const auto frame=integrateAeroFrame(*p_EFMdata,aeroForces,aeroMoments,[&](){
        const auto yawFirstForce=aeroForces.size(),yawFirstMoment=aeroMoments.size();
        const double postE=OmegaE,postR=Omega;
        updateExperimentalStep(engtorque);
        if(cockpitAPI.getParamNumber(DBG_DRIVETRAIN_SPEED_GUARD)>.5) {
            if(OmegaE==0 && Omega>0 && Omega<1.2*OmegaT)++postEngineRest;else ++postOtherGuard;
        }
        if(p_EFMdata->time>.25)postLedger.add(JE,JMR,postE,OmegaE,postR,Omega,
            cockpitAPI.getParamNumber(DBG_ENGINE_NET_TORQUE),cockpitAPI.getParamNumber(DBG_ROTOR_NET_TORQUE),
            mainRotorDriveTorque,p_EFMdata->deltaTime,cockpitAPI.getParamNumber(DBG_ENGINE_GROSS_TORQUE),
            cockpitAPI.getParamNumber(DBG_N2_ACCESSORY_TORQUE),-QMRfiltered,-QTRfiltered,
            cockpitAPI.getParamNumber(DBG_ROTOR_FRICTION_TORQUE));
        yawObservation.observe(aeroForces,aeroMoments,yawFirstForce,yawFirstMoment);
        if(p_EFMdata->time>.25){
            engineImpulse+=(cockpitAPI.getParamNumber(DBG_ENGINE_NET_TORQUE)-mainRotorDriveTorque)*p_EFMdata->deltaTime;
            rotorImpulse+=cockpitAPI.getParamNumber(DBG_ROTOR_NET_TORQUE)*p_EFMdata->deltaTime;
            speedGuard=speedGuard||cockpitAPI.getParamNumber(DBG_DRIVETRAIN_SPEED_GUARD)>.5;
        }
        transportFallback=transportFallback||cockpitAPI.getParamNumber(transportClamped)>.5;
        bladeScale=std::min(bladeScale,cockpitAPI.getParamNumber(bladeScaleHandle));
        bladeInvalid=bladeInvalid||cockpitAPI.getParamNumber(bladeInvalidHandle)>.5;
    });
    // Historical local-flow/force/drive channels retain final-substep meaning.
    // These separate channels describe the complete frame actually sent to DCS.
    std::array<double,FrameChannelCount> values{};
    values[FrameSteps]=frame.plan.count;values[FrameSubDt]=frame.plan.dt;
    values[FrameDt]=std::isfinite(frameDt)?frameDt:0;
    values[FrameFx]=frame.applied.force.x;values[FrameFy]=frame.applied.force.y;values[FrameFz]=frame.applied.force.z;
    values[FrameMx]=frame.applied.moment.x;values[FrameMy]=frame.applied.moment.y;values[FrameMz]=frame.applied.moment.z;
    values[FrameEngineImpulse]=engineImpulse;values[FrameRotorImpulse]=rotorImpulse;
    values[FrameEngineResidual]=engineImpulse-JE*(OmegaE-engineStart);
    values[FrameRotorResidual]=rotorImpulse-JMR*(Omega-rotorStart);
    values[FrameSpeedGuard]=speedGuard?1:0;values[FrameTransportFallback]=transportFallback?1:0;
    values[FrameBudgetLimited]=frame.plan.budgetLimited?1:0;values[FrameValid]=frame.plan.valid?1:0;
    values[FrameEngineStart]=engineStart;values[FrameRotorStart]=rotorStart;
    values[FrameForceCount]=double(aeroForces.size()-firstForce);values[FrameMomentCount]=double(aeroMoments.size()-firstMoment);
    values[FrameBladeScale]=frame.plan.valid?bladeScale:0;values[FrameBladeInvalid]=bladeInvalid?1:0;
    postLedger.publish(cockpitAPI);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_ENGINE_REST_SUBSTEPS"),postEngineRest);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_OTHER_SPEED_GUARD_SUBSTEPS"),postOtherGuard);
    publishFrame(cockpitAPI,values);
    publishYawObservation(yawObservation,frame);
}
