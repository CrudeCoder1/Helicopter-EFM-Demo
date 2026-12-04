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
void abuseTests();
void damagePolicyIntegrationTests();

int main() {
    governorTests();
    governorEngineTests();
    abuseTests();
    damagePolicyIntegrationTests();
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
    std::cout << "PASS: vector, zero-flow, lift-work, drag-work and rotor-field invariants\n";
    return 0;
}
