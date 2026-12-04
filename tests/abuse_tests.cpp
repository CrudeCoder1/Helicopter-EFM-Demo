// SPDX-License-Identifier: GPL-3.0-only
// Pure policy regressions, not measured fatigue lives or native flight acceptance.
#include "FlightModel/Systems/EngineAbuse.h"
#include "FlightModel/Systems/RotorOverspeed.h"
#include "FlightModel/Systems/ComponentFailures.h"
#include <limits>
#include <stdexcept>
#include <iostream>

static void check(bool ok) { if (!ok) throw std::runtime_error("Abuse policy invariant failed"); }
static bool closeTo(double a, double b) { return std::abs(a-b)<1e-9; }
static void run(RotorOverspeed::State& state, double duration, double dt, double nr, bool immortal=false) {
    for (double elapsed=0; elapsed<duration-1e-10;) {
        const double step=std::min(dt, duration-elapsed);
        state.update(step,nr,immortal); elapsed+=step;
    }
}

void abuseTests() {
    for (double n1 : {64.,83.,105.,105.5,106.}) {
        EngineAbuse::State state;
        for (int i=0; i<18000; ++i) state.update(.1,n1,650,false,true,false);
        check(state.wear()==0); // 30 minutes, with no invented nominal-range power loss.
        if (n1>105) check(closeTo(state.n1High_s,1800));
    }
    EngineAbuse::State extreme;
    extreme.update(30,106.5,650,false,true,false);
    check(closeTo(extreme.speedWear,.25)); // Only the existing >106% branch remains.
    extreme.reset(); check(extreme.wear()==0 && extreme.n1High_s==0);

    // Thermal curves/allowances are unchanged, including their exact boundary cases.
    for (double dt : {.003,.006,.02,.1}) {
        auto thermal = [&](double seconds,double tot,bool starting) {
            EngineAbuse::State s;
            for (double elapsed=0; elapsed<seconds-1e-9;) {
                const double step=std::min(dt,seconds-elapsed);
                s.update(step,100,tot,starting,!starting,false); elapsed+=step;
            }
            check(s.speedWear==0); return s.thermalWear;
        };
        check(thermal(360,694,false)==0);
        check(closeTo(thermal(360,768,false),.1));
        check(closeTo(thermal(30,800,false),18*std::pow(1+32./137,2)/60));
        check(thermal(10,826,true)==0);
        check(closeTo(thermal(11,900,true),std::pow(74./101,2)/60));
        check(closeTo(thermal(2,927,true),1./15));
        check(closeTo(thermal(3,950,true),2*std::pow(1.23,2)/15));
    }

    for (double dt : {.001,.003,.006,.012,.02,.1,.25}) {
        for (double nr : {0.,100.,105.,110.,115.}) {
            RotorOverspeed::State s; run(s,60,dt,nr);
            check(s.wear==0 && s.exposure_s==0 && !s.failed());
        }
        for (double nr : {116.,118.,119.}) {
            RotorOverspeed::State s;
            run(s,5,dt,nr); check(closeTo(s.wear,0));
            run(s,60,dt,nr);
            check(closeTo(s.wear,std::pow((nr-115)/5,2)/2));
            const double wear=s.wear;
            run(s,1,dt,100); check(closeTo(s.wear,wear) && s.exposure_s==0);
            run(s,5,dt,nr); check(closeTo(s.wear,wear)); // New grace episode, no healing.
        }
        RotorOverspeed::State critical;
        run(critical,.49,dt,120); check(!critical.failed());
        run(critical,.01,dt,120); check(critical.failed() && critical.wear==1);
        run(critical,1,dt,100); check(critical.failed());
        critical.reset(); check(!critical.failed() && critical.exposure_s==0);
        run(critical,.25,dt,120); run(critical,.1,dt,119.999);
        run(critical,.25,dt,120); check(!critical.failed()); // Critical dwell must be continuous.
        run(critical,.25,dt,120,true);
        check(critical.critical_s==0 && critical.exposure_s==0 && !critical.failed());
        run(critical,.25,dt,120); check(!critical.failed());
        RotorOverspeed::State full;
        run(full,193,dt,119); check(full.failed()); // Progressive endpoint also latches failure.
    }
    for (double bad : {-1., std::numeric_limits<double>::quiet_NaN(), std::numeric_limits<double>::infinity()}) {
        RotorOverspeed::State s; run(s,.25,.01,120);
        s.update(.01,bad,false); check(s.critical_s==0 && s.wear==0);
        run(s,.25,.01,120); check(!s.failed());
    }
    for (double dt : {0.,-.01,.251,std::numeric_limits<double>::quiet_NaN(),std::numeric_limits<double>::infinity()}) {
        RotorOverspeed::State s; run(s,.25,.01,120);
        s.update(dt,120,false); check(s.critical_s==0 && s.wear==0);
    }

    // Keep the existing automatic drivetrain rule, including immediate severe
    // overtorque wear; this is independent of the new rotor-overspeed path.
    ComponentFailures::Policy policy; policy.automaticOvertorqueFailure=true;
    ComponentFailures::State drive(policy);
    drive.updateDrive(300,policy.takeoffTorque_Nm,false);
    check(drive.driveDamage()==0 && !drive.driveDisconnected());
    drive.updateDrive(599,policy.takeoffTorque_Nm,false);
    check(closeTo(drive.driveDamage(),599./600) && !drive.driveDisconnected());
    drive.updateDrive(1,policy.takeoffTorque_Nm,false);
    check(drive.driveDisconnected());
    drive.reset(); drive.updateDrive(1,2*policy.takeoffTorque_Nm,false);
    check(drive.driveDamage()>0 && drive.takeoffExposure_s()==1);
    ComponentFailures::State oil;
    oil.forceOilLeak(); oil.updateEngine(180,100,false);
    check(oil.oilFraction()==0 && oil.lubricationDamage()>0);
    oil.updateEngine(60,100,false); check(oil.engineOut());
    std::cout << "PASS: nominal N1, preserved thermal/oil/overtorque policy, rotor thresholds/dwell/rates/reset/invalid inputs\n";
}
