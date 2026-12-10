#pragma once
#include <cmath>
#include <cstddef>
#include <initializer_list>

// Staged complete-separation policy, not a structural-load/impact predictor.
// Canonical cells cross-checked against the installed DCS Damage.lua.
class SeparationDamage
{
    bool lost_[137]{};
    bool pending_[137]{};

    void lose(int cell)
    {
        if (lost_[cell]) return;
        lost_[cell] = pending_[cell] = true;
        if (cell == 55)
            for (int child : {56, 57, 58, 100, 79, 81}) lose(child);
        if (cell == 63)
            for (int child = 64; child <= 78; ++child) lose(child);
        if (cell >= 64 && cell <= 78 && (cell - 64) % 3 < 2)
            lose(cell + 1); // root -> centre -> tip; never upstream/another blade
    }

public:
    void reset()
    {
        for (int i = 0; i < 137; ++i) lost_[i] = pending_[i] = false;
    }
    void onDamage(int cell, double integrity)
    {
        if (!std::isfinite(integrity) || integrity > 0) return;
        // Separate fin/transmission hits are not a whole-boom separation.
        if (cell == 55 || cell == 63 || (cell >= 64 && cell <= 78)) lose(cell);
    }
    bool lost(int cell) const { return cell >= 0 && cell < 137 && lost_[cell]; }
    bool tailLost() const { return lost_[55]; }
    void enforce(double* integrity, std::size_t count) const
    {
        if (!integrity) return;
        for (std::size_t i = 0; i < count && i < 137; ++i)
            if (lost_[i]) integrity[i] = 0;
    }
    bool popStructureDamage(int& cell)
    {
        for (int i = 0; i < 137; ++i)
            if (pending_[i]) { pending_[i] = false; cell = i; return true; }
        return false;
    }
    void writeDrawArgs(float* args, std::size_t count) const
    {
        if (!args) return;
        // Lua deliberately assigns no damage cell to 159: this dedicated whole-
        // tail gate follows the complete boom latch, including explicit repair.
        // Partial boom/fin/drive damage must never hide the entire tail package.
        if (count > 159) args[159] = tailLost() ? 1.f : 0.f;
        // DCS still owns partial/shared blade presentation. Assert complete
        // losses only; do not clear unrelated host-provided blade damage.
        if (count > 160 && lost_[63]) args[160] = 1.f;
        for (int cell = 64; cell <= 78; ++cell)
        {
            const int argument = 117 + ((cell-64)/3)*3 - (cell-64)%3;
            if (count > static_cast<std::size_t>(argument) && lost_[cell]) args[argument] = 1.f;
        }
    }
};
