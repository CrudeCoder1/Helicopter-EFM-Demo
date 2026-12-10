// SPDX-License-Identifier: GPL-3.0-only
// Pure contact/kinematic policies; no simulator or installed DLL access.
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "FlightModel/Systems/Damage.h"
#include <iostream>
#include <limits>
#include <stdexcept>

namespace {
void checkImpact(bool ok,const char* why) {if(!ok)throw std::runtime_error(why);}
bool nearImpact(double a,double b) {return std::abs(a-b)<1e-6;}
GroundImpact::Motion motion(double height,double vertical,double mass=1500,double horizontal=0) {
    GroundImpact::Motion m;m.valid=true;m.reason=0;m.height=height;m.normalSpeed=vertical;m.mass=mass;
    m.position={{0,height,0}};m.speed=std::hypot(vertical,horizontal);return m;
}
}

void impactStateTests() {
    using namespace StructuralImpactDamage;
    const double nan=std::numeric_limits<double>::quiet_NaN();
    State state;
    checkImpact(state.feedback(0,50000,.8,1), "Compression above old .5 cutoff is observed, not discarded");
    checkImpact(state.feedback(0,30000,-.2,1), "Finite negative compression has no unverified range gate");
    checkImpact(state.feedback(1,10000,nan,nan), "Unused invalid metadata does not discard valid contact force");
    state.rejectFeedback(1);state.feedback(4,100);state.feedback(0,nan);
    checkImpact(state.received==6&&state.accepted==3&&state.rejected==3&&state.metadataInvalid==1,
                "Contact acceptance/rejection counters account for every call");
    state.update(.01,{{1,1}},1,false);
    checkImpact(state.sideForce[0]==50000&&state.sideForce[1]==10000&&state.peakForce[0]==50000,
                "Same-contact duplicates keep peak, not summed load");
    checkImpact(nearImpact(state.impulse[0],500)&&nearImpact(state.impulse[1],100), "Fresh frame load integral");
    const auto wear=state.skidWear;
    for(int i=0;i<100;++i)state.update(.01,{{1,1}},1,false);
    checkImpact(state.peakForce[0]==50000&&nearImpact(state.impulse[0],500)&&state.skidWear==wear,
                "Short peak survives sampling; stale force never accumulates impulse or wear");
    state.reset();checkImpact(state.received==0&&state.peakForce[0]==0&&state.impulse[0]==0, "Explicit reset clears impact evidence");

    GroundImpact::Input input;
    input.world(0,1.8,0,0,-6,0);input.ground(0,0,0,1,0);
    auto m=input.consume(1500);checkImpact(m.valid&&m.normalSpeed==-6&&m.height==1.8,"World/surface motion construction");
    checkImpact(!input.consume(1500).valid,"World/surface samples consumed once");
    input.world(0,11.8,0,0,-6,0);input.ground(0,10,0,1,0);
    checkImpact(input.consume(1500).reason==3,"Do not infer stationary terrain contact on object/deck");
    input.world(0,1.8,0,0,-6,0);input.ground(0,0,0,0,0);
    checkImpact(input.consume(1500).reason==2,"Missing surface normal invalidates inference");
    input.world(0,1.8,0,0,-6,0);input.ground(0,0,1,0,0);
    checkImpact(input.consume(1500).reason==3,"Wall/steep surface is not a ground-plane arrest");

    for(double dt:{.001,.006,.02,.05,.1}) {
        State s;
        s.update(dt,{{1,1}},1,false,motion(1.8,-6));
        for(double t=0;t<.1-1e-10;) {
            const double step=std::min(dt,.1-t);t+=step;
            s.update(step,{{1,1}},1,false,motion(1.8-6*t+30*t*t,-6+60*t));
        }
        checkImpact(s.body.events==1&&nearImpact(s.body.totalEnergyJ,24000),"Closing energy agrees across physics step sizes");
        checkImpact(s.skidWear[0]==1&&s.skidWear[1]==1&&s.tailWear>0&&s.tailWear<1,
                    "Ground arrest without skid feedback can damage skids without inventing full boom loss");
        checkImpact(s.lastDamageCause==2,"Distinct kinematic-arrest cause");
        const double energy=s.body.totalEnergyJ;
        for(int i=0;i<100;++i)s.update(dt,{{1,1}},1,false,motion(1.5,0));
        checkImpact(nearImpact(s.body.totalEnergyJ,energy),"No damage/energy from stationary aftermath");
        AH6LDamage d;d.init();d.updateStructuralImpact(dt,motion(1.8,-6));
        d.updateStructuralImpact(.05,motion(1.65,0));
        checkImpact(d.elementIntegrity[35]==0&&d.elementIntegrity[36]==0&&d.elementIntegrity[55]==1,
                    "Inferred impact reaches central skid latches");
        d.onRepair();checkImpact(!d.isRepairNeeded()&&d.impactState().body.events==0,"Repair clears body-impact history/evidence");
    }
    for(double height:{1.8,20.0}) {
        State s;
        for(int i=0;i<200;++i)s.update(.01,{{1,1}},1,false,motion(height,-1.8,1500,100));
        s.update(.01,{{1,1}},1,false,motion(height,0,1500,100));
        checkImpact(s.skidWear[0]==0&&s.skidWear[1]==0&&s.tailWear==0,
                    "Gentle landing is safe regardless of horizontal speed or altitude");
    }
    {
        State s;s.update(.01,{{1,1}},1,false,motion(20,-10));s.update(.01,{{1,1}},1,false,motion(20,0));
        checkImpact(s.body.events==0,"Abrupt airborne manoeuvre is not ground damage");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-4));
        for(int i=1;i<=50;++i)s.update(.01,{{1,1}},1,false,motion(1.8-.03*i,-4+.08*i));
        checkImpact(s.body.events==0,"Near-ground smooth flare below acceleration gate does not trigger");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-6));s.update(.01,{{1,1}},1,false,motion(100,0));
        checkImpact(s.body.events==0&&s.body.reason==4,"Teleport cannot create a crash");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-6));
        auto changed=motion(1.8,0);changed.surfaceHeight=1;s.update(.01,{{1,1}},1,false,changed);
        checkImpact(s.body.events==0,"Surface step cannot create a crash");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-6));s.update(.01,{{1,1}},1,false);
        s.update(.01,{{1,1}},1,false,motion(1.8,0));checkImpact(s.body.events==0,"Missing callbacks break velocity history");
    }
    {
        State s;s.update(.01,{{1,1}},1,true,motion(1.8,-6));s.update(.01,{{1,1}},1,true,motion(1.78,0));
        checkImpact(s.body.events==1&&s.skidWear[0]==0&&s.tailWear==0&&s.protectedNow,
                    "Protected impact remains observable but cannot damage structure");
        s.update(.01,{{1,1}},1,false,motion(1.78,0));checkImpact(s.skidWear[0]==0,"Protection transition never replays old impact");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-6),false);
        s.update(.01,{{1,1}},1,false,motion(1.78,0),false);
        checkImpact(s.body.events==1&&s.skidWear[0]==0,"Cause-disabled build still observes without progressing damage");
    }
    {
        State s;s.update(.1,{{1,1}},1,false,motion(1.8,-3,1000));
        s.feedback(0,ReferenceWeightN*2);s.update(.1,{{1,1}},1,false,motion(1.65,0,1000));
        checkImpact(nearImpact(s.skidWear[0],(2500-BodySkidElasticJ)/BodySkidWorkJ)&&s.skidWear[1]==0,
                    "Spend per-side elastic allowance before localized permanent body set");
        checkImpact(s.lastDamageCause==2,"Sub-yield contact is not permanent damage");
        s.reset();s.update(.01,{{1,1}},1,false,motion(1.8,-14));s.update(.01,{{1,1}},1,false,motion(1.7,0));
        checkImpact(s.tailWear==1,"Severe body arrest can reach boom failure budget");
    }
    for(double dt:{.001,.005,.02,.1}) {
        State s;
        for(int landing=0;landing<10;++landing) {
            for(double t=0;t<.2-1e-10;t+=dt) {
                s.feedback(0,ReferenceWeightN*3.8);s.update(dt,{{1,1}},1,false);
                checkImpact(s.skidWear[0]==0&&s.tailWear==0&&s.skidStage(0)==1,
                            "Repeated sub-yield loading is elastic, never elapsed-time structural wear");
            }
            for(double t=0;t<1-1e-10;t+=dt)s.update(dt,{{1,1}},1,false);
            checkImpact(s.skidStage(0)==0&&s.skidResponse[0].elasticRatio<1e-6&&s.skidWear[0]==0,
                        "Recoverable demand unloads without damage or stale-force creep");
        }
        for(double t=0;t<1-1e-10;t+=dt){s.feedback(0,ReferenceWeightN*6);s.update(dt,{{1,1}},1,false);}
        checkImpact(nearImpact(s.skidWear[0],.5)&&s.skidStage(0)==2&&s.skidWear[1]==0,
                    "Above-yield loading gives bounded permanent set but retains support");
        const double set=s.skidWear[0];
        for(double t=0;t<1-1e-10;t+=dt)s.update(dt,{{1,1}},1,false);
        checkImpact(nearImpact(s.skidWear[0],set)&&s.skidResponse[0].elasticRatio<1e-6,
                    "Elastic demand recovers while permanent set never heals");
        for(int landing=0;landing<10;++landing) {
            for(double t=0;t<.2-1e-10;t+=dt){s.feedback(0,ReferenceWeightN*6);s.update(dt,{{1,1}},1,false);}
            for(double t=0;t<.5-1e-10;t+=dt)s.update(dt,{{1,1}},1,false);
        }
        checkImpact(nearImpact(s.skidWear[0],set),"Same load after yielding does not invent fatigue or creep");
        for(double t=0;t<.2-1e-10;t+=dt){s.feedback(0,ReferenceWeightN*9);s.update(dt,{{1,1}},1,false);}
        checkImpact(s.skidWear[0]==1&&s.skidStage(0)==3,"Beyond permanent-set envelope collapses support");
        s.reset();checkImpact(s.skidWear[0]==0&&s.skidResponse[0].contactSet==0&&s.bodyEpisodeEnergy[0]==0,
                            "Reset clears permanent, elastic and per-event allowance states");
    }
    {
        State s;
        for(int i=0;i<1000;++i){s.feedback(0,ReferenceWeightN*SkidYieldRatio);s.update(.01,{{1,1}},1,false);}
        checkImpact(s.skidWear[0]==0,"Yield boundary is inclusive elastic, no constant-load creep");
        s.reset();s.feedback(0,ReferenceWeightN*SkidCatastrophicRatio);s.update(.001,{{1,1}},1,false);
        checkImpact(s.skidWear[0]==1,"Catastrophic load bypasses observer smoothing");
        s.reset();s.feedback(0,ReferenceWeightN*10);s.update(.1,{{1,1}},1,true);
        s.update(.01,{{1,1}},1,false);
        checkImpact(s.skidWear[0]==0&&s.skidResponse[0].loadRatio==0,"Protected elastic history cannot become deferred plastic damage");
        s.feedback(0,ReferenceWeightN*10);s.update(.1,{{1,1}},1,false,{},false);
        s.update(.01,{{1,1}},1,false);
        checkImpact(s.skidWear[0]==0,"Cause-disabled observer also cannot replay plastic damage");
        s.feedback(0,ReferenceWeightN*10);s.update(nan,{{1,1}},1,false);
        s.update(.01,{{1,1}},1,false);
        checkImpact(s.skidWear[0]==0&&s.skidResponse[0].loadRatio==0,"Invalid step discards pending load and transient strain");
        s.feedback(0,ReferenceWeightN*6);s.update(.1,{{nan,1}},1,false);
        checkImpact(s.skidWear[0]==0&&s.skidResponse[0].loadRatio==0,"Invalid health cannot seed elastic or plastic response");
        s.reset();
        for(int i=0;i<100;++i){s.feedback(0,ReferenceWeightN*3.8);s.update(.01,{{.5,1}},1,false);}
        checkImpact(s.skidWear[0]>0&&s.skidWear[1]==0,"Prior externally damaged skid has reduced yield margin independently");
    }
    {
        State a,b;
        a.update(.1,{{1,1}},1,false,motion(1.8,-3,1000));
        a.update(.1,{{1,1}},1,false,motion(1.65,0,1000));
        checkImpact(a.skidWear[0]==0&&a.skidWear[1]==0&&a.tailWear==0,
                    "A modest inferred arrest fits recoverable allowance, not guaranteed structural damage");
        a.update(.01,{{.25,.25}},.25,false,motion(1.65,0,1000));
        checkImpact(a.skidWear[0]==0&&a.skidWear[1]==0&&a.tailWear==0,
                    "Later external damage cannot replay a previously absorbed body arrest");
        a.reset();a.update(.1,{{1,1}},1,false,motion(1.8,-4,1000));
        a.feedback(0,ReferenceWeightN*6);a.update(.1,{{1,1}},1,false,motion(1.65,0,1000));
        const double contact=(6*(1-std::exp(-.1/SkidLoadResponseS))-SkidYieldRatio)/(SkidCollapseRatio-SkidYieldRatio);
        const double inferred=(6000-BodySkidElasticJ)/BodySkidWorkJ;
        checkImpact(nearImpact(a.skidWear[0],std::max(contact,inferred))&&a.skidWear[1]==0&&a.lastDamageCause==3,
                    "Contact set and post-allowance body dose use max, not sum, on the same frame");
        // Equivalent .1s constant pulse gives the same response under partition.
        a.reset();a.feedback(0,ReferenceWeightN*6);a.update(.1,{{1,1}},1,false);
        for(int i=0;i<100;++i){b.feedback(0,ReferenceWeightN*6);b.update(.001,{{1,1}},1,false);}
        checkImpact(nearImpact(a.skidResponse[0].loadRatio,b.skidResponse[0].loadRatio)
                    &&nearImpact(a.skidWear[0],b.skidWear[0]),"Held load response and set are timestep-consistent");
        AH6LDamage d;d.init();
        for(int i=0;i<100;++i){d.suspensionFeedback(0,ReferenceWeightN*3.8);d.updateStructuralImpact(.01);}
        int event=-1;
        checkImpact(!d.isRepairNeeded()&&!d.popSkidStructureDamage(event),"Elastic-only loading needs no repair or failure events");
        for(int i=0;i<100;++i){d.suspensionFeedback(0,ReferenceWeightN*6);d.updateStructuralImpact(.01);}
        checkImpact(d.isRepairNeeded()&&d.elementIntegrity[35]==1&&!d.popSkidStructureDamage(event),
                    "Permanent set requires repair but does not detach an intact skid");
        d.onRepair();checkImpact(!d.isRepairNeeded()&&d.impactState().skidResponse[0].loadRatio==0,
                                "Repair resets all elastic/plastic observer state");
    }
    std::cout << "PASS: contact accounting, recoverable elastic loads, permanent yield/collapse, body allowance and lifecycle/false-positive guards\n";
}
