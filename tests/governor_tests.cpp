// SPDX-License-Identifier: GPL-3.0-only
// Pure reference tests: no simulator API or shaft-speed manipulation.
#include "FlightModel/Systems/GovernorTrim.h"
#include <limits>
#include <stdexcept>

static void check(bool ok) { if (!ok) throw std::runtime_error("Governor trim invariant failed"); }
static bool near(double a, double b) { return std::abs(a-b) < 1e-9; }

void governorTests() {
    using namespace N2Governor;
    for (double dt : {.001, .003, .006, .012, .02, .1, .25}) {
        Trim trim;
        check(near(trim.reference(), 98));
        check(!trim.command(3000, 1));
        trim.command(PilotCommand, 1);
        double elapsed=0;
        while (elapsed < 2-1e-10) {
            const double step=std::min(dt, 2-elapsed);
            trim.advance(step, true); elapsed+=step;
        }
        check(near(trim.reference(), 100));
        trim.command(PilotCommand, 0);
        trim.advance(dt, true); check(near(trim.reference(), 100));
        trim.command(CopilotCommand, -1);
        for (int i=0; i<10000; ++i) trim.advance(dt, true);
        check(near(trim.reference(), MinimumReference));
        trim.command(CopilotCommand, 1);
        for (int i=0; i<10000; ++i) trim.advance(dt, true);
        check(near(trim.reference(), MaximumReference));
        trim.reset(); check(near(trim.reference(), 98) && trim.direction()==0);
    }
    Trim trim;
    trim.command(PilotCommand, 1); trim.command(CopilotCommand, 1);
    trim.advance(.1, true); check(near(trim.reference(), 98.1)); // not twice the rate
    trim.command(CopilotCommand, -1);
    trim.advance(.1, true); check(near(trim.reference(), 98.1));
    trim.command(PilotCommand, 0);
    trim.advance(.1, true); check(near(trim.reference(), 98));
    for (int owner : {PilotCommand, CopilotCommand}) {
        for (double value : {-1., 0., 1.}) {
            trim.release(); trim.command(owner, value); check(trim.direction()==int(value));
            trim.release(); trim.command(owner, 3+(value+2)/8); check(trim.direction()==int(value));
        }
        for (double value : {.5, -2., 2., std::numeric_limits<double>::infinity(),
                              -std::numeric_limits<double>::infinity(), std::numeric_limits<double>::quiet_NaN()}) {
            trim.command(owner, 1); trim.command(owner, value); check(trim.direction()==0);
        }
    }
    for (double dt : {0., -.01, .251, std::numeric_limits<double>::infinity(),
                      std::numeric_limits<double>::quiet_NaN()}) {
        trim.command(PilotCommand, 1); trim.advance(dt, true);
        check(trim.direction()==0 && near(trim.reference(), 98));
        trim.advance(.1, true); check(near(trim.reference(), 98));
    }
    trim.command(PilotCommand, 1); trim.advance(.1, false);
    trim.advance(.1, true); check(near(trim.reference(), 98));
}
