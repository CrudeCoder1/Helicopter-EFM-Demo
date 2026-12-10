// SPDX-License-Identifier: GPL-3.0-only
// Focused numerical invariants; no simulator API or DLL loading.
#include "FlightModel/FlightModel/Profiles/FullPackageMath.h"
#include <iostream>
#include <stdexcept>

static void require(bool condition) {
    if (!condition) throw std::runtime_error("Flight-model invariant failed");
}

void governorTests();
void governorEngineTests();
void engineCalibrationTests();
void abuseTests();
void damagePolicyIntegrationTests();
void damageStateTests();
void damageIntegrationTests();
void oilPressureTests();
void impactStateTests();
void groundContactObserverTests();

static void runTests() {
    governorTests();
    governorEngineTests();
    engineCalibrationTests();
    abuseTests();
    damagePolicyIntegrationTests();
    damageStateTests();
    damageIntegrationTests();
    oilPressureTests();
    impactStateTests();
    groundContactObserverTests();
    using namespace FullPackage;
    const auto z = cross({1, 0, 0}, {0, 1, 0});
    require(z.x == 0 && z.y == 0 && z.z == 1);
    require(norm(sectionForce({}, 1.225, 1, 1, .1, true)) == 0);
    for (int i = -20; i <= 20; ++i) {
        const V air{30, 0, i*.2};
        const V lift = sectionForce(air, 1.225, 1, .5, 0, true);
        require(std::abs(dot(lift, air)) < 1e-8);
        const V force = sectionForce(air, 1.225, 1, .5, .1, true);
        require(dot(force, air) < 0);
    }
    const auto invalid = rotorAir({}, {}, {}, 1, 10, {});
    require(norm(invalid.velocity) == 0);
    const auto field = rotorAir({0, 0, 1}, {}, {0, 0, 1}, 1, 10, {});
    require(finite(field.velocity) && field.velocity.z > 0);
    const std::array<Surface,4> surfaces{{
        {{-4.8,0,-1},1.66,.79,.035,true}, {{-4.7,0,-.4},1.73,.65,.035,false},
        {{-5.1,.83,-1.1},.32,.058,.035,false}, {{-5.1,-.83,-1.1},.32,.058,.035,false}}};
    const Tail tail(surfaces);
    auto polar=[](double angle,bool){const double a=angle*pi/180;return Polar{std::sin(2*a),.02+std::sin(a)*std::sin(a)};};
    for(V velocity:{V{},V{30,4,-2},V{0,20,0},V{-30,0,4}}) {
        const std::vector<V> velocities(tail.panels.size(),velocity);
        const auto healthy=tail.evaluate(velocities,1.225,polar);
        const auto explicitHealthy=tail.evaluate(velocities,1.225,polar,true,{{1,1,1,1}});
        require(healthy.valid&&explicitHealthy.valid);
        for(std::size_t i=0;i<tail.panels.size();++i)
            require(norm(healthy.forces[i]-explicitHealthy.forces[i])==0);
        for(unsigned mask=0;mask<16;++mask) {
            std::array<double,4> health{};
            for(int s=0;s<4;++s)health[s]=(mask&(1<<s))?0:1;
            const auto damaged=tail.evaluate(velocities,1.225,polar,true,health);
            require(damaged.valid&&damaged.residual<=1e-8);
            for(std::size_t i=0;i<tail.panels.size();++i) {
                require(finite(damaged.forces[i]));
                if(health[tail.panels[i].surface]==0) require(norm(damaged.forces[i])==0);
            }
        }
        require(tail.evaluate(velocities,1.225,polar,true,{{.25,.5,.75,.75}}).valid);
        require(!tail.evaluate(velocities,1.225,polar,true,{{1,-.1,1,1}}).valid);
    }
    std::cout << "PASS: vector, zero-flow, lift-work, drag-work and rotor-field invariants\n";
}

int main() {
    std::cout << std::unitbuf;
    try { runTests(); return 0; }
    catch (const std::exception& e) { std::cerr << "FAIL: " << e.what() << '\n'; return 1; }
}
