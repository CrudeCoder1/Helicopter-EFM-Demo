// SPDX-License-Identifier: GPL-3.0-only
// Actual engine/electrical headers with cockpit calls mocked; no DCS DLL loading.
// Matches the active FM engine-time and component-damage compile policy.
#define R13_ENGINE_TIME 1
#define R13_DENSITY 1
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "FlightModel/stdafx.h"
#include <map>
#include <string>
#include <cstring>
#include <limits>
#include <stdexcept>

namespace {
std::map<std::string, double> parameters;
std::map<int, float> drawings;
void* param(const char* name) { return &parameters[name]; }
void number(void* handle, double value) { *static_cast<double*>(handle) = value; }
bool readNumber(const void* handle, double& value, bool) { value = *static_cast<const double*>(handle); return true; }
void text(void*, const char*) {}
bool readText(const void*, char* buffer, unsigned size) { if (size) buffer[0]=0; return true; }
int compare(void* a, void* b) { return a==b ? 0 : 1; }
void dispatch(int, int, double) {}
void setDraw(int arg, float value) { drawings[arg]=value; }
float getDraw(int arg) { return drawings[arg]; }
HMODULE mockModule(const char*) { return reinterpret_cast<HMODULE>(1); }
FARPROC mockProc(HMODULE, const char* name) {
#define MOCK(symbol, function) if (std::strcmp(name, symbol)==0) return reinterpret_cast<FARPROC>(&function)
    MOCK("ed_cockpit_get_parameter_handle", param);
    MOCK("ed_cockpit_update_parameter_with_number", number);
    MOCK("ed_cockpit_parameter_value_to_number", readNumber);
    MOCK("ed_cockpit_update_parameter_with_string", text);
    MOCK("ed_cockpit_parameter_value_to_string", readText);
    MOCK("ed_cockpit_compare_parameters", compare);
    MOCK("ed_cockpit_dispatch_action_to_device", dispatch);
    MOCK("ed_cockpit_set_draw_argument", setDraw);
    MOCK("ed_cockpit_get_draw_argument", getDraw);
    MOCK("ed_cockpit_set_external_draw_argument", setDraw);
    MOCK("ed_cockpit_get_external_draw_argument", getDraw);
#undef MOCK
    throw std::runtime_error("Unexpected cockpit API in governor test");
}
}
#define GetModuleHandleA mockModule
#define GetProcAddress mockProc
#include "FlightModel/Systems/Engine.h"
#undef GetModuleHandleA
#undef GetProcAddress
EFM_Globals G_Params;

#undef near // Windows legacy memory-model macro; numerical helper below.
static void check(bool ok) { if (!ok) throw std::runtime_error("Governor engine integration failed"); }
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
