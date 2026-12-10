#pragma once
#include "FlightModel/R13Physics.h"
#include "../FlightModel/aero.h"
#include "Systems/ElectricSystem.h"
#include "Systems/C30Performance.h"
#include "Systems/GovernorTrim.h"
#include "Systems/EngineOilWarning.h"
#include "Systems/EngineCalibration.h"


// N1 gas producer rpm will be main measure of engine power
// N2 is handled in the rotor degree of freedom section in Aero.cpp since it is connected to the rotor through the clutch
//
// Installation power schedule: retain low-speed spool behaviour and provide
// high-power headroom. N1-to-power shape is provisional, not measured engine
// data. The existing attributed C30 temperature lookup remains in C30Data.h.
constexpr static const int _N1_Points = 9;
static double _N1percent[_N1_Points] = { 0.0, 20.0,  62.0,  80.0,  95.0,  98.0,  100.0,  105.0, 106.0};
static double _HP_data[_N1_Points] =   { 0.0,  0.0,  45.0, 135.0, 390.0, 450.0,  500.0, 565.0, EngineCalibration::MaximumHp};

class TurboshaftEngine
{
private:

    EFMData* p_EFMdata;
    FlightControls* p_flightControl;
    ElectricSystem* p_ElectricSystem;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    AH6LDamage* p_Damage = nullptr;
#endif

    enum engineStates
    {
        ENG_Off,
        ENG_Motor,
        ENG_Ignition,
        ENG_Running
    } engineState = ENG_Off;

    constexpr static double ENG_RPM_MOTOR_MIN_PCT = 12.0;
    constexpr static double ENG_RPM_MOTOR_PCT = 19.0;
    constexpr static double ENG_RPM_SUSTAIN_PCT = 58.0;
    constexpr static double ENG_RPM_IDLE_PCT = 64.0;
    constexpr static double ENG_RPM_MAX_LIMIT_PCT = 106.0;

    MatrixFunction fn_engHP{ _HP_data, _N1_Points, _N1percent };

    constexpr static double ENG_TQ_LIMIT_PSIG = EngineCalibration::MaximumPsi;
    constexpr static double ENG_TQ_CONT_PSIG = EngineCalibration::ContinuousPsi;
    constexpr static double ENG_TOT_CONT_C = EngineCalibration::ContinuousTotC;
    constexpr static double ENG_DERATE_MIN = 0.2;

    double getPressureAltitude_ft() const
    {
        return 145366.45 * (1.0 - pow(p_EFMdata->airPressure / 101325.0, 0.190284));
    }

    // Continuous operating allowance; this is not a governor or damage threshold.
    double getContinuousTorqueLimit() const
    {
        if (p_EFMdata->airPressure <= 0.0)
        {
            return ENG_TQ_CONT_PSIG;
        }
        return C30::torqueAvailable(ENG_TOT_CONT_C, getPressureAltitude_ft(), p_EFMdata->ambientTemp_C, ENG_TQ_CONT_PSIG);
    }

    double getRunningFuelFlow() const
    {
        return EngineCalibration::fuelFlow(N1_PCT, Torque_PSI, p_EFMdata->airPressure, p_EFMdata->ambientTemp_C);
    }

    // Provisional environmental headroom at the transient thermal ceiling, not
    // a promise of continuous power. Retained lookup extrapolation at high load
    // needs flight validation; exposure warnings and physical wear are separate.
    double getPowerDerate() const
    {
        if (p_EFMdata->airPressure <= 0.0) // atmosphere not set yet
        {
            return 1.0;
        }
        double available = C30::torqueAvailable(EngineCalibration::TransientTotC, getPressureAltitude_ft(), p_EFMdata->ambientTemp_C, ENG_TQ_LIMIT_PSIG);
        double derate = available / ENG_TQ_LIMIT_PSIG;
        return derate > 1.0 ? 1.0 : (derate < ENG_DERATE_MIN ? ENG_DERATE_MIN : derate);
    }

    EDPARAM cockpitAPI;
    void* ENGINE_TRQ = cockpitAPI.getParamHandle("ENGINE_TRQ"); // for use in digital VIDS gauge
    void* ENGINE_TOT = cockpitAPI.getParamHandle("ENGINE_TOT"); // for use in digital VIDS gauge
    void* ENGINE_TRQ_CONT_LIMIT = cockpitAPI.getParamHandle("ENGINE_TRQ_CONT_LIMIT"); // continuous torque limit [psi]
    void* N2_GOV_REFERENCE = cockpitAPI.getParamHandle("N2_GOV_REFERENCE_PCT");
    void* N2_GOV_TARGET = cockpitAPI.getParamHandle("N2_GOV_TARGET_PCT");

    double r13RateDt=.006;
    N2Governor::Trim governorTrim;
    double N1Cmd = 100.0;// target N1 before delta limit
    double N1rate = 15.0;
    double N1_PCT = 100.0;// current N1 speed [%] (gas producer speed)
    double fuelFlow = 0.0; // [lb/hr]
    double Torque_PSI = 0.0;
    double engTorque_ftlb = 0.0;
    double oilPressure = 0.0; // [PSI]
    EngineOilWarning::State oilWarning;
    double oilTemp = 0.0; // [deg C]
    double TOTcmd = 15.0; // [deg C]
    double TOTrate = 10.0;
    double turbineOutletTemp = 15.0; // current TOT [deg C]
    double addTemp = 0.0;
    double TOTwhenIgnited = 0.0;

public:
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    void attachDamage(AH6LDamage& damage) { p_Damage = &damage; }
#endif
    double throttleInput = 0.0;	// Throttle input command

    TurboshaftEngine(EFMData& ptr_EFMdata, FlightControls& ptr_fltCntrl, ElectricSystem& ptr_elec)
        : p_EFMdata(&ptr_EFMdata)
        , p_flightControl(&ptr_fltCntrl)
        , p_ElectricSystem(&ptr_elec)
    {}
    ~TurboshaftEngine() {}

    void initCold()
    {
        engineState = ENG_Off;
        governorTrim.reset();
        throttleInput = 0;
        N1_PCT = 0.0;
        N1Cmd = 0.0;
        N1rate = 15.0;
        fuelFlow = 0.0;
        Torque_PSI = 0.0;
        engTorque_ftlb = 0.0;
        oilTemp = 15.0;
        oilPressure = 0.0;
        TOTcmd = 15.0;
        turbineOutletTemp = 15;
        oilWarning.reset();
        publishEngineOil();
    }
    void initHot()
    {
        engineState = ENG_Running;
        governorTrim.reset();
        throttleInput = 1;
        N1_PCT = 75.0;
        N1Cmd = 75.0;
        N1rate = 15.0;
        fuelFlow = 0.0;
        Torque_PSI = 15.0;
        engTorque_ftlb = 1400.0;
        oilTemp = 50.0;
        oilPressure = 85.0;
        TOTcmd = 600.0;
        turbineOutletTemp = 600;
        oilWarning.reset();
        publishEngineOil();
    }
    /*
    void SetCommand(int command, const float value)
    {
        if (command == throttle)
        {
            throttleInput = value;
        }
        else if (command == starterButton)
        {
            starterButtonOn = value > 0.0;
        }
    }*/

    double getN1RPM()
    {
        return N1_PCT / 100.0;
    }
    bool governorCommand(int command, double value) { return governorTrim.command(command, value); }
    double getGovernorReference() const { return governorTrim.reference(); }
    double getGovernorTargetN2() const {
        return governorTrim.reference() + LinInterp(p_flightControl->CollectiveInput, 0.0, 0.4, 0.0, 2.0);
    }
    double getTOT()
    {
        return turbineOutletTemp;
    }
    double getOilPress_Pa()
    {
        return oilPressure * Convert::PsiToPascal;
    }
    double getTorque_Nm()
    {
        return engTorque_ftlb * Convert::lbft_to_Nm;
    }
    double getTorqueRelative()
    {
        return Torque_PSI / 59.0;
    }
    double getTorquePSI() const { return Torque_PSI; }
    double getN1PCT() const { return N1_PCT; }
    double getThrottleInput() const { return throttleInput; }
    double getTorqueLimitContinuousPSI() const { return getContinuousTorqueLimit(); }
    double getPowerDerateValue() const { return getPowerDerate(); }	// 1.0 = full power available (C30 power check chart)
    double getFuelFlowLbHr() const { return fuelFlow; }
    double getFuelFlow()// [kg/hr]
    {
        return fuelFlow * Convert::lb_to_kg;
    }
    double getEngTorque()
    {
        return engTorque_ftlb;
    }

    void update(const double frameTime, const bool hasFuel, const double currentN2)
    {
        if (!std::isfinite(frameTime) || frameTime <= 0 || frameTime > 3600 || !std::isfinite(currentN2)) return;
        const double safeThrottle = std::isfinite(throttleInput) ? std::clamp(throttleInput, -1.0, 1.0) : 0.0;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage) p_Damage->updateEngineAbuse(frameTime,N1_PCT,turbineOutletTemp,engineState==ENG_Ignition,engineState==ENG_Running);
        if (p_Damage) p_Damage->updateComponentEngine(frameTime, N1_PCT);
        const bool failureOut = p_Damage && p_Damage->componentState().engineOut();
        const bool effectiveFuel = hasFuel && !failureOut;
#else
        const bool effectiveFuel = hasFuel;
#endif
        if ((!effectiveFuel || safeThrottle < -0.2) && engineState!= ENG_Motor)
        {//add flameout from thin air and damaged engine
            engineState = ENG_Off;
        }

        // The electric beeper changes only the stored reference in the governed
        // regime. Losing power/fuel or rolling back throttle cancels held input,
        // but retains the last reference until a new aircraft initialization.
        governorTrim.advance(frameTime, engineState == ENG_Running && effectiveFuel &&
            throttleInput > .95 && std::isfinite(throttleInput) && p_ElectricSystem->getDCBusVoltage() > 18.0);
        cockpitAPI.setParamNumber(N2_GOV_REFERENCE, getGovernorReference());
        cockpitAPI.setParamNumber(N2_GOV_TARGET, getGovernorTargetN2());
        r13RateDt=frameTime;
        switch (engineState)
        {
        case ENG_Off:
        {
            if (p_ElectricSystem->isStarterEngaged() && N1_PCT < ENG_RPM_SUSTAIN_PCT)//TODO add req. electric power
            {
                engineState = ENG_Motor;
            }
            N1Cmd = 0.0;
            N1rate = limit(0.025 * pow(N1_PCT, 1.5), 0.75, 12);
            TOTcmd = p_EFMdata->ambientTemp_C;
            TOTrate = LinInterp(N1_PCT, 60.0, 5.0, 25.0, 1.5);
            fuelFlow = 0.0;

            break;
        }
        case ENG_Motor: //engine turning due to electrical starter. No fuel or ignition
        {
            if (p_ElectricSystem->isStarterEngaged())
            {
                N1Cmd = ENG_RPM_MOTOR_PCT;
                double engineAccelFactor = 1.0 - limit(pow(N1_PCT / N1Cmd, 2.0), 0.0, 0.9);
                N1rate = 9.0 * engineAccelFactor;
            }
            else
            {
                engineState = ENG_Off;
            }

            if (safeThrottle >= 0.0 && (effectiveFuel))
            {
                //igniterEngaged = true;
                engineState = ENG_Ignition;
                TOTwhenIgnited = turbineOutletTemp;
                addTemp = LinInterp(N1_PCT, 5.0, 11.0, 250.0, 0.0);// additional TOT rise due to early light off (creating a hot start if RPM too low)
            }
            TOTcmd = p_EFMdata->ambientTemp_C;
            TOTrate = LinInterp(N1_PCT, 5.0, 60.0, 1.5, 25.0);
            fuelFlow = 0.0;

            break;
        }
        case ENG_Ignition://20-40 sec from 19 to 58
        {
            if (p_ElectricSystem->isStarterEngaged() && effectiveFuel)
            {
                N1Cmd = ENG_RPM_IDLE_PCT;
                N1rate = 2.0;
            }
            else
            {
                engineState = ENG_Off;
            }

            if (N1_PCT >= ENG_RPM_SUSTAIN_PCT)
            {
                engineState = ENG_Running;
            }

            fuelFlow = 65.0 * pow((N1_PCT - ENG_RPM_MOTOR_MIN_PCT) / (ENG_RPM_SUSTAIN_PCT - ENG_RPM_MOTOR_MIN_PCT), 2.0);

            if (N1_PCT < 35.0) // TOT peaks around 35% then starts to go down
            {
                TOTcmd = 690 + TOTwhenIgnited + addTemp;
                TOTrate = LinInterp(N1_PCT, ENG_RPM_MOTOR_MIN_PCT, 35, 100.0, 50.0);
            }
            else
            {
                TOTcmd = LinInterp(N1_PCT, 35, ENG_RPM_IDLE_PCT, 690.0, 500.0) + TOTwhenIgnited + addTemp;
                TOTrate = LinInterp(N1_PCT, 35, N1Cmd, 50.0, 75.0);
            }

            break;
        }       
        case ENG_Running:
        {
            //---------- Engine governor ------------------------------------------------------------
            // modulates engine speed based on torque needed to keep rotor speed constant

            double N1Target = LinInterp(p_flightControl->CollectiveInput, 0.0, 1.0, 75.0, 102.0); ;// not the best way for base N1 target, but works for now

            // Existing collective anticipation adds up to two percentage points.
            double TargetN2Final = getGovernorTargetN2();
            double N2error = TargetN2Final - currentN2;
            N1Cmd = N1Target + 3.0 * N2error;
            N1Cmd = limit(N1Cmd, ENG_RPM_IDLE_PCT, ENG_RPM_IDLE_PCT + safeThrottle * (ENG_RPM_MAX_LIMIT_PCT - ENG_RPM_IDLE_PCT));

            N1rate = limit(abs(N1_PCT - N1Cmd) * 1.5, 0.25, 15);//non-linear change rate
             //-----------------------------------------------------------------------------------

            break;
        }
        default:
            break;
        }


        N1Cmd = limit(N1Cmd, 0.0, ENG_RPM_MAX_LIMIT_PCT);
        #if R13_ENGINE_TIME
        N1_PCT = R13Physics::approach(N1_PCT, N1Cmd, N1rate, r13RateDt);
#else
        N1_PCT = deltaLimit(N1_PCT, N1Cmd, N1rate);
#endif

        const bool combustion = effectiveFuel && (engineState == ENG_Ignition || engineState == ENG_Running);
        // Residual gas-producer rotation is not fuelled shaft power. Rotor/N2
        // inertia and freewheel behaviour remain owned by the drivetrain.
        double EnginePower_HP = combustion ? fn_engHP.interpnf1(N1_PCT) * getPowerDerate() : 0.0;
        if (!combustion) fuelFlow = 0.0;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage && p_Damage->componentState().powerScale() < 1.0)
            EnginePower_HP *= p_Damage->componentState().powerScale();
#endif
        //EnginePower_HP -= engAntiIceO-n ? 15.0 : 0.0;//15 SHP loss from anti ice on
        engTorque_ftlb = EnginePower_HP * 550.0 / OmegaT;//engine torque conversion for HP, [lb-ft]
        
        Torque_PSI = std::min(ENG_TQ_LIMIT_PSIG, EnginePower_HP / EngineCalibration::HpPerPsi);
        if (engineState == ENG_Running) {
            fuelFlow = getRunningFuelFlow(); // current shaft demand, not previous-frame gauge torque
            updateTOT();
        }
        cockpitAPI.setParamNumber(ENGINE_TRQ, Torque_PSI);
        cockpitAPI.setParamNumber(ENGINE_TRQ_CONT_LIMIT, getContinuousTorqueLimit());


        cockpitAPI.setCockpitDrawArg(INT_N1rpmNeedle, (float)(N1_PCT / 100));
        double intPart;
        double fractPart = modf(N1_PCT / 10.0, &intPart);
        cockpitAPI.setCockpitDrawArg(INT_N1rpmNeedleSmall, (float)fractPart);

        updateEngineOil();
        #if R13_ENGINE_TIME
        turbineOutletTemp = R13Physics::approach(turbineOutletTemp, TOTcmd, TOTrate, r13RateDt);
#else
        turbineOutletTemp = deltaLimit(turbineOutletTemp, TOTcmd, TOTrate);
#endif
        cockpitAPI.setParamNumber(ENGINE_TOT, turbineOutletTemp);

        G_Params.cautionLight[CL_EngOut] = engineState == ENG_Off;
    }

    void updateTOT()
    {
        // TOT from the Engine Power Check Chart (MD 530F RFM figure 5-15): torque, pressure altitude and ambient temperature.
        // The chart starts at 10 psi, below that the TOT is blended towards the idle value used before.
        // TODO added heat with scav air on, 10 degrees increase when anti-ice is on
        double pa_ft = p_EFMdata->airPressure > 0.0 ? getPressureAltitude_ft() : p_EFMdata->altitudeMSL_FT;
        double startTmp = LinInterp(p_EFMdata->altitudeMSL_FT, 0, 10000, 435, 460);
        double chartAt10 = C30::tot(10.0, pa_ft, p_EFMdata->ambientTemp_C);
        if (Torque_PSI >= 10.0)
        {
            TOTcmd = C30::tot(Torque_PSI, pa_ft, p_EFMdata->ambientTemp_C);
        }
        else
        {
            TOTcmd = startTmp + (chartAt10 - startTmp) * (Torque_PSI / 10.0);
        }
        TOTcmd = limit(TOTcmd, 300.0, 950.0);
        if (TOTcmd < turbineOutletTemp)
        {
            TOTrate = 25.0;
        }
        else
        {
            TOTrate = 40.0;
        }
    }

    void updateEngineOil()
    {
        //------- Oil temp ----------------------
        double engOilTempCmd_degC = 0.0;
        if (N1_PCT >= 20)
        {
            engOilTempCmd_degC = LinInterp(N1_PCT, 20.0, ENG_RPM_MAX_LIMIT_PCT, 5.0, 80.0);
        }
        engOilTempCmd_degC += p_EFMdata->ambientTemp_C;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage && N1_PCT > 20.0)
            engOilTempCmd_degC += 60.0 * p_Damage->componentState().starvationLevel() * std::min(1.0, N1_PCT / 100.0); // estimated distress heating
#endif
        #if R13_ENGINE_TIME
        oilTemp = R13Physics::approach(oilTemp, engOilTempCmd_degC, 0.3, r13RateDt);
#else
        oilTemp = deltaLimit(oilTemp, engOilTempCmd_degC, 0.3);
#endif      
        cockpitAPI.setCockpitDrawArg(INT_OilTempNeedle, (float)LinInterp(oilTemp, 15.0, 125.0, 0.0, 1.0));

        //------ Oil pressure ----------------------
        double engOilPress_tempBias = LinInterp(oilTemp, 5, 50, 1.5, 1.0);//make oil press higher when oil temp is cold

        double engOilPressCmd_psi = 0.0;
        //Engine Oil Pressure as a function of engine RPM 
        if (N1_PCT >= 94.0)
        {
            engOilPressCmd_psi = LinInterp(N1_PCT, 94.0, ENG_RPM_MAX_LIMIT_PCT, 115.0, 130.0);
        }
        else if (N1_PCT >= 79.0)
        {
            engOilPressCmd_psi = LinInterp(N1_PCT, 79.0, 94.0, 90.0, 115.0);
        }
        else
        {
            engOilPressCmd_psi = LinInterp(N1_PCT, 13.0, 79.0, 0.0, 90.0);
        }

        engOilPressCmd_psi *= engOilPress_tempBias;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage && p_Damage->componentState().oilPressureScale() < 1.0)
            engOilPressCmd_psi *= p_Damage->componentState().oilPressureScale();
#endif
        #if R13_ENGINE_TIME
        oilPressure = R13Physics::approach(oilPressure, engOilPressCmd_psi, 5.0, r13RateDt);
#else
        oilPressure = deltaLimit(oilPressure, engOilPressCmd_psi, 5.0);
#endif
        cockpitAPI.setCockpitDrawArg(INT_OilPressNeedle, (float)(oilPressure / 200.0));
        oilWarning.update(r13RateDt, N1_PCT, oilPressure, engineState == ENG_Running);
        publishEngineOil();
        // XMSN OIL PRESS is a different oil circuit. There is no modeled
        // transmission-pressure sensor here; never drive that lamp from engine PSI.
    }
    void publishEngineOil()
    {
        static void* handles[] = {
            cockpitAPI.getParamHandle("ENG_OIL_SCHEMA"), cockpitAPI.getParamHandle("ENG_OIL_VALID"),
            cockpitAPI.getParamHandle("ENG_OIL_PRESSURE_PSI"), cockpitAPI.getParamHandle("ENG_OIL_MINIMUM_PSI"),
            cockpitAPI.getParamHandle("ENG_OIL_QUALIFIED"), cockpitAPI.getParamHandle("ENG_OIL_LOW")};
        const double values[] = {1, oilWarning.valid ? 1.0 : 0.0, oilPressure,
            EngineOilWarning::minimumPsi(N1_PCT), oilWarning.qualified ? 1.0 : 0.0, oilWarning.low ? 1.0 : 0.0};
        for (int i = 0; i < 6; ++i) cockpitAPI.setParamNumber(handles[i], values[i]);
    }
};
