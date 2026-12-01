#pragma once
#include "../Systems/Damage.h"

// Explicit unassigned diagnostic controls. No reset-in-flight or physical tuning.
inline bool skidDamageTestCommand(AH6LDamage& damage, int command, float value)
{
    if (command != 10090 && command != 10091 && command != 3998 && command != 3999) return false;
    if (value == 1.0f) damage.onAirframeDamage(command == 10090 || command == 3998 ? 35 : 36, 0.0);
    return true; // release and invalid values cannot enter another command route
}
