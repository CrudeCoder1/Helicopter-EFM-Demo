// SPDX-License-Identifier: GPL-3.0-only
// Damage policies and lifecycle invariants; no Windows/DCS runtime calls.
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "FlightModel/Systems/Damage.h"
#include <iostream>
#include <limits>
#include <set>
#include <stdexcept>

namespace {
void check(bool ok, const char* why) { if (!ok) throw std::runtime_error(why); }
bool closeTo(double a, double b) { return std::abs(a - b) < 1e-9; }
void brakeFor(AH6LDamage& damage, double seconds, double dt, bool collective = false) {
    for (double elapsed = 0; elapsed < seconds - 1e-10;) {
        const double step = std::min(dt, seconds - elapsed);
        damage.updateRotorBrake(step, 475, true, collective ? .2 : 0);
        elapsed += step;
    }
}
}

void damageStateTests() {
    AH6LDamage damage; damage.init();
    {
        auto& receipt=damage.callbackState();
        damage.onHostDamage(65,.8,1);damage.onHostDamage(65,.8,2);damage.onHostDamage(65,1,3);
        check(receipt.received==3&&receipt.reduced==1&&receipt.unchanged==2&&receipt.callbacks[65]==3
              &&receipt.reductions[65]==1&&receipt.lastBefore==.8&&receipt.lastAfter==.8,
              "Host callbacks separate actual integrity reductions from duplicate/healing echoes");
        damage.setImmortal(true);damage.onHostDamage(65,0,4);damage.setImmortal(false);
        check(receipt.result==DamageCallbacks::Protected&&receipt.protectedCount==1&&damage.elementIntegrity[65]==.8,
              "Protected callbacks remain visible without damage");
        damage.onHostDamage(-1,0,5);damage.onHostDamage(137,0,6);
        damage.onHostDamage(65,std::numeric_limits<double>::quiet_NaN(),7);
        check(receipt.invalid==3&&receipt.result==DamageCallbacks::InvalidIntegrity&&!receipt.rawValid&&receipt.lastRaw==0,
              "Invalid callbacks are counted, NaN is explicitly unavailable rather than a genuine zero hit");
        damage.onHostDamage(64,-.2,std::numeric_limits<double>::infinity());
        check(receipt.clamped&&!receipt.timeValid&&receipt.lastTime==0&&receipt.result==DamageCallbacks::Reduced,
              "Clamp/time flags retain admission context without inventing a hit timestamp");
        check(receipt.callbacks[64]==1&&receipt.callbacks[66]==0&&damage.elementIntegrity[66]==0,
              "One root callback cascades health but never invents child callback receipts");
        damage.onAirframeDamage(55,0);
        check(receipt.received==8&&receipt.callbacks[55]==0,
              "Internal failure routing never increments incoming host callback counters");
        check(receipt.received==receipt.invalid+receipt.protectedCount+receipt.unchanged+receipt.reduced,
              "Every host callback has exactly one admission outcome");
        damage.onRepair();check(receipt.received==0&&receipt.lastCell==-1&&receipt.callbacks[65]==0,
              "Explicit repair clears receipt counters and last-hit context");
        damage.onHostDamage(11,0,1);damage.init();check(receipt.received==0&&receipt.reduced==0,
              "Initialization clears host diagnostics too");
        for(int cell=0;cell<DamageCallbacks::CellCount;++cell) {
            damage.onHostDamage(cell,.5,1);
            check(damage.elementIntegrity[cell]==.5&&receipt.callbacks[cell]==1&&receipt.reductions[cell]==1,
                  "Every admitted numeric cell retains existing partial-integrity routing");
        }
        check(receipt.received==137&&receipt.reduced==137&&receipt.invalid==0,
              "Accounting covers all valid cells, not just the recorded aircraft subset");
        damage.init();damage.onHostDamage(-1,std::numeric_limits<double>::infinity(),1);
        check(receipt.result==DamageCallbacks::InvalidCell&&receipt.invalid==1&&!receipt.rawValid,
              "Invalid cell takes precedence without indexing a receipt array");
        damage.init();damage.onHostDamage(136,2,1);
        check(receipt.result==DamageCallbacks::Unchanged&&receipt.clamped&&damage.elementIntegrity[136]==1,
              "Finite upper out-of-range raw is visible but does not damage a healthy cell");
        damage.init();
    }
    {
        float args[161];std::fill(std::begin(args),std::end(args),.4f);
        damage.onAirframeDamage(57,0);damage.onAirframeDamage(65,.6);
        damage.writeSkidDrawArgs(args,std::size(args));
        check(args[159]==0&&args[160]==.4f&&args[116]==.4f&&args[129]==.4f,
              "Dedicated whole-tail gate stays intact after fin-only loss; host blade presentation preserved");
        damage.onAirframeDamage(64,0);damage.writeSkidDrawArgs(args,std::size(args));
        check(args[117]==1&&args[116]==1&&args[115]==1&&args[118]==.4f&&args[159]==0,
              "Complete blade loss asserts only its own outward cascade");
        damage.onAirframeDamage(55,0);damage.writeSkidDrawArgs(args,std::size(args));check(args[159]==1,"Boom loss still asserted");
        damage.writeSkidDrawArgs(nullptr,0);
        float shortArgs[116];std::fill(std::begin(shortArgs),std::end(shortArgs),.2f);
        damage.writeSkidDrawArgs(shortArgs,115);check(shortArgs[115]==.2f,"Respect draw-argument count boundary");
        damage.onRepair();std::fill(std::begin(args),std::end(args),.3f);
        damage.writeSkidDrawArgs(args,std::size(args));
        check(args[159]==0&&args[117]==.3f,"Repair restores dedicated tail gate but releases host blade visuals");
        for(int cell:{55,56,57}) for(double integrity:{.9,.5,.3125,.001}) {
            damage.init();damage.onAirframeDamage(cell,integrity);args[159]=.9f;
            damage.writeSkidDrawArgs(args,std::size(args));
            check(args[159]==0&&!damage.tailSeparated(),"No partial boom/drive/fin hit hides the complete tail");
        }
        damage.init();damage.onAirframeDamage(56,0);damage.writeSkidDrawArgs(args,std::size(args));
        check(args[159]==0&&!damage.tailSeparated(),"Full drive loss alone never hides the boom");
        damage.onRepair();
    }
    check(!damage.isRepairNeeded(), "Fresh damage state");
    for (int trigger = 0; trigger < 6; ++trigger) {
        damage.init(); const int side = trigger / 3;
        damage.onAirframeDamage(SkidDamage::cell(trigger), 0);
        damage.onAirframeDamage(SkidDamage::cell(trigger), 0); // duplicate echo
        damage.onAirframeDamage(SkidDamage::cell(trigger), 1); // no healing
        std::set<int> events; int cell = -1, count = 0;
        while (damage.popSkidStructureDamage(cell)) { events.insert(cell); ++count; }
        check(count == 3 && events.size() == 3, "Exactly three skid events");
        for (int slot = 0; slot < 6; ++slot)
            check(damage.elementIntegrity[SkidDamage::cell(slot)] == (slot / 3 == side ? 0 : 1), "Independent skid side");
        float args[161]{}; damage.writeSkidDrawArgs(args, 161);
        check(args[156 + side] == 1 && args[157 - side] == 0, "Independent skid visibility");
        damage.onRepair(); check(!damage.isRepairNeeded(), "Skid repair");
        check(!damage.popSkidStructureDamage(cell), "Repair clears queued skid events");
    }
    for (int root = 64; root <= 76; root += 3) {
        damage.init(); damage.onAirframeDamage(root, 0); damage.onAirframeDamage(root, 1);
        for (int cell = 64; cell <= 78; ++cell)
            check(damage.elementIntegrity[cell] == (cell >= root && cell <= root + 2 ? 0 : 1), "Outward-only root cascade");
    }
    damage.init(); damage.onAirframeDamage(55, 0);
    for (int cell : {55, 56, 57, 58, 79, 81, 100}) check(damage.elementIntegrity[cell] == 0, "Tail cascade");
    damage.onRepair(); int event = -1;
    check(!damage.popSeparationStructureDamage(event) && !damage.tailSeparated(), "Repair clears separation state/events");

    damage.init(); damage.onAirframeDamage(65, 1.5);
    check(damage.elementIntegrity[65] == 1, "Integrity upper clamp");
    damage.onAirframeDamage(65, .5); damage.onAirframeDamage(65, .9);
    check(damage.elementIntegrity[65] == .5, "Partial damage cannot heal through callbacks");
    for (double invalid : {std::numeric_limits<double>::quiet_NaN(), std::numeric_limits<double>::infinity()})
        damage.onAirframeDamage(65, invalid);
    damage.onAirframeDamage(-1, 0); damage.onAirframeDamage(137, 0);
    check(damage.elementIntegrity[65] == .5, "Invalid callback ignored");
    damage.onAirframeDamage(65, -.1);
    check(damage.elementIntegrity[65] == 0 && damage.elementIntegrity[66] == 0, "Negative integrity clamps to failure");
    damage.init(); damage.onAirframeDamage(61, .5); damage.onAirframeDamage(61, 1);
    check(damage.fuelLeakState().severity(0) == FuelLeaks::Severity::Moderate, "Tank damage remains latched");

    for (double dt : {.001, .003, .006, .02, .1}) {
        damage.init(); brakeFor(damage, 3.3, dt);
        const double wear = damage.rotorBrakeState().brakeWear;
        check(wear > .02 && wear < .06, "Retained brake wear rate near allowance");
        check(closeTo(damage.elementIntegrity[65], 1 - .7 * wear), "Brake wear reaches blade health");
        damage.onRepair();
        damage.updateRotorBrake(dt, 475, false, 0);
        check(!damage.isRepairNeeded() && damage.elementIntegrity[65] == 1, "Minor brake wear repaired explicitly");
        check(damage.rotorBrakeState().overLimitTime == 0 && damage.rotorBrakeState().strapTime == 0, "Repair clears brake exposure");
        damage.init(); damage.setImmortal(true); brakeFor(damage, 15, dt, true);
        check(!damage.isRepairNeeded() && damage.rotorBrakeState().wear() == 0, "Immortal blocks brake and strap wear");
        damage.setImmortal(false); brakeFor(damage, 2.9, dt);
        check(damage.rotorBrakeState().wear() == 0, "Protected intervals do not bridge brake allowance");
        damage.init(); brakeFor(damage, 9.5, dt, true);
        check(damage.rotorBrakeState().strapFailed && damage.elementIntegrity[65] == 0 && damage.elementIntegrity[66] == 0,
              "Strap failure reaches separation latch");
        check(damage.elementIntegrity[64] == 0 && damage.elementIntegrity[67] > 0, "Strap failure loses only the failed blade attachment");
        damage.init(); check(!damage.isRepairNeeded() && !damage.rotorBrakeState().strapFailed, "Init clears all brake state");
    }
    damage.init(); damage.updateRotorBrake(.01, 100, false, 0); damage.updateRotorBrake(.01, 0, true, 0);
    check(damage.rotorBrakeState().brakeWear == .3, "Retained sudden-stop wear");
    const double existingWear = damage.rotorBrakeState().wear();
    damage.setImmortal(true); damage.updateRotorBrake(.01, 475, true, .5);
    check(damage.rotorBrakeState().wear() == existingWear, "Protection never heals existing brake damage");
    damage.setImmortal(false); damage.onRepair();

    damage.onAirframeDamage(66, 0);
    check(damage.mainBladeMinimumIntegrity(0) == 0 && damage.mainBladeMinimumIntegrity(1) == 1,
          "Tip loss disqualifies intact-disk geometry, not another blade");
    check(closeTo(damage.mainRotorIntegrity(), 14.0 / 15), "Main-rotor structural section average");
    damage.onAirframeDamage(63, 0); check(damage.mainRotorIntegrity() == 0, "Destroyed hub reports zero");
    damage.init(); damage.onAirframeDamage(79, 0);
    check(damage.tailRotorIntegrity() == .5, "Tail-rotor blade average");
    damage.onAirframeDamage(55, 0); check(damage.tailRotorIntegrity() == 0, "Absent tail reports zero TR integrity");
    damage.init(); damage.plannedComponentFailure("main_drive_disconnect");
    check(damage.mainRotorIntegrity() == 1 && damage.tailRotorIntegrity() == 1, "Drive disconnection is not blade destruction");

    for (const char* id : {"engine_core_failure", "engfail", "engine_oil_leak", "main_drive_disconnect", "rotor"}) {
        damage.init(); check(damage.plannedComponentFailure(id) && damage.isRepairNeeded(), "Declared/legacy planned-failure route");
        damage.onRepair(); damage.setImmortal(true);
        check(!damage.plannedComponentFailure(id) && !damage.isRepairNeeded(), "Planned failures respect protection");
        damage.setImmortal(false);
    }
    damage.init(); check(!damage.plannedComponentFailure(nullptr) && !damage.plannedComponentFailure("unknown"), "Reject unknown planned failure");

    damage.init();
    check(damage.tailSurfaceIntegrity() == std::array<double,4>{{1,1,1,1}}, "Healthy tail surfaces");
    damage.onAirframeDamage(57, 0);
    check(damage.tailSurfaceIntegrity() == std::array<double,4>{{1,0,1,1}}, "Fin does not silently remove stabilizer");
    damage.onAirframeDamage(100, .4);
    check(damage.tailSurfaceIntegrity() == std::array<double,4>{{.4,0,.4,.4}}, "Endplates follow their stabilizer");
    damage.onAirframeDamage(56, .1); check(damage.tailDriveConnected(), "No invented partial-drive slippage");
    damage.onAirframeDamage(56, 0); check(!damage.tailDriveConnected(), "Full tail-drive failure disconnects TR");
    check(damage.tailRotorBladeIntegrity() == 1, "Drive failure is not blade destruction");
    damage.onAirframeDamage(79, 0); check(damage.tailRotorBladeIntegrity() == .5, "Independent TR blades");
    damage.onAirframeDamage(55, 0);
    check(damage.tailSurfaceIntegrity() == std::array<double,4>{{0,0,0,0}} && damage.tailRotorBladeIntegrity() == 0,
          "Boom loss removes all carried surfaces and blades");
    damage.onRepair(); check(damage.tailDriveConnected() && damage.tailRotorBladeIntegrity() == 1, "Repair restores derived tail state");
    damage.onAirframeDamage(66, 0);
    check(damage.mainBladeSectionIntegrity(0, .2, .4, .2) == 1, "Tip loss leaves inner section intact");
    check(damage.mainBladeSectionIntegrity(0, .9, 1, .2) == 0, "Tip loss removes outboard loading");
    check(closeTo(damage.mainBladeSectionIntegrity(0, .2, 1, .2), 2.0/3), "Section overlap across complete lifting span");
    check(damage.mainBladeSectionIntegrity(1, .9, 1, .2) == 1, "Tip loss does not damage another blade");
    damage.onAirframeDamage(65, 0);
    check(damage.mainBladeSectionIntegrity(0, .2, .4, .2) == 1 && damage.mainBladeSectionIntegrity(0, .5, .6, .2) == 0,
          "Centre separation retains only the attached inner stub aerodynamics");
    damage.onAirframeDamage(64, 0); check(damage.mainBladeSectionIntegrity(0, .2, 1, .2) == 0, "Root separation removes whole blade loading");
    damage.onRepair();
    check(damage.mainBladeSectionIntegrity(0, .2, 1, .2) == 1, "Repair restores span loading state");
    for (auto span : {std::array<double,3>{{.4,.4,.2}}, {{.1,.4,.2}}, {{.2,1.1,.2}}, {{.2,.4,1}}})
        check(AerodynamicDamage::spanIntegrity(span[0], span[1], span[2], {{1,1,1}}) == 0, "Invalid span mapping fails closed");
    check(AerodynamicDamage::spanIntegrity(.2, 1, .2, {{1,std::numeric_limits<double>::quiet_NaN(),1}}) == 0,
          "Invalid health fails closed");
    using StructuralImpactDamage::ReferenceWeightN;
    for(double dt:{.001,.006,.02}) {
        damage.init();
        for(int i=0;i<1000;++i) {
            for(int contact=0;contact<4;++contact)damage.suspensionFeedback(contact, ReferenceWeightN*.25);
            damage.updateStructuralImpact(dt);
        }
        check(!damage.isRepairNeeded(), "Normal support does not accumulate crash damage");
        for(int i=0;i<2000&&damage.elementIntegrity[35]>0;++i) {
            damage.suspensionFeedback(0,ReferenceWeightN*4.5);
            damage.suspensionFeedback(2,ReferenceWeightN*4.5);
            damage.updateStructuralImpact(dt);
        }
        check(damage.elementIntegrity[35]==0&&damage.elementIntegrity[36]==1&&damage.elementIntegrity[55]==1,
              "Left-side collapse envelope reaches its skid latch, below instant boom failure");
        std::set<int> events;int cell=-1;
        while(damage.popSkidStructureDamage(cell))events.insert(cell);
        check(events==std::set<int>{35,49,47}, "Impact failure removes both native contacts with skid shell");
        damage.onRepair();check(!damage.isRepairNeeded()&&damage.impactState().skidWear[0]==0, "Repair clears impact wear and skid latches");
    }
    damage.init();damage.suspensionFeedback(1,ReferenceWeightN*6);damage.updateStructuralImpact(.1);
    const double onePulse=damage.impactState().skidWear[1];check(onePulse>0&&onePulse<1, "Subfailure contact overload retained");
    for(int i=0;i<1000;++i)damage.updateStructuralImpact(.01);
    check(damage.impactState().skidWear[1]==onePulse&&damage.elementIntegrity[36]==1, "Stale force is never integrated again");
    damage.onRepair();damage.setImmortal(true);
    for(int i=0;i<10;++i){damage.suspensionFeedback(0,ReferenceWeightN*20);damage.updateStructuralImpact(.01);}
    check(!damage.isRepairNeeded()&&damage.impactState().tailWear==0, "Invulnerability blocks skid and boom shock damage");
    damage.setImmortal(false);damage.updateStructuralImpact(.01);
    check(!damage.isRepairNeeded(), "Protected feedback cannot be replayed after protection ends");
    damage.suspensionFeedback(0,ReferenceWeightN*15);damage.updateStructuralImpact(.01);
    check(damage.elementIntegrity[35]==0&&damage.elementIntegrity[55]==0&&damage.tailSeparated(), "Catastrophic ground shock separates boom through central cascade");
    damage.onRepair();check(!damage.tailSeparated()&&damage.impactState().tailWear==0, "Explicit reset clears crash state");
    damage.suspensionFeedback(-1,ReferenceWeightN*100);
    damage.suspensionFeedback(4,ReferenceWeightN*100);
    damage.suspensionFeedback(0,std::numeric_limits<double>::quiet_NaN());
    damage.updateStructuralImpact(.01);check(!damage.isRepairNeeded(), "Invalid contact data does not cause failure");
    damage.suspensionFeedback(0,ReferenceWeightN*2);damage.suspensionFeedback(0,ReferenceWeightN*2);damage.updateStructuralImpact(.01);
    check(closeTo(damage.impactState().sideForce[0],ReferenceWeightN*2)&&damage.elementIntegrity[35]==1,
          "Duplicate contact callbacks do not double load");
    std::cout << "PASS: skid/separation cascades, clamped monotonic hits, brake protection/reset, rotor reporting and failure IDs\n";
}
