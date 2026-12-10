// SPDX-License-Identifier: GPL-3.0-only
// Actual engine/electrical headers with cockpit calls mocked; no DCS DLL loading.
// Matches the active FM engine-time and component-damage compile policy.
#define R13_ENGINE_TIME 1
#define R13_DENSITY 1
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "mock_cockpit.h"
#include <limits>
#include <stdexcept>

#define GetModuleHandleA MockCockpit::module
#define GetProcAddress MockCockpit::proc
#include "FlightModel/Systems/Engine.h"
#undef GetModuleHandleA
#undef GetProcAddress
// G_Params is provided by the actual FM in damage_integration_tests.cpp.
using MockCockpit::parameters;

#undef near // Windows legacy memory-model macro; numerical helper below.
static void checkAt(bool ok, int line) {
    if (!ok) throw std::runtime_error("Governor/engine integration failed at line "+std::to_string(line));
}
#define check(ok) checkAt((ok), __LINE__)
static bool near(double a, double b) { return std::abs(a-b)<1e-9; }

void governorEngineTests() {
    using namespace N2Governor;
    EFMData data;
    data.setAtmosphere(0, 288.15, 340, 1.225, 101325);
    FlightControls controls;
    ElectricSystem electric;
    TurboshaftEngine engine(data, controls, electric);
    AH6LDamage damage;
    damage.init(); engine.attachDamage(damage);
    auto hot = [&]() { engine.initHot(); electric.initHot(); electric.update(.006, 1); };
    auto tick = [&](bool fuel=true) { data.update(.006); engine.update(.006, fuel, 100); };
    hot();
    check(near(engine.getGovernorReference(), 98));
    check(near(engine.getGovernorTargetN2(), 98));
    controls.CollectiveInput=.4;
    check(near(engine.getGovernorTargetN2(), 100));
    controls.CollectiveInput=1;
    check(near(engine.getGovernorTargetN2(), 100));
    check(!engine.governorCommand(3000, 1));
    engine.governorCommand(PilotCommand, 1);
    for (int i=0; i<100; ++i) tick();
    check(near(engine.getGovernorReference(), 98.6));
    check(near(parameters["N2_GOV_REFERENCE_PCT"], 98.6));
    check(near(parameters["N2_GOV_TARGET_PCT"], 100.6));
    engine.governorCommand(PilotCommand, 0); tick();
    check(near(engine.getGovernorReference(), 98.6));
    // Actual electrical power loss cancels a hold, not the retained reference.
    engine.governorCommand(CopilotCommand, -1);
    electric.setPowerSw(0); electric.update(.006, 1); tick();
    check(near(engine.getGovernorReference(), 98.6));
    electric.setPowerSw(1); electric.update(.006, 1); tick();
    check(near(engine.getGovernorReference(), 98.6));
    for (double throttle : {0., .95, -1., std::numeric_limits<double>::quiet_NaN()}) {
        hot(); engine.throttleInput=throttle;
        engine.governorCommand(PilotCommand, 1); tick();
        check(near(engine.getGovernorReference(), 98));
        engine.throttleInput=1; tick();
        check(near(engine.getGovernorReference(), 98));
    }
    hot(); engine.governorCommand(PilotCommand, 1); tick(false);
    check(near(engine.getGovernorReference(), 98)); tick();
    check(near(engine.getGovernorReference(), 98));
    engine.initCold(); electric.initHot();
    engine.governorCommand(PilotCommand, 1); tick();
    check(near(engine.getGovernorReference(), 98));
    hot(); engine.governorCommand(PilotCommand, 1); tick();
    engine.initCold(); check(near(engine.getGovernorReference(), 98));
    hot(); tick(); check(near(engine.getGovernorReference(), 98));
    // Reference drives the existing N1/torque loop, not a cosmetic parameter.
    controls.CollectiveInput=.4;
    auto response = [&](int direction) {
        hot(); engine.governorCommand(PilotCommand, direction);
        for (int i=0; i<500; ++i) tick();
        engine.governorCommand(PilotCommand, 0);
        for (int i=0; i<1000; ++i) tick();
        return std::pair<double,double>{engine.getN1PCT(), engine.getEngTorque()};
    };
    const auto lower=response(-1), base=response(0), higher=response(1);
    check(lower.first<base.first && base.first<higher.first);
    check(lower.second<base.second && base.second<higher.second);
    hot(); engine.governorCommand(PilotCommand, 1); tick();
    engine.initHot(); tick(); check(near(engine.getGovernorReference(), 98));
    engine.governorCommand(PilotCommand, 1);
    damage.plannedComponentFailure("engine_core_failure"); tick();
    check(damage.componentState().engineOut() && near(engine.getGovernorReference(), 98));
    std::cout << "PASS: governor timing/bounds/ownership/packets and mocked actual-engine integration\n";
}

void damagePolicyIntegrationTests() {
    EFMData data;
    // Cold sea-level fixture isolates N1 wear from increased shaft-load heat.
    // A separate warm/high-load test below retains thermal consequences.
    data.setAtmosphere(0,233.15,340,1.225,101325);
    FlightControls controls; controls.CollectiveInput=1;
    ElectricSystem electric; electric.initHot();
    AH6LDamage damage; damage.init();
    TurboshaftEngine engine(data,controls,electric);
    engine.attachDamage(damage); engine.initHot();
    // Fixed low N2 requests maximum governed N1. This is an engine-header test,
    // not a promise of hover performance or a coupled flight/drivetrain test.
    for (int i=0; i<60000; ++i) {
        data.update(.01); engine.update(.01,true,90);
        damage.updateRotorOverspeed(.01,100);
    }
    check(near(engine.getN1PCT(),106));
    check(damage.engineAbuseState().speedWear==0);
    check(damage.engineAbuseState().thermalWear==0);
    check(damage.componentState().powerScale()==1);
    check(!damage.componentState().driveDisconnected());
    for (int i=0; i<6500; ++i) damage.updateRotorOverspeed(.01,116);
    check(near(damage.rotorOverspeedState().wear,.02));
    check(damage.isRepairNeeded() && !damage.componentState().driveDisconnected());
    check(damage.componentState().powerScale()==1); // Fatigue index is not an engine power multiplier.
    for (int i=0; i<49; ++i) damage.updateRotorOverspeed(.01,120);
    check(!damage.componentState().driveDisconnected());
    damage.updateRotorOverspeed(.01,120);
    check(damage.rotorOverspeedState().failed() && damage.componentState().driveDisconnected());
    check(!damage.componentState().engineOut() && damage.componentState().powerScale()==1);
    const auto free=ComponentFailures::driveStep(true,50,49,1000,-100,150,353,.01);
    check(!free.engaged && free.transmittedTorque==0 && free.rotorSpeed>0);
    damage.onRepair();
    check(damage.rotorOverspeedState().wear==0 && !damage.isRepairNeeded());
    damage.setImmortal(true);
    for (int i=0; i<100; ++i) damage.updateRotorOverspeed(.01,120);
    check(!damage.componentState().driveDisconnected() && damage.rotorOverspeedState().wear==0);
    damage.setImmortal(false);
    damage.plannedComponentFailure("main_drive_disconnect");
    check(damage.componentState().driveDisconnected());
    damage.init(); check(!damage.componentState().driveDisconnected());
    damage.onAirframeDamage(11,.5); check(near(damage.componentState().powerScale(),.5));
    damage.init(); damage.updateEngineAbuse(2,20,950,true,false);
    check(damage.engineAbuseState().thermalWear>0 && damage.componentState().powerScale()<1);
    std::cout << "PASS: actual-engine 10-minute maximum-N1 demand, independent rotor failure/repair/protection and retained other damage causes\n";
}

void engineCalibrationTests() {
    using namespace EngineCalibration;
    check(near(fuelFlow(64,0,101325,15),78));
    check(near(fuelFlow(75,0,101325,15),105));
    check(near(fuelFlow(100,59,101325,15),267.25));
    check(fuelFlow(100,80,101325,15)>fuelFlow(100,63,101325,15));
    check(fuelFlow(100,40,70000,15)<fuelFlow(100,40,101325,15));
    check(fuelFlow(100,-1,101325,15)==0);
    check(fuelFlow(100,10,std::numeric_limits<double>::infinity(),15)==0);
    for (double dt:{.001,.006,.02,.1}) {
        TorqueExposure exposure;
        for(int i=0;i<static_cast<int>(29/dt);++i)exposure.update(dt,63);
        check(!exposure.expired() && exposure.aboveThirtySecond==0);
        for(int i=0;i<static_cast<int>(2/dt)+1;++i)exposure.update(dt,60);
        check(exposure.expired());
        exposure.update(dt,59);check(!exposure.expired());
        for(int i=0;i<static_cast<int>(9/dt);++i)exposure.update(dt,80);
        check(!exposure.expired());
        for(int i=0;i<static_cast<int>(2/dt)+1;++i)exposure.update(dt,64);
        check(exposure.expired());
        exposure.update(dt,63);check(!exposure.expired() && exposure.aboveContinuous>10);
        exposure.reset();check(exposure.aboveContinuous==0 && !exposure.expired());
    }
    EFMData data;data.setAtmosphere(0,288.15,340,1.225,101325);
    FlightControls controls;controls.CollectiveInput=1;
    ElectricSystem electric;electric.initHot();
    AH6LDamage damage;damage.init();
    TurboshaftEngine engine(data,controls,electric);engine.attachDamage(damage);engine.initHot();
    for(int i=0;i<1000;++i){data.update(.01);engine.update(.01,true,90);}
    check(near(engine.getN1PCT(),106));
    check(engine.getTorquePSI()>63 && engine.getTorquePSI()<=80+1e-9);
    check(near(engine.getFuelFlowLbHr(),fuelFlow(engine.getN1PCT(),engine.getTorquePSI(),101325,15)));
    const double peak=engine.getTorquePSI();
    // Engine loss stops combustion torque immediately, not rotating inertia.
    engine.update(.01,false,90);
    check(engine.getN1PCT()>100 && engine.getTorquePSI()==0 && engine.getEngTorque()==0 && engine.getFuelFlow()==0);
    engine.initHot();engine.throttleInput=-1;engine.update(.01,true,100);
    check(engine.getN1PCT()>70 && engine.getEngTorque()==0 && engine.getFuelFlow()==0);
    engine.initHot();damage.init();
    for(int i=0;i<36000;++i){data.update(.01);engine.update(.01,true,90);}
    check(damage.engineAbuseState().thermalWear>0 && damage.engineAbuseState().speedWear==0);
    check(damage.componentState().powerScale()<1);
    damage.init();engine.initHot();data.setAtmosphere(3000,313.15,340,.9,70000);
    for(int i=0;i<1000;++i){data.update(.01);engine.update(.01,true,90);}
    check(engine.getTorquePSI()<peak && std::isfinite(engine.getTOT()));
    std::cout << "PASS: provisional power/fuel schedule, torque bands, warm high-load thermal wear, atmospheric derate and zero unfuelled shaft power\n";
}

void oilPressureTests() {
    using namespace EngineOilWarning;
    check(minimumPsi(64)==50 && minimumPsi(78.99)==50 && minimumPsi(79)==90 && minimumPsi(94)==115);
    check(near(minimumPsi(86.5),102.5));
    for(double dt:{.001,.006,.01,.02,.1}) {
        State state;
        for(double t=0;t<3-1e-9;t+=dt)state.update(dt,90,110,true);
        check(state.valid&&state.qualified&&!state.low);
        for(double t=0;t<.3-1e-9;t+=dt)state.update(dt,90,20,true);
        check(!state.low); // short excursion does not latch
        for(double t=0;t<.3-1e-9;t+=dt)state.update(dt,90,20,true);
        check(state.low);
        state.update(dt,90,minimumPsi(90)-1,true);check(state.low);
        state.update(dt,90,minimumPsi(90),true);check(!state.low);
        state.update(dt,0,0,false);check(!state.qualified&&!state.low);
        for(double t=0;t<1.5-1e-9;t+=dt)state.update(dt,64,0,true);
        check(!state.qualified&&!state.low);
        state.update(dt,64,std::numeric_limits<double>::quiet_NaN(),true);
        check(!state.valid&&!state.low);
        state.reset();check(state.valid&&!state.qualified&&!state.low);
    }
    EFMData data;data.setAtmosphere(0,288.15,340,1.225,101325);
    FlightControls controls;controls.CollectiveInput=.4;
    ElectricSystem electric;electric.initHot();
    AH6LDamage damage;damage.init();TurboshaftEngine engine(data,controls,electric);
    engine.attachDamage(damage);engine.initHot();
    G_Params.cautionLight[CL_XmsnPress]=false;
    for(int i=0;i<500;++i){data.update(.01);engine.update(.01,true,100);}
    check(parameters["ENG_OIL_VALID"]==1&&parameters["ENG_OIL_QUALIFIED"]==1&&parameters["ENG_OIL_LOW"]==0);
    check(near(parameters["ENG_OIL_PRESSURE_PSI"],engine.getOilPress_Pa()/Convert::PsiToPascal));
    damage.plannedComponentFailure("engine_oil_leak");
    bool warned=false;
    for(int i=0;i<40000&&!damage.componentState().engineOut();++i) {
        data.update(.01);engine.update(.01,true,100);
        if(parameters["ENG_OIL_LOW"]==1&&!warned) {
            warned=true;check(parameters["ENG_OIL_PRESSURE_PSI"]>15);
            check(damage.componentState().oilFraction()>.25&&!damage.componentState().engineOut());
        }
        check(!G_Params.cautionLight[CL_XmsnPress]);
    }
    check(warned&&damage.componentState().engineOut());
    data.update(.01);engine.update(.01,true,100);
    check(parameters["ENG_OIL_QUALIFIED"]==0&&parameters["ENG_OIL_LOW"]==0);
    engine.initCold();check(parameters["ENG_OIL_PRESSURE_PSI"]==0&&parameters["ENG_OIL_LOW"]==0);
    std::cout << "PASS: engine-oil limits/qualification/debounce/recovery, actual leak warning before starvation and XMSN separation\n";
}
