#pragma once
#include <cmath>
#include <cstddef>

// Binary, independent skid failure. No impact-energy threshold is assumed here.
// Cells match DCS Damage.lua and this aircraft's collision/contact names.
class SkidDamage
{
private:
    bool broken[2]{};
    bool pending[6]{};

public:
    static int cell(int slot)
    {
        const int cells[6] = {35, 49, 47, 36, 50, 48};
        return slot >= 0 && slot < 6 ? cells[slot] : -1;
    }

    bool isBroken(int side) const
    {
        return side >= 0 && side < 2 && broken[side];
    }

    void reset()
    {
        for (int i = 0; i < 2; ++i) broken[i] = false;
        for (int i = 0; i < 6; ++i) pending[i] = false;
    }

    void onDamage(int element, double integrity)
    {
        if (!std::isfinite(integrity) || integrity > 0.0) return;
        for (int slot = 0; slot < 6; ++slot)
        {
            if (element != cell(slot)) continue;
            const int side = slot / 3;
            if (broken[side]) return; // includes DCS echoes of our events
            broken[side] = true;
            // Destroy the shell AND both contacts on this side. Merely hiding
            // the geometry does not remove DCS suspension/collision support.
            for (int i = side * 3; i < side * 3 + 3; ++i) pending[i] = true;
            return;
        }
    }

    bool popStructureDamage(int& element)
    {
        for (int slot = 0; slot < 6; ++slot)
        {
            if (!pending[slot]) continue;
            pending[slot] = false;
            element = cell(slot);
            return true;
        }
        return false;
    }

    void writeDrawArgs(float* args, std::size_t count) const
    {
        if (!args) return;
        // No partial visual damage: intact until failure is latched.
        if (count > 156) args[156] = broken[0] ? 1.0f : 0.0f;
        if (count > 157) args[157] = broken[1] ? 1.0f : 0.0f;
    }
};
