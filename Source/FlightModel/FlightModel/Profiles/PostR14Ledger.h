#pragma once
#include <array>
#include <cmath>

namespace PostR14 {
    // ft-lb mechanical work converted to joules. The clutch oracle uses free
    // evolution then inelastic projection, matching the actual Freewheel step.
    // Midpoint transfer power alone is NOT a valid catch-up dissipation oracle.
    struct Ledger {
        std::array<double,10> v{};
        void add(double je,double jr,double e0,double e1,double r0,double r1,
                 double engineNet,double rotorNet,double transfer,double dt,
                 double gross,double loss,double mainLoad,double tailLoad,double friction) {
            const double er=e0+dt*engineNet/je,rr=r0+dt*(rotorNet-transfer)/jr;
            const double ew=dt*engineNet*(e0+er)/2,rw=dt*(rotorNet-transfer)*(r0+rr)/2;
            const double projection=.5*je*(er*er-e1*e1)+.5*jr*(rr*rr-r1*r1);
            const double delta=.5*je*(e1*e1-e0*e0)+.5*jr*(r1*r1-r0*r0);
            const double values[]={ew,rw,projection,delta-ew-rw+projection,
                gross*(e0+er)*dt/2,loss*(e0+er)*dt/2,
                mainLoad*(r0+rr)*dt/2,tailLoad*(r0+rr)*dt/2,friction*(r0+rr)*dt/2,delta};
            for(int i=0;i<10;++i)v[i]+=values[i]*1.3558179483314;
        }
        template<class Api>void publish(Api& api)const {
            static const char* names[]={"POST_ENGINE_WORK_J","POST_ROTOR_EXTERNAL_WORK_J","POST_CLUTCH_PROJECTION_J",
              "POST_SHAFT_ENERGY_RESIDUAL_J","POST_ENGINE_GROSS_WORK_J","POST_ENGINE_LOSS_WORK_J",
              "POST_MR_LOAD_WORK_J","POST_TR_LOAD_WORK_J","POST_FRICTION_WORK_J","POST_SHAFT_DELTA_K_J"};
            for(int i=0;i<10;++i)api.setParamNumber(api.getParamHandle(names[i]),v[i]);
        }
    };
}
