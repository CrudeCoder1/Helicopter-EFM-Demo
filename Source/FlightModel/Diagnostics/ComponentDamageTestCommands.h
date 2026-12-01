#pragma once
#include "../Systems/Damage.h"

// Explicit unassigned diagnostic controls, included by the dual-gated adapter.
// No healing/reset in flight, time acceleration, or automatic structural trigger.
inline bool componentDamageTestCommand(AH6LDamage& damage, int command, float value)
{
    const int fuelIndex = command >= 10097 && command <= 10102 ? command - 10097
        : command >= 3940 && command <= 3945 ? command - 3940 : -1;
    if(fuelIndex>=0)
    {
        const double integrity[]={.85,.50,.10};
        if(value==1.0f) damage.onAirframeDamage(fuelIndex<3 ? 61 : 62,integrity[fuelIndex%3]);
        return true;
    }
    const int index = command >= 10092 && command <= 10096 ? command - 10092
        : command >= 3992 && command <= 3996 ? command - 3992 : -1;
    if (index < 0) return false;
    if (value != 1.0f) return true;
    switch (index)
    {
    case 0: damage.onAirframeDamage(11, 0.5); break;
    case 1: damage.plannedComponentFailure("engine_core_failure"); break;
    case 2: damage.plannedComponentFailure("engine_oil_leak"); break;
    case 3: damage.plannedComponentFailure("main_drive_disconnect"); break;
    case 4: break; // Read-only status/acknowledgement request.
    }
    return true;
}
