// SPDX-License-Identifier: GPL-3.0-only
// Synthetic telemetry equations/guards only, NOT native semantic qualification.
#include "FlightModel/Diagnostics/GroundContactObservation.h"
#include <iostream>
#include <stdexcept>
namespace {
using namespace GroundContactObservation;
void checkGround(bool value,const char* why){if(!value)throw std::runtime_error(why);}
bool nearGround(double a,double b){return std::abs(a-b)<1e-7*std::max(1.0,std::max(std::abs(a),std::abs(b)));}
void fresh(State& s,V velocity={{20,0,0}},V omega={{0,0,0}},V wind={{0,0,0}},Q q={{0,0,0,1}},V n={{0,1,0}},double hObj=0){
    s.world(velocity,{{0,1.6,0}},omega,q);s.body(velocity,omega,wind);s.ground(0,hObj,12345,n);
}
}
void groundContactObserverTests(){
    using namespace GroundContactObservation;
    const V force{{-1000,10000,0}},point{{1,-1,1}};
    const double nan=std::numeric_limits<double>::quiet_NaN();
    State state;fresh(state);
    state.contact(0,{{-3000,20000,0}},{{3,-1,-1}},.9,1,77);
    state.contact(0,force,point,.8,1,78);
    auto snapshot=state.sample(.01,1,{{.2,0,0}},false);const auto& r=snapshot.contacts[0];
    checkGround(snapshot.global[Schema]==1&&snapshot.global[Qualified]==0&&snapshot.global[Hypothesis]==1,
                "Telemetry must never claim native qualification");
    checkGround(snapshot.global[SourceMask]==7&&snapshot.global[WorldAge]==0&&snapshot.global[BodyAge]==0
                &&snapshot.global[SurfaceType]==12345&&snapshot.global[Cgx]==.2,"Raw sources, unknown numeric surface type and reference metadata preserved");
    checkGround(r[FrameCount]==2&&r[Received]==2&&r[Fx]==-1000&&r[Px]==1&&r[WheelSpeed]==78
                &&r[PeakFx]==-3000&&r[PeakPx]==3&&r[PeakOrder]<r[Order],"Latest and retained peak tuples stay coherent, never mix component maxima");
    checkGround(r[CandidateValid]==1&&r[CandidateLoaded]==1&&r[Normal]==10000&&r[Longitudinal]==-1000
                &&r[Lateral]==0&&r[SlipLong]==20&&r[SignedPower]==20000&&r[Work]==200&&r[Distance]==.2,
                "Candidate decomposes force/slip and integrates once per interval, not per duplicated callback");
    checkGround(r[Mx]==-10000&&r[My]==-1000&&r[Mz]==9000,"Published moment is about assumed body origin, not a made-up attachment");
    auto stale=state.sample(.01,1.01,{{0,0,0}},false);
    checkGround(stale.contacts[0][CandidateReason]==1&&stale.contacts[0][Age]==1&&stale.contacts[0][FrameCount]==0
                &&stale.contacts[0][Fx]==-1000&&stale.contacts[0][Work]==200,"Stale tuple retained with age but never reintegrated");
    state.body({{20,0,0}},{{0,0,0}},{{0,0,0}});state.ground(0,0,1,{{0,1,0}});state.contact(0,force,point,0,1,0);
    stale=state.sample(.01,1.02,{{0,0,0}},false);
    checkGround(stale.global[SourceMask]==6&&stale.global[WorldAge]==2&&stale.contacts[0][CandidateReason]==1
                &&stale.contacts[0][Work]==200,"Missing fresh world callback is visible and cannot manufacture work");
    for(int invalid=0;invalid<6;++invalid){
        State s;fresh(s);s.contact(0,force,point,0,1,0);
        int expected=0;
        if(invalid==0){s.contact(0,force,{{nan,0,0}},nan,1,0);expected=2;}
        if(invalid==1){s.world({{nan,0,0}},{{0,1.6,0}},{{0,0,0}},{{0,0,0,1}});expected=4;}
        if(invalid==2){s.world({{20,0,0}},{{0,1.6,0}},{{0,0,0}},{{0,0,0,0}});expected=5;}
        if(invalid==3){s.ground(0,10,1,{{0,1,0}});expected=6;}
        if(invalid==4){s.contact(0,{{2e9,10000,0}},point,0,1,0);expected=7;}
        if(invalid==5){s.world({{20,0,0}},{{0,1.6,0}},{{0,0,0}},{{0,0,std::sqrt(.5),std::sqrt(.5)}});expected=8;}
        const auto out=s.sample(.01,1,{{0,0,0}},false);
        checkGround(out.contacts[0][CandidateValid]==0&&out.contacts[0][CandidateReason]==expected&&out.contacts[0][Work]==0,
                    "Invalid/unqualified candidate inputs carry distinct reasons and no work");
        for(double v:out.global)checkGround(std::isfinite(v),"No nonfinite global publication");
        for(const auto& contact:out.contacts)for(double v:contact)checkGround(std::isfinite(v),"No nonfinite tuple publication");
    }
    {
        State s;fresh(s);s.contact(0,force,point,nan,nan,nan);const auto out=s.sample(.01,1,{{0,0,0}},true);
        checkGround(out.contacts[0][ContactRawMask]==3&&out.contacts[0][CandidateValid]==1&&out.contacts[0][Work]==200
                    &&out.global[Protected]==1,"Unused invalid metadata never rejects finite vectors; protection remains observable");
        s.reset();fresh(s);s.nullContact(0);s.contact(-1,force,point,0,1,0);s.nullContact(9);
        const auto bad=s.sample(.01,1,{{0,0,0}},false);
        checkGround(bad.global[BadContactCount]==3&&bad.contacts[0][Received]==1&&bad.contacts[0][ContactRawMask]==0,
                    "Null/bad-index calls count once with no manufactured valid tuple");
        s.reset();fresh(s);s.contact(0,force,point,0,1,0);auto step=s.sample(nan,1,{{0,0,0}},false);
        checkGround(step.global[SnapshotValid]==0&&step.contacts[0][CandidateReason]==3&&step.contacts[0][Work]==0,
                    "Invalid step preserves raw evidence without integrating candidate work");
        fresh(s,{{0,0,0}},{{0,0,0}},{{100,0,0}});s.contact(0,force,point,0,1,0);step=s.sample(.01,2,{{0,0,0}},false);
        checkGround(step.global[WindX]==100&&step.contacts[0][Work]==0&&step.contacts[0][SlipLong]==0,
                    "Ground-velocity candidate must not subtract wind");
    }
    {
        State s;fresh(s,{{0,0,0}},{{0,1,0}});s.contact(0,force,point,0,1,0);
        const auto yaw=s.sample(.01,1,{{0,0,0}},false);
        checkGround(yaw.contacts[0][SlipLong]==1&&yaw.contacts[0][SlipSide]==-1&&yaw.contacts[0][Work]==10,
                    "Yaw rate changes contact-point slip through omega cross r");
        s.reset();fresh(s);s.contact(0,{{1000,10000,0}},point,0,1,0);const auto sign=s.sample(.01,1,{{0,0,0}},false);
        checkGround(sign.contacts[0][SignedPower]==-20000&&sign.contacts[0][Work]==0&&sign.contacts[0][NegativePowerSamples]==1,
                    "Driving-force sign is diagnosed, not converted into wear with absolute value");
        s.reset();fresh(s);s.contact(0,{{-1000,0,0}},point,0,1,0);const auto air=s.sample(.01,1,{{0,0,0}},false);
        checkGround(air.contacts[0][CandidateLoaded]==0&&air.contacts[0][Work]==0,"No supported normal reaction, no loaded-slide work");
    }
    double work=-1;
    for(double dt:{.001,.005,.02,.1}){
        State s;Snapshot out;
        for(double t=0;t<1-1e-10;t+=dt){fresh(s);s.contact(0,force,point,0,1,0);out=s.sample(dt,t+dt,{{0,0,0}},false);}
        checkGround(nearGround(out.contacts[0][Work],20000)&&nearGround(out.contacts[0][Distance],20),"Constant-load candidate integrals consistent across timesteps");
        if(work>=0)checkGround(nearGround(out.contacts[0][Work],work),"No frame-rate-dependent candidate work");work=out.contacts[0][Work];
        s.reset();out=s.sample(.01,0,{{0,0,0}},false);
        checkGround(out.global[Sequence]==1&&out.contacts[0][Work]==0&&out.contacts[0][PeakN]==0&&out.contacts[0][Age]==-1,
                    "Explicit reset clears counters/peaks/integrals with a visibly absent sample");
    }
    std::cout<<"PASS: read-only contact tuples/frames, unqualified directional hypotheses, wind/rotation/sign/metadata guards and work integration\n";
}
