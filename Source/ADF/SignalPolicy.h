// Original, host-independent received-signal selection policy. Simulation aid,
// not an antenna-pattern, propagation or certified ARA-50 implementation.
#pragma once
#include <cmath>
#include <cstddef>
namespace ah6l_adf {
constexpr std::size_t maximumSignals=256;
constexpr double pi=3.14159265358979323846;
struct Signal {double x{},z{},frequency{},amplitude{};unsigned long long flags{};int modulation{-1};bool on{};};
struct Choice {bool valid{};double bearing{},quality{};const char* reason{"NO SIGNAL"};};
inline bool finite(double v){return std::isfinite(v);}
inline bool point(double x,double z){return finite(x)&&finite(z)&&std::abs(x)<1e8&&std::abs(z)<1e8;}
inline Choice choose(const Signal* signals,std::size_t n,double x,double z,double hz,int modulation,double noise,double minimum_hz=108e6){
    Choice result;
    if((n&&!signals)||!point(x,z)||!finite(hz)||(minimum_hz!=30e6&&minimum_hz!=108e6)||hz<minimum_hz||hz>=400e6||(modulation!=0&&modulation!=1)||!finite(noise)||noise<0||n>maximumSignals){result.reason="INVALID DATA";return result;}
    double first=0,second=0;const Signal* strongest=nullptr;
    for(std::size_t i=0;i<n;++i){
        const auto& s=signals[i];
        // Script transmissions advertise AM/FM through the native signal mask,
        // with modulation=-1; ordinary communicators also supply modulation.
        bool matching=s.modulation==modulation||(s.modulation==-1&&(s.flags&(1ull<<modulation))!=0);
        if(!s.on||!matching||!point(s.x,s.z)||!finite(s.frequency)||std::abs(s.frequency-hz)>12500||!finite(s.amplitude)||s.amplitude<=0)continue;
        if(s.amplitude>first){second=first;first=s.amplitude;strongest=&s;}else if(s.amplitude>second)second=s.amplitude;
    }
    // Native receiver admission/attenuation comes first. These conservative
    // amplitude margins are explicit DCS adaptation choices, not radio specs.
    if(!strongest||first<=std::fmax(noise*3,1e-12))return result;
    if(second>0&&first<second*2){result.reason="COCHANNEL";return result;}
    double dx=strongest->x-x,dz=strongest->z-z;
    if(dx*dx+dz*dz<1){result.reason="OVERHEAD";return result;}
    double quality=first/std::fmax(noise,1e-12);
    if(!finite(quality)){result.reason="INVALID DATA";return result;}
    result.bearing=std::atan2(dz,dx);if(result.bearing<0)result.bearing+=2*pi;
    result.quality=quality;result.valid=true;result.reason="RECEIVING";return result;
}
}
