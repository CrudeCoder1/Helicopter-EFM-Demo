// SPDX-License-Identifier: GPL-3.0-only
// Compile actual FM callbacks/aero in the numerical executable. Only cockpit
// calls are mocked; no proprietary DLL, simulator or installed module is used.
#define FM_EXPORTS 1
#define AH6L_SKID_TEST_COMMANDS 1
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#define R13_ENGINE_TIME 1
#define R13_FRICTION 1
#define R13_TAIL_POWER 1
#define R13_FLAP 0
#define R13_DENSITY 1
#include "mock_cockpit.h"
#include <limits>
#define GetModuleHandleA MockCockpit::module
#define GetProcAddress MockCockpit::proc
#include "../Source/FlightModel/AH6.cpp"
#include "../Source/FlightModel/FlightModel/Aero.cpp"
#include "../Source/FlightModel/FlightModel/BladeLoadingDiagnostics.cpp"
#include "../Source/FlightModel/FlightModel/YawDiagnostics.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalAero.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalEmpennage.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalSubsteps.cpp"
#undef GetModuleHandleA
#undef GetProcAddress

namespace {
void requireDamage(bool ok, const char* why) {
    if (!ok) { std::cerr << "Damage integration failure: " << why << '\n'; throw std::runtime_error(why); }
}
struct AircraftFixture {
    AircraftFixture() {
        createHeli();
        EFMdata->setAtmosphere(0, 288.15, 340, 1.225, 101325);
        EFMdata->setMassState(1400, 0, 0, 0, 458, 1008, 1242);
        ed_fm_hot_start(); EFMdata->update(.01);
    }
    ~AircraftFixture() { releaseHeli(); }
};
void brakeSteps(int count) {
    EFMdata->deltaTime = .01;
    for (int i = 0; i < count; ++i) Aero->RotorDegreeOfFreedom(0);
}
struct DamageFrame {
    std::vector<ForceComponent> forces;
    double thrust=0, torque=0, pureTorque=0, trThrust=0, trLoad=0;
};
DamageFrame componentFrame(int cell=-1, double health=0, bool repair=false, bool protect=false) {
    AircraftFixture fixture;
    EFMdata->time=.5; EFMdata->deltaTime=.001;
    Aero->setBodyStates(0,0,0,30,-1,3,0,0,0,0,0,0,0,0,0,0,0,0);
    flightControls->CollectiveInput=.4;
    ed_fm_set_immortal(protect);
    if(cell>=0) ed_fm_on_damage(cell,health);
    if(repair) ed_fm_repair();
    Aero->aeroForces.clear(); Aero->aeroMoments.clear();
    Aero->updateExperimental(0);
    requireDamage(MockCockpit::parameters["FULL_PACKAGE_VALID"] == 1, "Damaged coupled tail solve stays valid");
    for(const auto& f:Aero->aeroForces)
        requireDamage(std::isfinite(f.dir.x)&&std::isfinite(f.dir.y)&&std::isfinite(f.dir.z), "No invalid damaged applied forces");
    return {Aero->aeroForces, MockCockpit::parameters["DBG_MR_THRUST_LB"], MockCockpit::parameters["DBG_MR_TORQUE"],
        MockCockpit::parameters["DBG_MR_PURE_AERO_TORQUE"], MockCockpit::parameters["DBG_TR_WAKE_THRUST"],
        MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]};
}
double forceDifference(const DamageFrame& a,const DamageFrame& b,std::size_t first,std::size_t count) {
    requireDamage(a.forces.size()==b.forces.size()&&first+count<=a.forces.size(), "Preserve applied-force recorder slots");
    double difference=0;
    for(std::size_t i=first;i<first+count;++i) {
        const auto x=a.forces[i].dir,y=b.forces[i].dir;
        difference+=std::abs(x.x-y.x)+std::abs(x.y-y.y)+std::abs(x.z-y.z);
    }
    return difference;
}
bool zeroForces(const DamageFrame& f,std::size_t first,std::size_t count) {
    for(std::size_t i=first;i<first+count;++i)
        if(f.forces[i].dir.x!=0||f.forces[i].dir.y!=0||f.forces[i].dir.z!=0)return false;
    return true;
}
double consumeFuelMass() {
    double total=0,mass=0,x=0,y=0,z=0,ix=0,iy=0,iz=0;
    while(ed_fm_change_mass(mass,x,y,z,ix,iy,iz))total+=mass;
    return total;
}
void fuelFunctionalIntegrationTests() {
    const auto command=[](device_commands c,float value) { Fuel->setCommand(static_cast<int>(c),value); };
    const auto close=[](double a,double b){return std::abs(a-b)<1e-9;};
    const double nan=std::numeric_limits<double>::quiet_NaN();
    {
        FuelTank tank(1);tank.addFuel(.25);
        requireDamage(close(tank.decFuel(1),.75)&&tank.currentFuel==0,"Tank decrement returns only the unmet burn");
        tank.addFuel(-1);tank.addFuel(nan);tank.decFuel(-1);
        requireDamage(tank.currentFuel==0,"Invalid tank changes cannot manufacture fuel");
    }
    for(double dt:{.006,.02,.1,1.}) {
        AircraftFixture fixture;
        ed_fm_set_external_fuel(2,10,0,0,0);ed_fm_set_internal_fuel(100);Fuel->fuelMassDelta.clear();
        requireDamage(Fuel->getExternalFuel()==10,"Internal refuelling preserves independent auxiliary fuel");
        Fuel->prepareFeed(28);requireDamage(Fuel->isFuelFlow,"Hot start enables healthy feed");
        for(int gate=0;gate<4;++gate) {
            command(device_commands::FuelPumpSw,gate==0?0.f:1.f);
            command(device_commands::FuelShutoffSw,gate==1?1.f:0.f);
            Fuel->setThrottle(gate==2?-1.f:0.f);Fuel->prepareFeed(gate==3?17.9:28);
            Fuel->update(360,dt);
            requireDamage(!Fuel->isFuelFlow&&Fuel->getInternalFuel()==100&&consumeFuelMass()==0,"Pump/DC/shutoff/cutoff blocks delivery and burn");
        }
        Fuel->prepareFeed(18);Fuel->update(360,dt);
        requireDamage(Fuel->isFuelFlow&&close(Fuel->getInternalFuel(),100-.1*dt)&&close(consumeFuelMass(),-.1*dt),"Healthy feed burns actual commanded mass");
        command(device_commands::AuxHandle,-1);const double main=Fuel->getInternalFuel();Fuel->update(0,dt);
        requireDamage(Fuel->getExternalFuel()==10&&Fuel->getInternalFuel()==main&&consumeFuelMass()==0,"FWD does not transfer the aft tank");
        command(device_commands::AuxHandle,1);Fuel->update(0,dt);
        requireDamage(close(Fuel->getExternalFuel(),10-197./3600*dt)&&consumeFuelMass()==0,"AFT transfer conserves total fuel mass");
        ed_fm_set_external_fuel(2,.00001,0,0,0);Fuel->fuelMassDelta.clear();const double before=Fuel->getInternalFuel();
        Fuel->update(0,dt);
        requireDamage(Fuel->getExternalFuel()==0&&close(Fuel->getInternalFuel(),before+.00001)&&consumeFuelMass()==0,"Last partial auxiliary quantity transfers completely");
        command(device_commands::AuxHandle,0);ed_fm_set_internal_fuel(.00001);Fuel->update(3600,dt);
        requireDamage(Fuel->getInternalFuel()==0&&!Fuel->isFuelFlow&&close(consumeFuelMass(),-.00001),"Final burn and mass loss cannot exceed remaining fuel");
        Fuel->update(3600,dt);requireDamage(consumeFuelMass()==0,"Empty tank cannot report fictitious fuel mass loss");
    }
    {
        AircraftFixture fixture;
        const double capacity=401/Convert::kg_to_lb;
        ed_fm_set_internal_fuel(capacity);ed_fm_set_external_fuel(2,1,0,0,0);Fuel->fuelMassDelta.clear();
        command(device_commands::AuxHandle,1);Fuel->update(0,1);
        requireDamage(Fuel->getInternalFuel()==capacity&&close(consumeFuelMass(),-197./3600),"Healthy full-main transfer venting removes actual overboard mass");
        ed_fm_unlimited_fuel(true);command(device_commands::AuxHandle,0);command(device_commands::FuelPumpSw,0);
        Fuel->prepareFeed(28);Fuel->update(3600,1);
        requireDamage(!Fuel->isFuelFlow&&Fuel->getInternalFuel()==capacity&&consumeFuelMass()==0,"Unlimited quantity does not bypass delivery controls");
        for(double invalid:{-1.,nan,std::numeric_limits<double>::infinity()}) {
            ed_fm_set_internal_fuel(invalid);ed_fm_set_external_fuel(2,invalid,0,0,0);Fuel->refuelAdd(invalid);
            command(device_commands::FuelPumpSw,static_cast<float>(invalid));
        }
        requireDamage(Fuel->getInternalFuel()==capacity&&!Fuel->isFuelFlow,"Invalid quantities/commands leave valid fuel state intact");
        // Public packed cockpit path and engine advance: no previous-frame feed.
        ed_fm_unlimited_fuel(false);command(device_commands::FuelPumpSw,1);
        ed_fm_set_command(static_cast<int>(device_commands::FuelPumpSw),static_cast<float>(FUEL_SYSTEM_DEVICE)+2.f/8);
        ed_fm_simulate(.01);
        requireDamage(!Fuel->isFuelFlow&&Engine->getEngTorque()==0&&Engine->getFuelFlow()==0,"Packed pump-off takes effect before engine advance");
    }
    for(int reset=0;reset<3;++reset) {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,10,0,0,0);
        Limits->update(31,*EFMdata,50,80,59,106,700,100);
        requireDamage(MockCockpit::parameters["LIM_TORQUE_30SEC"]==1&&MockCockpit::parameters["LIM_TORQUE_10SEC"]==1,"Higher band consumes both consecutive allowances");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else ed_fm_hot_start_in_air();
        requireDamage(MockCockpit::parameters["LIM_TORQUE_MAX"]==0&&MockCockpit::parameters["LIM_TORQUE_30SEC"]==0&&MockCockpit::parameters["LIM_TORQUE_10SEC"]==0,"Mission initialization clears exposure and published torque flags");
        Fuel->prepareFeed(reset==0?0:28);
        requireDamage(Fuel->isFuelFlow==(reset!=0),"Cold/hot/airborne feed lifecycle is deterministic");
        double mass=nan,x=nan,y=nan,z=nan,ix=nan,iy=nan,iz=nan;
        double total=0;while(ed_fm_change_mass(mass,x,y,z,ix,iy,iz)) {
            requireDamage(x==0&&y==0&&z==0&&ix==0&&iy==0&&iz==0,"Mass callback initializes aggregate position/inertia outputs");total+=mass;
        }
        requireDamage(close(total,110),"Initialization queues fuel once, not prior transaction history");
        Limits->update(1,*EFMdata,50,81,59,106,700,100);
        requireDamage(MockCockpit::parameters["LIM_TORQUE_MAX"]==1&&MockCockpit::parameters["LIM_TORQUE_5MIN"]==0,"Maximum warning is immediate and retired channel remains zero");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,1,0,0,0);Fuel->fuelMassDelta.clear();
        const auto packet=[](float value) {
            ed_fm_set_command(static_cast<int>(device_commands::AuxHandle),static_cast<float>(FUEL_SYSTEM_DEVICE)+(value+2)/8);
            Fuel->update(0,1);
        };
        packet(-1);
        requireDamage(Fuel->getInternalFuel()==100&&Fuel->getExternalFuel()==1,"Packed physically FWD (-1) cannot drain AFT");
        packet(1);
        const double main=Fuel->getInternalFuel(),aft=Fuel->getExternalFuel();
        requireDamage(close(main,100+197./3600)&&close(aft,1-197./3600)&&consumeFuelMass()==0,"Packed physically AFT (+1) transfers at the unchanged rate with no mass loss");
        packet(0);
        requireDamage(Fuel->getInternalFuel()==main&&Fuel->getExternalFuel()==aft,"Packed OFF stops transfer without a second sign inversion");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_cold_start();Fuel->fuelMassDelta.clear();
        Electrics->setPowerSw(1);Electrics->setStarterButton(1);Engine->throttleInput=-1;
        const auto step=[]() {
            EFMdata->update(.01);Electrics->update(.01,Engine->getN1RPM());
            Fuel->prepareFeed(Electrics->getDCBusVoltage());
            Engine->update(.01,Fuel->isFuelFlow,100);Fuel->update(Engine->getFuelFlow(),.01);
        };
        for(int i=0;i<2000;++i)step();
        requireDamage(Engine->getN1PCT()>12&&Engine->getN1PCT()<20&&Engine->getEngTorque()==0&&consumeFuelMass()==0,"Electrical motoring with cutoff/pump off cannot produce combustion torque or burn");
        Engine->throttleInput=0;Fuel->setThrottle(0);
        for(int i=0;i<200;++i)step();
        requireDamage(Engine->getN1PCT()<20&&Engine->getFuelFlow()==0,"Fuel admission alone cannot start with the pump off");
        command(device_commands::FuelPumpSw,1);
        for(int i=0;i<3000;++i)step();
        Electrics->setStarterButton(0);for(int i=0;i<100;++i)step();
        requireDamage(Engine->getN1PCT()>=58&&Engine->getFuelFlow()>0&&Fuel->getInternalFuel()<100,"Valid motoring then pump/feed reaches self-sustaining running state");
        requireDamage(close(consumeFuelMass(),Fuel->getInternalFuel()-100),"Cold-start fuel use matches reported actual mass loss");
        command(device_commands::FuelShutoffSw,1);step();
        requireDamage(Engine->getN1PCT()>58&&Engine->getEngTorque()==0&&Engine->getFuelFlow()==0,"Shutoff kills combustion without instantly stopping the spool");
        // Restart hot for an independent same-frame DC-loss check.
        ed_fm_hot_start();Fuel->fuelMassDelta.clear();Electrics->setPowerSw(0);
        ed_fm_simulate(.01);
        requireDamage(!Fuel->isFuelFlow&&Engine->getEngTorque()==0,"Electrical feed loss reaches engine in the current public simulation step");
    }
    std::cout << "PASS: actual fuel feed controls, AFT routing/residual/venting, mass conservation, invalid inputs, lifecycle and packed pump ordering\n";
}
void fuelLeakIntegrationTests() {
    for(int cell:{61,62}) for(double integrity:{.8,.5,0.0}) for(double dt:{.006,.02,.1}) {
        AircraftFixture fixture;
        ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,80,0,0,0);Fuel->fuelMassDelta.clear();
        ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,1);
        const int steps=static_cast<int>(6/dt+.5);
        for(int i=0;i<steps;++i) {EFMdata->update(dt);Fuel->update(360,dt);}
        const auto& p=MockCockpit::parameters;
        const double mainLost=p.at("AH6L_FUEL_MAIN_LOST_KG"),aftLost=p.at("AH6L_FUEL_AFT_LOST_KG");
        requireDamage(p.at("AH6L_FUEL_SCHEMA")==1&&p.at("AH6L_FUEL_SNAPSHOT_VALID")==1
                      &&p.at("AH6L_FUEL_SEQ")>0&&p.at("AH6L_FUEL_DT_S")==dt,
                      "Actual fuel update publishes a coherent independently versioned transaction");
        requireDamage(std::abs(Fuel->getInternalFuel()+mainLost-(100-.1*steps*dt))<1e-8
                      &&std::abs(Fuel->getExternalFuel()+aftLost-80)<1e-8,
                      "Tank quantities conserve actual burn plus separately counted leakage");
        requireDamage((cell==61?mainLost:aftLost)>0&&(cell==61?aftLost:mainLost)==0,
                      "Main/aft damage drains only the loaded hit tank, not another tank");
        requireDamage(std::abs(consumeFuelMass()+mainLost+aftLost+.1*steps*dt)<1e-8&&consumeFuelMass()==0,
                      "Public mass callback reports actual burn plus leakage exactly once");
        requireDamage(p.at("AH6L_FUEL_MAIN_KG")==ed_fm_get_internal_fuel()
                      &&p.at("AH6L_FUEL_AFT_KG")==ed_fm_get_external_fuel()
                      &&p.at(cell==61?"AH6L_FUEL_MAIN_LEAK_KG_S":"AH6L_FUEL_AFT_LEAK_KG_S")>0,
                      "Published quantities/rates follow real FM tanks, not health-only synthetic readings");
        const double before=Fuel->getInternalFuel()+Fuel->getExternalFuel();
        for(bool unlimited:{false,true}) {
            ed_fm_set_immortal(!unlimited);ed_fm_unlimited_fuel(unlimited);Fuel->update(0,1);
            requireDamage(Fuel->getInternalFuel()+Fuel->getExternalFuel()==before
                          &&p.at("AH6L_FUEL_MAIN_LEAK_KG_S")==0&&p.at("AH6L_FUEL_AFT_LEAK_KG_S")==0
                          &&p.at("AH6L_FUEL_UNLIMITED")== (unlimited?1.0:0.0)&&p.at("AH6L_FUEL_PROTECTED")== (unlimited?0.0:1.0),
                          "Existing immortal/unlimited policies block actual leakage and expose zero rates");
        }
        ed_fm_unlimited_fuel(false);ed_fm_set_immortal(false);
        requireDamage(p.at("AH6L_FUEL_MAIN_LOST_KG")==mainLost&&p.at("AH6L_FUEL_AFT_LOST_KG")==aftLost,
                      "Protection does not erase prior measured fuel loss");
        ed_fm_repair();Fuel->update(0,1);
        requireDamage(Fuel->getInternalFuel()+Fuel->getExternalFuel()==before
                      &&p.at("AH6L_FUEL_MAIN_LEVEL")==0&&p.at("AH6L_FUEL_AFT_LEVEL")==0
                      &&p.at("AH6L_FUEL_MAIN_LOST_KG")==mainLost&&p.at("AH6L_FUEL_AFT_LOST_KG")==aftLost,
                      "Repair stops holes without refuelling or rewriting lifetime leak history");
    }
    {
        AircraftFixture fixture;
        ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,0,0,0,0);Fuel->fuelMassDelta.clear();
        ed_fm_on_damage(62,0);Fuel->update(0,10);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_AFT_LEVEL"]==3
                      &&MockCockpit::parameters["AH6L_FUEL_AFT_LEAK_KG_S"]==0
                      &&MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"]==0
                      &&Fuel->getInternalFuel()==100&&consumeFuelMass()==0,
                      "Destroyed empty auxiliary tank has damage but no fuel to leak");
        ed_fm_set_external_fuel(2,10,0,0,0);Fuel->update(0,1);
        const double lost=MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"];
        requireDamage(lost>0&&Fuel->getExternalFuel()<10,"Adding fuel to an unrepaired damaged tank resumes actual leakage");
        Fuel->fuelMassDelta.clear();const double before=Fuel->getExternalFuel();
        for(double invalid:{0.,-.1,3601.,std::numeric_limits<double>::quiet_NaN()}) {
            Fuel->update(0,invalid);
            requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0&&Fuel->getExternalFuel()==before,
                          "Invalid fuel steps publish unavailable telemetry, never replay a valid leaking snapshot");
        }
        Fuel->update(std::numeric_limits<double>::infinity(),1);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0&&Fuel->fuelMassDelta.empty(),
                      "Invalid flow cannot remove mass or leave a valid stale observation");
    }
    {
        AircraftFixture fixture;
        const double capacity=401/Convert::kg_to_lb,transfer=197.0/3600;
        ed_fm_set_internal_fuel(capacity);ed_fm_set_external_fuel(2,50,0,0,0);Fuel->fuelMassDelta.clear();
        Fuel->setCommand(static_cast<int>(device_commands::AuxHandle),1);
        ed_fm_on_damage(61,.5);ed_fm_on_damage(62,.5);EFMdata->update(1);Fuel->update(360,1);
        const double mainLost=MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"],aftLost=MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"];
        requireDamage(mainLost>0&&aftLost>0&&std::abs(Fuel->getInternalFuel()+mainLost-(capacity-.1))<1e-9
                      &&std::abs(Fuel->getExternalFuel()+aftLost-(50-transfer))<1e-9,
                      "Simultaneous tank leaks exclude transfer and full-main venting from per-tank leak histories");
        requireDamage(std::abs(consumeFuelMass()+mainLost+aftLost+.1+transfer)<1e-9,
                      "Mass queue still includes actual transfer venting and burn once, separately from observed leakage");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_on_damage(61,.5);
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==1
                      &&MockCockpit::parameters["AH6L_FUEL_TIME_S"]==EFMdata->time
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]>0,
                      "Public simulate callback advances real tank drain and publishes its current-step observation");
    }
    for(int reset=0;reset<3;++reset) {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_on_damage(61,0);Fuel->update(0,1);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]>0,"Start with actual recorded fuel leakage");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else ed_fm_hot_start_in_air();
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]==0,"Aircraft start clears fuel observation history, awaits first valid step");
        Fuel->update(0,.01);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==1
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LEVEL"]==0,"Start reset clears damage before next published fuel step");
    }
    std::cout << "PASS: actual tank leaks/quantities/rates/cumulative loss, burn/mass conservation, empty aux, protection, repair and invalid-step telemetry\n";
}
void groundFrame(double height,double vertical,double dt=.01) {
    ed_fm_set_surface(0,0,0,0,1,0);
    ed_fm_set_current_state(0,0,0,0,vertical,0,0,height,0,0,0,0,0,0,0,0,0,0,1);
    Aero->aeroForces.clear();Aero->aeroMoments.clear();
    ed_fm_simulate(dt);
}
DamageFrame observedContactFrame(bool validPoint) {
    AircraftFixture fixture;
    ed_fm_set_current_state_body_axis(0,0,0,20,0,0,5,0,0,0,0,0,0,0,0,0,0,0,0,0);
    ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.8;contact.wheel_speed_X=42;
    contact.acting_force[0]=-1000;contact.acting_force[1]=10000;
    contact.acting_force_point[0]=validPoint?1:std::numeric_limits<double>::quiet_NaN();
    contact.acting_force_point[1]=-1;contact.acting_force_point[2]=1;
    ed_fm_suspension_feedback(0,&contact);
    ed_fm_set_surface(0,0,12345,0,1,0);
    ed_fm_set_current_state(0,0,0,20,0,0,0,1.6,0,0,0,0,0,0,0,0,0,0,1);
    Aero->aeroForces.clear();Aero->aeroMoments.clear();ed_fm_simulate(.01);
    requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_ACCEPTED"]==1,
                  "Observer point metadata never rejects valid forces or becomes a damage input");
    requireDamage(MockCockpit::parameters["AH6L_GC_SCHEMA"]==1&&MockCockpit::parameters["AH6L_GC_SEQ"]==1
                  &&MockCockpit::parameters["AH6L_GC_QUALIFIED"]==0&&MockCockpit::parameters["AH6L_GC_SOURCE_MASK"]==7,
                  "Actual callbacks publish a complete yet unqualified observer transaction");
    requireDamage(MockCockpit::parameters["AH6L_GC_C0_RAW_FX"]==-1000&&MockCockpit::parameters["AH6L_GC_C0_RAW_WHEEL_SPEED"]==42
                  &&MockCockpit::parameters["AH6L_GC_SURFACE_TYPE"]==12345&&MockCockpit::parameters["AH6L_GC_BODY_VX"]==20
                  &&MockCockpit::parameters["AH6L_GC_WIND_X"]==5,"Actual callback observer preserves raw vectors/metadata before air-axis conversion");
    requireDamage(MockCockpit::parameters["AH6L_GC_C0_CANDIDATE_VALID"]==(validPoint?1:0)
                  &&MockCockpit::parameters["AH6L_GC_C0_CANDIDATE_WORK_J"]==(validPoint?200:0),
                  "Actual candidate rejects bad point without blocking admitted force or using wind-relative airspeed");
    return {Aero->aeroForces,MockCockpit::parameters["DBG_MR_THRUST_LB"],MockCockpit::parameters["DBG_MR_TORQUE"],
        MockCockpit::parameters["DBG_MR_PURE_AERO_TORQUE"],MockCockpit::parameters["DBG_TR_WAKE_THRUST"],MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]};
}
}

void damageIntegrationTests() {
    fuelFunctionalIntegrationTests();
    fuelLeakIntegrationTests();
    {
        AircraftFixture fixture;
        Electrics->setGeneratorSw(0);Electrics->setStarterButton(1);Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()>25&&Electrics->isStarterEngaged(),"Healthy battery powers starter");
        ed_fm_on_damage(41,.001);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()>25,
                      "Partial battery integrity does not invent voltage sag or a premature failure threshold");
        ed_fm_on_damage(41,0);ed_fm_on_damage(41,.8);Electrics->update(.01,0);
        requireDamage(!Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()==0&&!Electrics->isStarterEngaged()
                      &&MockCockpit::parameters["AC_115_Bus_Voltage"]==0&&MockCockpit::parameters["AC_26_Bus_Voltage"]==0
                      &&MockCockpit::parameters["Radio_Bus_Voltage"]==0,"Full battery failure removes battery-fed buses/starter, echoes cannot heal it");
        requireDamage(damageModel->componentState().engineCoreIntegrity()==1&&damageModel->tailDriveConnected()
                      &&!damageModel->fuelLeakState().active(),"Battery damage is not an engine/tank/tail failure");
        Electrics->setGeneratorSw(1);Electrics->update(.01,.7);
        requireDamage(Electrics->getDCBusVoltage()==28&&MockCockpit::parameters["AC_115_Bus_Voltage"]==115
                      &&MockCockpit::parameters["Radio_Bus_Voltage"]==28,"Running generator independently supplies buses after battery loss");
        Electrics->setPowerSw(-1);MockCockpit::parameters["EXTERNAL_POWER"]=1;Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()==28&&!Electrics->batteryAvailable(),"External power survives independent battery failure");
        MockCockpit::parameters["EXTERNAL_POWER"]=0;Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()==0,"Disconnected external supply is not a battery bypass");
        ed_fm_repair();Electrics->setPowerSw(1);Electrics->setGeneratorSw(0);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()>25,"Explicit repair restores battery availability");
        ed_fm_set_immortal(true);ed_fm_on_damage(41,0);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&damageModel->callbackState().protectedCount==1,"Protection prevents new battery failure");
    }
    {
        AircraftFixture fixture;
        ed_fm_on_damage(65,.8);ed_fm_on_damage(65,.8);ed_fm_on_damage(65,1);
        ed_fm_on_damage(137,0);ed_fm_on_damage(65,std::numeric_limits<double>::quiet_NaN());
        ed_fm_set_immortal(true);ed_fm_on_damage(65,0);ed_fm_set_immortal(false);
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_DCB_SCHEMA"]==1&&MockCockpit::parameters["AH6L_DCB_SEQ"]>0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==6&&MockCockpit::parameters["AH6L_DCB_INVALID"]==2
                      &&MockCockpit::parameters["AH6L_DCB_PROTECTED"]==1&&MockCockpit::parameters["AH6L_DCB_UNCHANGED"]==2
                      &&MockCockpit::parameters["AH6L_DCB_REDUCED"]==1,"Actual callback outcomes reach the independent recorder transaction");
        requireDamage(MockCockpit::parameters["AH6L_DCB_C65_COUNT"]==5&&MockCockpit::parameters["AH6L_DCB_C65_REDUCED"]==1
                      &&MockCockpit::parameters["AH6L_DCB_C65_INTEGRITY"]==.8&&MockCockpit::parameters["AH6L_DMG_HIT_COUNT"]==4,
                      "Per-zone receipts and legacy formatted count have explicit, different meanings");
        damageModel->onAirframeDamage(64,0);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_DCB_C66_INTEGRITY"]==0&&MockCockpit::parameters["AH6L_DCB_C66_COUNT"]==0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==6,"Internal cascade changes health but not incoming callback counts");
        float args[300]{};args[159]=.75f;args[118]=.25f;ed_fm_set_draw_args_v2(args,std::size(args));
        requireDamage(args[159]==0&&args[118]==.25f&&args[117]==1,"Actual draw callback owns only dedicated tail gate, preserves host blade damage");
    }
    for(int reset=0;reset<4;++reset) {
        AircraftFixture fixture;ed_fm_on_damage(41,0);
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else if(reset==2)ed_fm_hot_start_in_air();else ed_fm_repair();
        requireDamage(Electrics->batteryAvailable()&&MockCockpit::parameters["AH6L_DMG_HIT_COUNT"]==0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==0&&MockCockpit::parameters["AH6L_DCB_LAST_CELL"]==-1
                      &&MockCockpit::parameters["AH6L_DCB_C41_INTEGRITY"]==1,"All start/repair paths clear callback evidence and battery damage");
    }
    {
        const auto valid=observedContactFrame(true),invalid=observedContactFrame(false);
        requireDamage(forceDifference(valid,invalid,0,valid.forces.size())==0&&valid.thrust==invalid.thrust
                      &&valid.torque==invalid.torque&&valid.trThrust==invalid.trThrust&&valid.trLoad==invalid.trLoad,
                      "Changing observer-only metadata/validity leaves actual applied forces/torques exactly unchanged");
    }
    for(int reset=0;reset<4;++reset) {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.acting_force[1]=100;contact.integrity_factor=1;
        ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_GC_C0_RECEIVED"]==1,"Actual observer sees callbacks before lifecycle reset");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else if(reset==2)ed_fm_hot_start_in_air();else ed_fm_repair();
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_GC_SEQ"]==1&&MockCockpit::parameters["AH6L_GC_C0_RECEIVED"]==0
                      &&MockCockpit::parameters["AH6L_GC_C0_PEAK_N"]==0&&MockCockpit::parameters["AH6L_GC_C0_AGE"]==-1,
                      "Cold/hot/air/repair reset clears observer evidence without stale replay");
    }
    {
        AircraftFixture fixture;
        Aero->setRotorBrake(1); flightControls->CollectiveInput = .2;
        ed_fm_set_immortal(true); brakeSteps(1000);
        requireDamage(!ed_fm_need_to_be_repaired() && damageModel->elementIntegrity[65] == 1,
                      "Actual rotor DOF must protect brake/strap damage");
        requireDamage(MockCockpit::parameters["DBG_ROTOR_BRAKE_TORQUE"] < 0,
                      "Invulnerability must not remove physical brake torque");
    }
    for (int reset = 0; reset < 3; ++reset) {
        AircraftFixture fixture;
        Aero->setRotorBrake(1); flightControls->CollectiveInput = 0; brakeSteps(325);
        requireDamage(damageModel->elementIntegrity[65] < 1 && damageModel->elementIntegrity[65] > .95,
                      "Reproduce minor brake wear below former repair heuristic");
        Aero->setRotorBrake(0);
        if (reset == 0) ed_fm_repair();
        else if (reset == 1) ed_fm_hot_start();
        else ed_fm_cold_start();
        brakeSteps(1);
        requireDamage(!ed_fm_need_to_be_repaired() && damageModel->elementIntegrity[65] == 1,
                      "Actual repair/hot/cold callbacks must clear minor brake wear");
        requireDamage(damageModel->rotorBrakeState().wear() == 0 && MockCockpit::parameters["ROTOR_BRAKE_WARN"] == 0,
                      "No hidden brake wear/warning after repair/init");
    }
    {
        AircraftFixture fixture;
        ed_fm_on_damage(63, 0);
        requireDamage(ed_fm_get_param(ED_FM_PROPELLER_0_INTEGRITY_FACTOR) == 0, "Actual hub integrity output");
        ed_fm_on_damage(55, 0);
        requireDamage(ed_fm_get_param(ED_FM_PROPELLER_1_INTEGRITY_FACTOR) == 0, "Actual tail integrity output");
        ed_fm_repair();
        ed_fm_on_planned_failure("main_drive_disconnect");
        requireDamage(damageModel->componentState().driveDisconnected() && ed_fm_get_param(ED_FM_PROPELLER_0_INTEGRITY_FACTOR) == 1,
                      "Drive loss must leave physical blade integrity intact");
        for (const char* id : {"engine_core_failure", "engfail"}) {
            ed_fm_repair(); ed_fm_on_planned_failure(id);
            requireDamage(damageModel->componentState().engineOut(), "Actual engine planned failure callback");
        }
        ed_fm_repair(); ed_fm_on_planned_failure("engine_oil_leak");
        requireDamage(damageModel->componentState().engineCompartmentIntegrity() == 0, "Actual oil failure callback");
        ed_fm_repair(); ed_fm_on_planned_failure("rotor");
        requireDamage(damageModel->componentState().driveDisconnected(), "Legacy rotor ID has explicit drive-loss semantics");
    }
    const auto baseline=componentFrame();
    requireDamage(baseline.forces.size()==32, "Five blades, two fuselage, 24 tail panels, one TR");
    const auto fin=componentFrame(57),stab=componentFrame(100),drive=componentFrame(56),tr=componentFrame(79);
    requireDamage(zeroForces(fin,13,6)&&!zeroForces(fin,7,6), "Fin loss removes only fin panels, not stabilizer");
    requireDamage(zeroForces(stab,7,6)&&zeroForces(stab,19,12)&&!zeroForces(stab,13,6), "Stabilizer loss removes its endplates, not fin");
    requireDamage(forceDifference(baseline,fin,7,6)>1e-8, "Fin removal updates surviving coupled-surface loads");
    requireDamage(forceDifference(baseline,stab,13,6)>1e-8, "Stabilizer removal updates surviving fin loads");
    requireDamage(drive.trThrust==0 && drive.trLoad==0 && forceDifference(baseline,drive,31,1)>1e-6, "Tail-drive loss removes powered thrust/load without destroying boom");
    requireDamage(forceDifference(baseline,drive,7,24)==0, "First frame has no invented tail-drive surface destruction");
    requireDamage(tr.trThrust!=baseline.trThrust&&forceDifference(baseline,tr,31,1)>1e-6, "Isolated TR blade loss changes force and induction solve");
    requireDamage(tr.trLoad!=baseline.trLoad, "TR blade loss changes shaft power demand");
    requireDamage(forceDifference(baseline,tr,0,31)==0, "TR blade hit does not destroy MR or tail surfaces");
    const auto boom=componentFrame(55);
    requireDamage(zeroForces(boom,7,25)&&boom.trThrust==0&&boom.trLoad==0, "Whole boom removes all tail forces and shaft load");
    for(int cell:{55,56,57}) for(double integrity:{.5,.3125,0.0}) {
        AircraftFixture fixture;
        ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,1);
        float args[300]{};args[159]=.9f;args[118]=.25f;ed_fm_set_draw_args_v2(args,std::size(args));
        const bool lost=cell==55&&integrity==0;
        requireDamage(args[159]==(lost?1:0)&&damageModel->tailSeparated()==lost&&args[118]==.25f,
                      "Actual damage/draw callbacks synchronize full boom gate, not partial or independent tail hits");
        int events=0;ed_fm_simulation_event event{};
        while(ed_fm_pop_simulation_event(event))++events;
        requireDamage(events==(lost?7:0),"Boom echoes queue exactly one seven-cell separation, fin/drive do not synthesize boom events");
        ed_fm_repair();ed_fm_set_draw_args_v2(args,std::size(args));
        requireDamage(args[159]==0,"Explicit repair restores FM-owned whole-tail visibility without host reset");
    }
    for(int cell:{55,56,57,79,81,100,63,64,65,66}) {
        const auto restored=componentFrame(cell,0,true),protectedFrame=componentFrame(cell,0,false,true);
        requireDamage(forceDifference(baseline,restored,0,32)==0, "Actual repair restores aerodynamic damage inputs");
        requireDamage(forceDifference(baseline,protectedFrame,0,32)==0, "Invulnerability protects component forces");
    }
    const auto tip=componentFrame(66),halfTip=componentFrame(66,.5),root=componentFrame(64);
    requireDamage(tip.thrust!=baseline.thrust&&tip.torque!=baseline.torque&&tip.pureTorque!=baseline.pureTorque,
                  "Tip-only hit changes thrust, shaft load and aerodynamic torque");
    requireDamage(forceDifference(baseline,tip,0,1)>1e-6&&forceDifference(baseline,tip,1,4)==0, "Tip hit changes only its blade in this frame");
    requireDamage(std::abs(tip.thrust-baseline.thrust)>std::abs(halfTip.thrust-baseline.thrust), "Partial tip damage has intermediate loading");
    requireDamage(zeroForces(root,0,1)&&!zeroForces(tip,0,1), "Root loses blade; tip retains attached inner blade");
    {
        AircraftFixture fixture;
        EFMdata->time=.5; EFMdata->deltaTime=.001;
        Aero->setBodyStates(0,0,0,30,-1,3,0,0,0,0,0,0,0,0,0,0,0,0);
        flightControls->CollectiveInput=.4;
        for(int i=0;i<50;++i) {
            Aero->aeroForces.clear(); Aero->aeroMoments.clear(); Aero->updateExperimental(0);
        }
        ed_fm_on_damage(56,0);
        for(int i=0;i<10;++i) {
            Aero->aeroForces.clear(); Aero->aeroMoments.clear(); Aero->updateExperimental(0);
            requireDamage(MockCockpit::parameters["DBG_TR_WAKE_THRUST"]==0&&MockCockpit::parameters["POST_TR_INDUCED_FTPS"]==0
                          &&MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]==0,
                          "No stale powered TR thrust/wake/load after drive disconnect");
        }
    }
    for(bool protect:{false,true}) {
        AircraftFixture fixture;
        ed_fm_set_immortal(protect);
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.1;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*15;
        ed_fm_suspension_feedback(0,&contact);
        ed_fm_simulate(.01);
        requireDamage((damageModel->elementIntegrity[35]==0)==!protect, "Native suspension callback feeds frame skid crash policy");
        requireDamage(damageModel->tailSeparated()==!protect, "Native suspension callback feeds frame boom crash policy");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_CONTACT_MASK"]==1, "Actual fresh impact contact mask published");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_TAIL_INTEGRITY"]==(protect?1:0), "Actual current tail health published");
        if(!protect) {
            int count=0;ed_fm_simulation_event event{};
            while(ed_fm_pop_simulation_event(event))++count;
            requireDamage(count==10, "Crash emits three skid and seven boom cascade events exactly once");
            ed_fm_repair();ed_fm_simulate(.01);
            requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_TAIL_WEAR"]==0,
                          "Actual repair clears crash state without stale feedback replay");
        }
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.8;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*3.8;
        for(int i=0;i<100;++i){ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);}
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_ELASTIC_RATIO"]>.9
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_WEAR"]==0,
                      "Actual callback publishes recoverable elastic loading without requesting repair");
        for(int i=0;i<100;++i)ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_ELASTIC_RATIO"]<1e-6,
                      "Actual unloaded elastic observer returns to zero, no force replay");
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*6;
        for(int i=0;i<100;++i){ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);}
        int event=-1;
        requireDamage(ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==2
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_CONTACT_SET"]>.49
                      &&damageModel->elementIntegrity[35]==1&&!damageModel->popSkidStructureDamage(event),
                      "Actual yielding requests repair but does not detach the skid or queue support removal");
        ed_fm_repair();ed_fm_simulate(.01);
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_CONTACT_SET"]==0,
                      "Actual repair resets recoverable and permanent observer states");
        groundFrame(1.8,-2.7);groundFrame(1.77,0);
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_BODY_SIDE_ENERGY_J"]>0,
                      "Actual modest inferred arrest consumes allowance without skid/boom damage");
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_feedback(0,nullptr);
        ed_fm_suspension_info invalid{};invalid.integrity_factor=1;invalid.struct_compression=.1;
        invalid.acting_force[0]=std::numeric_limits<double>::quiet_NaN();
        ed_fm_suspension_feedback(0,&invalid);ed_fm_simulate(.01);
        requireDamage(!ed_fm_need_to_be_repaired(), "Invalid/missing actual suspension data cannot break aircraft");
        // High forward velocity, without contact feedback, is NOT a crash.
        Aero->setBodyStates(0,0,0,90,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
        ed_fm_simulate(.01);requireDamage(!ed_fm_need_to_be_repaired(), "No airspeed-only structural failure trigger");
    }
    for(double compression:{.8,1.25,-.2,std::numeric_limits<double>::quiet_NaN()}) {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=compression;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*12.1;
        ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);
        requireDamage(damageModel->elementIntegrity[35]==0&&damageModel->elementIntegrity[36]==1,
                      "Actual native callback must not lose a hard force to compression metadata filtering");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_ACCEPTED"]==1&&MockCockpit::parameters["AH6L_IMPACT_REJECTED"]==0,
                      "Actual force accepted and counted independently of unused metadata");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_PEAK_N"]>80000,
                      "Physics-frame contact peak latched for cockpit sampling");
        const double impulse=MockCockpit::parameters["AH6L_IMPACT_LEFT_IMPULSE_NS"];
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_FORCE_N"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_IMPULSE_NS"]==impulse
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_PEAK_N"]>80000,
                      "Latest force clears but peak persists and integral never replays stale force");
    }
    for(bool protect:{false,true}) {
        AircraftFixture fixture;ed_fm_set_immortal(protect);
        groundFrame(1.8,-6);groundFrame(1.77,0);
        requireDamage((damageModel->elementIntegrity[35]==0)==!protect&&(damageModel->elementIntegrity[36]==0)==!protect,
                      "Fresh public world/surface callbacks detect abrupt ground arrest without suspension input");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_BODY_VALID"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_PROTECTED"]==(protect?1:0),
                      "Body impact and runtime protection are observable independently");
        requireDamage(damageModel->elementIntegrity[55]==1,"Moderate body arrest must not invent full boom failure");
        if(!protect) {
            requireDamage(MockCockpit::parameters["AH6L_IMPACT_LAST_CAUSE"]==2,"Inferred-body damage explicitly distinguished from suspension");
            ed_fm_repair();ed_fm_simulate(.01);
            requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==0,
                          "Actual repair clears detector history and latched evidence");
        }
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_feedback(0,nullptr);ed_fm_suspension_info bad{};
        bad.acting_force[0]=std::numeric_limits<double>::quiet_NaN();
        ed_fm_suspension_feedback(0,&bad);ed_fm_suspension_feedback(9,&bad);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_RECEIVED"]==3&&MockCockpit::parameters["AH6L_IMPACT_REJECTED"]==3,
                      "Missing/index/nonfinite callback rejections retained rather than silent");
        groundFrame(1.8,-1.8);groundFrame(1.78,0);
        requireDamage(!ed_fm_need_to_be_repaired(),"Actual gentle ground arrest cannot damage structure");
        groundFrame(20,-14);groundFrame(20,0);
        requireDamage(!ed_fm_need_to_be_repaired(),"Actual airborne speed arrest cannot damage structure");
    }
    std::cout << "PASS: actual FM battery sources/protection/reset, callback accounting, host visual preservation, damaged aero and ground/brake regressions (mock cockpit)\n";
}
