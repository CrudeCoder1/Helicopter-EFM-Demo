#pragma once
#include <algorithm>
#include <cmath>

// Gravity-fed tank perforation model, not projectile penetration/ballistics.
// Effective openings and tank head are engineering ESTIMATES for this WIP.
namespace FuelLeaks
{
    enum class Severity { None=0, Minor=1, Moderate=2, Severe=3 };

    inline Severity fromIntegrity(double integrity)
    {
        if (!std::isfinite(integrity) || integrity >= 1.0) return Severity::None;
        return integrity > .70 ? Severity::Minor : integrity > .30 ? Severity::Moderate : Severity::Severe;
    }

    class State
    {
        Severity holes[2]{};
    public:
        void reset() { holes[0]=holes[1]=Severity::None; }
        void onDamage(int cell, double integrity)
        {
            const int tank=cell==61 ? 0 : cell==62 ? 1 : -1; // DCS Damage.lua, NOT fuselage 9/10
            if(tank<0) return;
            const auto incoming=fromIntegrity(integrity);
            if(static_cast<int>(incoming)>static_cast<int>(holes[tank])) holes[tank]=incoming;
        }
        Severity severity(int tank) const { return tank>=0 && tank<2 ? holes[tank] : Severity::None; }
        bool active() const { return holes[0]!=Severity::None || holes[1]!=Severity::None; }
    };

    // m_dot = rho * Cd * A * sqrt(2*g*h), with h proportional to fuel mass.
    // Constant cross-section/level flight estimate. A low perforation can drain
    // the tank; no pressure, self-sealing, fire or leak-thrust model is invented.
    inline double fullTankRate_kgS(Severity severity, int tank)
    {
        const int index=static_cast<int>(severity);
        if(index<1 || index>3 || tank<0 || tank>1) return 0.0;
        const double diameter_m[]={0.0,.003,.008,.020};
        const double maxHead_m=tank==0 ? .35 : .50;
        const double area=3.14159265358979323846*.25*diameter_m[index]*diameter_m[index];
        return 800.0*.62*area*std::sqrt(2.0*9.80665*maxHead_m);
    }

    struct Drain { double remaining_kg; double lost_kg; double rate_kgS; };
    inline Drain drain(double fuel_kg, double capacity_kg, double dt, Severity severity,
                       int tank, bool protectedFuel)
    {
        Drain result{fuel_kg,0.0,0.0};
        if(protectedFuel || !std::isfinite(fuel_kg) || fuel_kg<=0.0
            || !std::isfinite(capacity_kg) || capacity_kg<=0.0 || fuel_kg>capacity_kg
            || !std::isfinite(dt) || dt<=0.0 || dt>3600.0) return result;
        const double k=fullTankRate_kgS(severity,tank)/std::sqrt(capacity_kg);
        if(k<=0.0) return result;
        // Exact integral of dM/dt=-k*sqrt(M); stable through complete depletion.
        const double root=std::sqrt(fuel_kg);
        const double drop=std::min(root,.5*k*dt);
        if(drop>=root) return Drain{0.0,fuel_kg,0.0};
        result.lost_kg=std::min(fuel_kg,drop*(2.0*root-drop));
        result.remaining_kg=std::max(0.0,fuel_kg-result.lost_kg);
        result.rate_kgS=k*std::sqrt(result.remaining_kg);
        return result;
    }
}
