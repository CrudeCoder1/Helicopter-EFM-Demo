// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <array>
#include <cmath>
#include <cstdint>
#include <iterator>

// Public EFM callback accounting ONLY. Not projectile identity, bullet counts,
// host penetration logic or a causal trace of internally generated failures.
namespace DamageCallbacks {
inline constexpr int CellCount=137;
inline constexpr int Cells[]={0,3,10,11,12,35,36,39,41,47,48,49,50,55,56,57,58,61,62,63,
    64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,81,86,90,91,100};
inline constexpr const char* CellNames[]={"FRONT","COCKPIT","MAIN","ENGINE","ENGINE_R","WING_L","WING_R","KEEL_OUT",
    "KEEL_CENTER","Line_STABIL_L","Line_STABIL_R","ELEVATOR_L_OUT","ELEVATOR_R_OUT","TAIL","TAIL_LEFT_SIDE",
    "TAIL_RIGHT_SIDE","TAIL_BOTTOM","FUEL_TANK_F","FUEL_TANK_B","ROTOR","BLADE_1_IN","BLADE_1_CENTER","BLADE_1_OUT",
    "BLADE_2_IN","BLADE_2_CENTER","BLADE_2_OUT","BLADE_3_IN","BLADE_3_CENTER","BLADE_3_OUT",
    "BLADE_4_IN","BLADE_4_CENTER","BLADE_4_OUT","BLADE_5_IN","BLADE_5_CENTER","BLADE_5_OUT",
    "BLADE_6_IN","BLADE_6_OUT","PYLON1","CREW_1","CREW_2","TAIL_TOP"};
inline constexpr const char* GlobalNames[]={
    "SCHEMA","SEQ","SNAPSHOT_VALID","RECEIVED","INVALID","PROTECTED","UNCHANGED","REDUCED",
    "LAST_CELL","LAST_RAW","LAST_RAW_VALID","LAST_BEFORE","LAST_AFTER","LAST_RESULT",
    "LAST_TIME_S","LAST_TIME_VALID","LAST_CLAMPED","BATTERY_AVAILABLE","DC_BUS_V"
};
static_assert(std::size(Cells)==std::size(CellNames));
enum Result {None=0,InvalidCell=1,InvalidIntegrity=2,Protected=3,Unchanged=4,Reduced=5};
struct State {
    std::uint64_t received=0,invalid=0,protectedCount=0,unchanged=0,reduced=0,publication=0;
    std::array<std::uint64_t,CellCount> callbacks{},reductions{};
    int lastCell=-1;
    double lastRaw=0,lastBefore=0,lastAfter=0,lastTime=0;
    bool rawValid=false,timeValid=false,clamped=false;
    Result result=None;
    void reset(){*this=State{};}
    void record(int cell,double raw,double before,double after,bool protect,double now){
        ++received;lastCell=cell;rawValid=std::isfinite(raw);lastRaw=rawValid?raw:0;
        timeValid=std::isfinite(now)&&now>=0;lastTime=timeValid?now:0;
        clamped=rawValid&&(raw<0||raw>1);
        const bool validCell=cell>=0&&cell<CellCount;
        lastBefore=validCell?before:0;lastAfter=validCell?after:0;
        if(validCell)++callbacks[cell];
        if(!validCell){++invalid;result=InvalidCell;}
        else if(!rawValid){++invalid;result=InvalidIntegrity;}
        else if(protect){++protectedCount;result=Protected;}
        else if(after<before){++reduced;++reductions[cell];result=Reduced;}
        else {++unchanged;result=Unchanged;}
    }
    std::array<double,19> snapshot(bool batteryAvailable,double dcBusVoltage){
        return {{1,static_cast<double>(++publication),1,static_cast<double>(received),static_cast<double>(invalid),
            static_cast<double>(protectedCount),static_cast<double>(unchanged),static_cast<double>(reduced),
            static_cast<double>(lastCell),lastRaw,rawValid?1.0:0.0,lastBefore,lastAfter,static_cast<double>(result),
            lastTime,timeValid?1.0:0.0,clamped?1.0:0.0,batteryAvailable?1.0:0.0,dcBusVoltage}};
    }
};
}
