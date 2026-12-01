#pragma once

#include "../stdafx.h"
#include <vector>
#include "../include/UtilityFunctions.h"
#include "../include/MatrixFunction.h"
#include "../include/GlobalParams.h"
#include "../include/GlobalData.h"
#include "../Systems/Damage.h"
#include "../Systems/FlightControls.h"

// Data tables for this aircraft
#include "NACA0015_airfoil.h"
#include "RotorReaction.h"
#include "Freewheel.h"
#include "PowerTurbineLoss.h"
#include "aero_coefficients.h"
#include "MainRotorWake.h"
#include "TailSurface.h"
#include "Profiles/FullPackageMath.h"
#include "YawDiagnostics.h"
// PROFILE_META_BEGIN
#include "Profiles/ExperimentalWakeTransport.h"
#include "SharedWakeCurvature.h"
// PROFILE_META_END
// SHADOW_LAB_BEGIN
#include "ShadowFlightLab.h"
#include "ShadowBladeLoading.h"
#include "SectionFlowObserver.h"
#ifndef AH6LENABLE_SHADOW_LAB
#define AH6LENABLE_SHADOW_LAB 1 // diagnostics only; never activates alternative physics
#endif
// SHADOW_LAB_END

#include "../EFMData.h"
#include "../Include/Cockpit/CockpitAPI.h" // Provides param handle interfacing for use in lua


#define NUM_BLADE_SEGMENTS 8
#define NUM_BLADES 5
//#define USE_LAG_DOF
static const double OmegaT = 49.7419; //main rotor nominal rotational velocity, [rad/sec] (475 RPM = 49.741884 rad/s)

class AH6LAero
{
public:
	AH6LAero(EFMData &ptr_EFMdata, AH6LDamage& ptr_Damage, FlightControls& ptr_fltCntrl);
	~AH6LAero() {}

    EFMData* p_EFMdata;
    AH6LDamage* p_Damage;
    FlightControls* p_flightControl;

	std::vector<ForceComponent> aeroForces{};
    std::vector<Vec3> aeroMoments{};


    MatrixFunction fn_CL_NACA0015{ _NACA0015_CL, _NACA0015full_Points, _NACA0015full_AoA };
    MatrixFunction fn_CD_NACA0015{ _NACA0015_CD, _NACA0015_Points, _NACA0015_AoA };

    MatrixFunction fn_Cx_Fuselage{ _CxFuse_Cx, _CxFuse_Points, _CxFuse_Alpha };
    MatrixFunction fn_Cz_Fuselage{ _CzFuse_Cz, _CzFuse_Points, _CzFuse_Alpha };
    MatrixFunction fn_Cm_Fuselage{ _CmFuse_Cm, _CmFuse_Points, _CmFuse_Alpha };
    MatrixFunction fn_Cna_Fuselage{ _CnaFuse_Cna, _CnaFuse_Points, _CnaFuse_Beta };
    MatrixFunction fn_Cnb_Fuselage{ _CnbFuse_Cnb, _CnbFuse_Points, _CnbFuse_Beta };

    MatrixFunction fn_EKFX{ _EKFX_data, _EKFX_Points, _SkewAngle };
    MatrixFunction fn_EKFZ{ _EKFZ_data, _EKFX_Points, _SkewAngle };

    MatrixFunction fn_lagDamp{ _lagDamp_data, _LagDamp_Points, _DeltDot };

    EDPARAM cockpitAPI;
    void* EFM_N2_RPM = cockpitAPI.getParamHandle("EFM_N2_RPM"); // for use in digital gauge
    void* EFM_NR_RPM = cockpitAPI.getParamHandle("EFM_NR_RPM"); // for use in digital gauge
    void* DBG_MR_THRUST_LB = cockpitAPI.getParamHandle("DBG_MR_THRUST_LB");
    void* DBG_MR_CTA = cockpitAPI.getParamHandle("DBG_MR_CTA");
    void* DBG_MR_LAMBDA = cockpitAPI.getParamHandle("DBG_MR_LAMBDA");
    void* DBG_MR_DW = cockpitAPI.getParamHandle("DBG_MR_DW");
    void* DBG_MR_MU = cockpitAPI.getParamHandle("DBG_MR_MU");
    void* DBG_MR_TORQUE = cockpitAPI.getParamHandle("DBG_MR_TORQUE");
    void* DBG_MR_CLUTCH = cockpitAPI.getParamHandle("DBG_MR_CLUTCH");
    void* DBG_MR_RET_ALPHA = cockpitAPI.getParamHandle("DBG_MR_RET_ALPHA");
    void* DBG_MR_RET_PITCH = cockpitAPI.getParamHandle("DBG_MR_RET_PITCH");
    void* DBG_MR_ADV_ALPHA = cockpitAPI.getParamHandle("DBG_MR_ADV_ALPHA");
    void* DBG_MR_ADV_PITCH = cockpitAPI.getParamHandle("DBG_MR_ADV_PITCH");
    void* DBG_MR_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_MR_ROLL_MOMENT");
    void* DBG_MR_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_MR_PITCH_MOMENT");
    void* DBG_MR_CONING = cockpitAPI.getParamHandle("DBG_MR_CONING");
    void* DBG_MR_FLAP_LON = cockpitAPI.getParamHandle("DBG_MR_FLAP_LON");
    void* DBG_MR_FLAP_LAT = cockpitAPI.getParamHandle("DBG_MR_FLAP_LAT");
    void* DBG_MR_ACCEL = cockpitAPI.getParamHandle("DBG_MR_ACCEL");
    void* DBG_MR_AERO_TORQUE = cockpitAPI.getParamHandle("DBG_MR_AERO_TORQUE");
    void* DBG_MR_ENGINE_TORQUE = cockpitAPI.getParamHandle("DBG_MR_ENGINE_TORQUE");
    void* DBG_BODY_VZ = cockpitAPI.getParamHandle("DBG_BODY_VZ");
    void* DBG_MR_BLADE_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_MR_BLADE_ROLL_MOMENT");
    void* DBG_MR_BLADE_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_MR_BLADE_PITCH_MOMENT");
    void* DBG_MR_BLADE_FORCE_X = cockpitAPI.getParamHandle("DBG_MR_BLADE_FORCE_X");
    void* DBG_MR_BLADE_FORCE_Y = cockpitAPI.getParamHandle("DBG_MR_BLADE_FORCE_Y");
    void* DBG_MR_BLADE_FORCE_Z = cockpitAPI.getParamHandle("DBG_MR_BLADE_FORCE_Z");
    void* DBG_MR_TILT_LON = cockpitAPI.getParamHandle("DBG_MR_TILT_LON");
    void* DBG_MR_TILT_LAT = cockpitAPI.getParamHandle("DBG_MR_TILT_LAT");
    void* DBG_WAKE_SHADOW_INDUCED = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_INDUCED");
    void* DBG_WAKE_SHADOW_INFLOW = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_INFLOW");
    void* DBG_WAKE_SHADOW_SKEW = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_SKEW");
    void* DBG_WAKE_SHADOW_TAIL = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_TAIL");
    void* DBG_WAKE_SHADOW_REGIME = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_REGIME");
    void* DBG_WAKE_SHADOW_HT = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_HT");
    void* DBG_WAKE_SHADOW_VT = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_VT");
    void* DBG_WAKE_SHADOW_TR = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_TR");
    void* DBG_WAKE_SHADOW_HT_X = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_HT_X");
    void* DBG_WAKE_SHADOW_HT_Z = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_HT_Z");
    void* DBG_WAKE_SHADOW_VT_X = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_VT_X");
    void* DBG_WAKE_SHADOW_VT_Z = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_VT_Z");
    void* DBG_WAKE_SHADOW_TR_X = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_TR_X");
    void* DBG_WAKE_SHADOW_TR_Z = cockpitAPI.getParamHandle("DBG_WAKE_SHADOW_TR_Z");
    void* DBG_WAKE_LEGACY_DW = cockpitAPI.getParamHandle("DBG_WAKE_LEGACY_DW");
    void* DBG_WAKE_LEGACY_INFLOW = cockpitAPI.getParamHandle("DBG_WAKE_LEGACY_INFLOW");
    void* DBG_HT_WAKE_AOA_BASE = cockpitAPI.getParamHandle("DBG_HT_WAKE_AOA_BASE");
    void* DBG_HT_WAKE_AOA = cockpitAPI.getParamHandle("DBG_HT_WAKE_AOA");
    void* DBG_HT_WAKE_MOMENT = cockpitAPI.getParamHandle("DBG_HT_WAKE_MOMENT");
    void* DBG_HT_WAKE_AOA_DELTA = cockpitAPI.getParamHandle("DBG_HT_WAKE_AOA_DELTA");
    void* DBG_HT_WAKE_VX_BASE = cockpitAPI.getParamHandle("DBG_HT_WAKE_VX_BASE");
    void* DBG_HT_WAKE_VZ_BASE = cockpitAPI.getParamHandle("DBG_HT_WAKE_VZ_BASE");
    void* DBG_HT_WAKE_VX = cockpitAPI.getParamHandle("DBG_HT_WAKE_VX");
    void* DBG_HT_WAKE_VZ = cockpitAPI.getParamHandle("DBG_HT_WAKE_VZ");
    void* DBG_VT_WAKE_BETA_BASE = cockpitAPI.getParamHandle("DBG_VT_WAKE_BETA_BASE");
    void* DBG_VT_WAKE_BETA = cockpitAPI.getParamHandle("DBG_VT_WAKE_BETA");
    void* DBG_VT_WAKE_MOMENT = cockpitAPI.getParamHandle("DBG_VT_WAKE_MOMENT");
    void* DBG_VT_WAKE_BETA_DELTA = cockpitAPI.getParamHandle("DBG_VT_WAKE_BETA_DELTA");
    void* DBG_TR_WAKE_MUX_BASE = cockpitAPI.getParamHandle("DBG_TR_WAKE_MUX_BASE");
    void* DBG_TR_WAKE_MUZ_BASE = cockpitAPI.getParamHandle("DBG_TR_WAKE_MUZ_BASE");
    void* DBG_TR_WAKE_MUX = cockpitAPI.getParamHandle("DBG_TR_WAKE_MUX");
    void* DBG_TR_WAKE_MUZ = cockpitAPI.getParamHandle("DBG_TR_WAKE_MUZ");
    void* DBG_TR_WAKE_THRUST = cockpitAPI.getParamHandle("DBG_TR_WAKE_THRUST");
    void* DBG_PITCH_RATE_DPS = cockpitAPI.getParamHandle("DBG_PITCH_RATE_DPS");
    void* DBG_AFT_AUTHORITY_PCT = cockpitAPI.getParamHandle("DBG_AFT_AUTHORITY_PCT");
    void* DBG_FUSE_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_FUSE_PITCH_MOMENT");
    void* DBG_MR_FORCE_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_MR_FORCE_PITCH_MOMENT");
    void* DBG_MR_TORQUE_REACTION = cockpitAPI.getParamHandle("DBG_MR_TORQUE_REACTION");
    void* DBG_TR_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_TR_YAW_MOMENT");
    void* DBG_TR_THRUST_SCALE = cockpitAPI.getParamHandle("DBG_TR_THRUST_SCALE");
    void* DBG_YAW_RATE_DPS = cockpitAPI.getParamHandle("DBG_YAW_RATE_DPS");
    void* DBG_MR_HUB_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_MR_HUB_PITCH_MOMENT");
    void* DBG_VT_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_VT_PITCH_MOMENT");
    void* DBG_TR_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_TR_PITCH_MOMENT");
    void* DBG_TOTAL_PITCH_MOMENT = cockpitAPI.getParamHandle("DBG_TOTAL_PITCH_MOMENT");
    void* DBG_HT_FLOW_AOA = cockpitAPI.getParamHandle("DBG_HT_FLOW_AOA");
    void* DBG_HT_RATE_AOA = cockpitAPI.getParamHandle("DBG_HT_RATE_AOA");
    void* DBG_HT_INCIDENCE = cockpitAPI.getParamHandle("DBG_HT_INCIDENCE");
    void* DBG_HT_POSTSTALL_BLEND = cockpitAPI.getParamHandle("DBG_HT_POSTSTALL_BLEND");
    void* DBG_MR_X_FORCE = cockpitAPI.getParamHandle("DBG_MR_X_FORCE");
    void* DBG_FUSE_X_FORCE = cockpitAPI.getParamHandle("DBG_FUSE_X_FORCE");
    void* DBG_HT_X_FORCE = cockpitAPI.getParamHandle("DBG_HT_X_FORCE");
    void* DBG_VT_X_FORCE = cockpitAPI.getParamHandle("DBG_VT_X_FORCE");
    void* DBG_TR_X_FORCE = cockpitAPI.getParamHandle("DBG_TR_X_FORCE");
    void* DBG_TOTAL_X_FORCE = cockpitAPI.getParamHandle("DBG_TOTAL_X_FORCE");
    void* DBG_FORWARD_IAS_KT = cockpitAPI.getParamHandle("DBG_FORWARD_IAS_KT");
    void* DBG_PARASITE_X_FORCE = cockpitAPI.getParamHandle("DBG_PARASITE_X_FORCE");
    void* DBG_MR_FORCE_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_MR_FORCE_ROLL_MOMENT");
    void* DBG_MR_FORCE_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_MR_FORCE_YAW_MOMENT");
    void* DBG_MR_HUB_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_MR_HUB_ROLL_MOMENT");
    void* DBG_MR_HUB_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_MR_HUB_YAW_MOMENT");
    void* DBG_HT_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_HT_ROLL_MOMENT");
    void* DBG_HT_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_HT_YAW_MOMENT");
    void* DBG_VT_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_VT_ROLL_MOMENT");
    void* DBG_VT_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_VT_YAW_MOMENT");
    void* DBG_TR_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_TR_ROLL_MOMENT");
    void* DBG_TR_YAW_FORCE_MOMENT = cockpitAPI.getParamHandle("DBG_TR_YAW_FORCE_MOMENT");
    void* DBG_FUSE_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_FUSE_YAW_MOMENT");
    void* DBG_TOTAL_ROLL_MOMENT = cockpitAPI.getParamHandle("DBG_TOTAL_ROLL_MOMENT");
    void* DBG_TOTAL_YAW_MOMENT = cockpitAPI.getParamHandle("DBG_TOTAL_YAW_MOMENT");
    void* DBG_FUSE_YAW_STATIC_MOMENT = cockpitAPI.getParamHandle("DBG_FUSE_YAW_STATIC_MOMENT");
    void* DBG_FUSE_YAW_DAMPING_MOMENT = cockpitAPI.getParamHandle("DBG_FUSE_YAW_DAMPING_MOMENT");
    void* DBG_YAW_EQUILIBRIUM_MOMENT = cockpitAPI.getParamHandle("DBG_YAW_EQUILIBRIUM_MOMENT");
    void* DBG_VT_INCIDENCE = cockpitAPI.getParamHandle("DBG_VT_INCIDENCE");
    void* DBG_ENGINE_GROSS_TORQUE = cockpitAPI.getParamHandle("DBG_ENGINE_GROSS_TORQUE");
    void* DBG_N2_ACCESSORY_TORQUE = cockpitAPI.getParamHandle("DBG_N2_ACCESSORY_TORQUE");
    void* DBG_ENGINE_NET_TORQUE = cockpitAPI.getParamHandle("DBG_ENGINE_NET_TORQUE");
    void* DBG_MR_AERO_LOAD_TORQUE = cockpitAPI.getParamHandle("DBG_MR_AERO_LOAD_TORQUE");
    void* DBG_TR_LOAD_TORQUE = cockpitAPI.getParamHandle("DBG_TR_LOAD_TORQUE");
    void* DBG_ROTOR_FRICTION_TORQUE = cockpitAPI.getParamHandle("DBG_ROTOR_FRICTION_TORQUE");
    void* DBG_ROTOR_NET_TORQUE = cockpitAPI.getParamHandle("DBG_ROTOR_NET_TORQUE");
    void* DBG_SHAFT_REACTION_TARGET = cockpitAPI.getParamHandle("DBG_SHAFT_REACTION_TARGET");
    void* DBG_SHAFT_REACTION_EMBEDDED = cockpitAPI.getParamHandle("DBG_SHAFT_REACTION_EMBEDDED");
    void* DBG_SHAFT_REACTION_CORRECTION = cockpitAPI.getParamHandle("DBG_SHAFT_REACTION_CORRECTION");
    void* DBG_SHAFT_REACTION_RESIDUAL = cockpitAPI.getParamHandle("DBG_SHAFT_REACTION_RESIDUAL");
    void* DBG_CLUTCH_TRANSFER_TORQUE = cockpitAPI.getParamHandle("DBG_CLUTCH_TRANSFER_TORQUE");
    void* DBG_CLUTCH_TRANSFER_IMPULSE = cockpitAPI.getParamHandle("DBG_CLUTCH_TRANSFER_IMPULSE");
    void* DBG_CLUTCH_SLIP = cockpitAPI.getParamHandle("DBG_CLUTCH_SLIP");
    void* DBG_ENGINE_ACCEL = cockpitAPI.getParamHandle("DBG_ENGINE_ACCEL");
    void* DBG_ENGINE_BALANCE_RESIDUAL = cockpitAPI.getParamHandle("DBG_ENGINE_BALANCE_RESIDUAL");
    void* DBG_ROTOR_BALANCE_RESIDUAL = cockpitAPI.getParamHandle("DBG_ROTOR_BALANCE_RESIDUAL");
    void* DBG_DRIVETRAIN_SPEED_GUARD = cockpitAPI.getParamHandle("DBG_DRIVETRAIN_SPEED_GUARD");
    void* DBG_ROTOR_BRAKE_TORQUE = cockpitAPI.getParamHandle("DBG_ROTOR_BRAKE_TORQUE");
    void* DBG_MR_CT_STANDARD = cockpitAPI.getParamHandle("DBG_MR_CT_STANDARD");
    void* DBG_MR_AXIAL_FLOW = cockpitAPI.getParamHandle("DBG_MR_AXIAL_FLOW");
    void* DBG_MR_INFLOW_RESIDUAL = cockpitAPI.getParamHandle("DBG_MR_INFLOW_RESIDUAL");
    void* DBG_MR_PURE_AERO_TORQUE = cockpitAPI.getParamHandle("DBG_MR_PURE_AERO_TORQUE");
    void* DBG_MR_NONAERO_TORQUE = cockpitAPI.getParamHandle("DBG_MR_NONAERO_TORQUE");
    void* DBG_MR_AERO_POWER = cockpitAPI.getParamHandle("DBG_MR_AERO_POWER");
    void* DBG_MR_UPFLOW = cockpitAPI.getParamHandle("DBG_MR_UPFLOW");
    void* DBG_WAKE_TARGET_INDUCED = cockpitAPI.getParamHandle("DBG_WAKE_TARGET_INDUCED");
    void* DBG_WAKE_EMPIRICAL_BLEND = cockpitAPI.getParamHandle("DBG_WAKE_EMPIRICAL_BLEND");
    void* DBG_WAKE_AXIAL_HOVER = cockpitAPI.getParamHandle("DBG_WAKE_AXIAL_HOVER");
    void* DBG_HT_WAKE_VY = cockpitAPI.getParamHandle("DBG_HT_WAKE_VY");
    void* DBG_VT_WAKE_VX = cockpitAPI.getParamHandle("DBG_VT_WAKE_VX");
    void* DBG_VT_WAKE_VY = cockpitAPI.getParamHandle("DBG_VT_WAKE_VY");
    void* DBG_VT_WAKE_VZ = cockpitAPI.getParamHandle("DBG_VT_WAKE_VZ");
    void* DBG_AERO_DENSITY = cockpitAPI.getParamHandle("DBG_AERO_DENSITY");
    void* DBG_HT_SHIELD_FACTOR = cockpitAPI.getParamHandle("DBG_HT_SHIELD_FACTOR");


    void Initialize();
    void InitializeOff();
    void InitializeOn();
    //void Release();

// PROFILE_META_BEGIN
    void updateExperimental(double engtorque);
// PROFILE_META_END

   
    void MainRotorModule();
    void FuselageModule();
    void TailRotorModule();
    void RotorDegreeOfFreedom(double engtorque);
    void publishYawObservation(const YawDiagnostics::Frame& observation,
        const FlightModelProfiles::SubstepFrame& frame);


    void setBodyStates(double ax, double ay, double az,
        double vx, double vy, double vz,
        double wind_vx, double wind_vy, double wind_vz,
        double omegadotx, double omegadoty, double omegadotz,
        double omegax, double omegay, double omegaz,
        double yaw, double pitch, double roll )
    {
        // Converting body states from DCS coordinate system to typical coordinate system,
        // add wind velocity, and convert to imperial units
        r = -omegay;// yaw rate [rad/s]
        q = omegaz;// pitch rate [rad/s]
        p = omegax;// roll rate [rad/s]
        rDot = -omegadoty;// yaw acceleration [rad/s^2]
        qDot = omegadotz;// pitch acceleration [rad/s^2]
        pDot = omegadotx;// roll acceleration [rad/s^2]
        VXB = (vx - wind_vx) * Convert::meterToFoot; // X velocity [ft/s]
        VYB = (vz - wind_vz) * Convert::meterToFoot;
        VZB = -(vy - wind_vy) * Convert::meterToFoot;
        VXBDot = ax * Convert::meterToFoot;// X acceleration [ft/s^2]
        VYBDot = az * Convert::meterToFoot;
        VZBDot = -ay * Convert::meterToFoot;

        PhiB = roll;
        ThetaB = pitch;
    }

    double getPitchDeg() const { return ThetaB * 57.29578; }
    double getRollDeg() const { return PhiB * 57.29578; }
    double getMRomega()
    {
        return Omega;
    }
    double getTRomega()
    {
        return OmegaTR;
    }
    double getN2omega()
    {
        return OmegaE;
    }
    const double getN2PCT()
    {
        return OmegaE / OmegaT * 100.0;
    }

    void setRotorBrake(float value)
    {
        isRotorBrakeEngaged = value > 0.0;
    }

private:
    //============== Overall constants ============== 
    const double FSCG{ 100 };		//Center of Gravity Fuselage Station position(longitudinal;x), [inch]
    const double WLCG{ 49.6 };		//Center of Gravity Waterline position(vertical;z), [inch]
    const double BLCG{ 0.0 };		//Center of Gravity Buttline position(lateral;y), [inch]
    //============== Control throws ====================
    const double CollectiveRange{ 19.0 };	// collective pitch travel, [deg] (full down = CollectiveMin)
    const double CollectiveMin{ 2.0 };		// collective pitch at full down, [deg]
	const double LatCyclicMax{ 12.0 };		// lateral cyclic travel each side, [deg]
	const double LongCyclicMax{ 16.0 };		// longitudinal cyclic travel each side, [deg]

    //============== Main rotor constants ============== 
    const double RMR{ 13.675 };				// main rotor radius, [ft] (27.35 ft diameter as in AH-6L.lua; the OH-6A had 13.167)
    const double BLMR{ 0.0 };				// buttline pos(left/right) MR, [inch]
    const double FSMR{ 100.0 };				// fuselage station MR, [inch]
    const double WLMR{ 83.0 };				// waterline MR, [inch]
    const double BMR{ 0.97 };				// MR blade tip loss factor
    const double CR{ 0.5625 };				// blade root chord, [ft]
    const double e{ 0.46 };					// MR flap hinge offset, [ft]         this affects how strong the moments are on the hub
    const double ePrime{ 1.125 };			// distance from hinge to blade start, [ft]   this affects amount of blade area  
    // Provisional flight-test hypothesis: 30 lb uniformly distributed from
    // ePrime to RMR-e, measured from the flap hinge. Not measured blade data.
    const double Ib{ 59.29282184372474 }; // hinge second mass moment, slug-ft^2
    const double Mb{ 6.685522471560888 }; // hinge first mass moment, slug-ft
    const double Wb{ 30.0 };              // blade weight, lb
    const double Theta1{ -8.0 };				//main rotor blade twist, [deg/unit radius]
    const double iS{ -3.0 * Convert::degToRad }; // MR shaft tilt, rad (negative=forward)  
    const double Kbeta{ 0.0 };				    //flapping hinge spring const, [ft lb/rad]    // this is 0 for articulated rotors
    const double KbetaDot{ 0.0 };				//flapping hinge rate damp const, [ft lb sec/rad]
    const double betaUp{ 25.0 * Convert::degToRad };   // blade flapping upper limit, [rad]
    const double betaDown{ -25.0 * Convert::degToRad };// blade flapping lower limit, [rad]
    const double KlambdaPrime{ 0.3 };			       //downwash loop filter time const, [Seconds]
    const double KfPrime{ 0.15 };			            //MR force filter time const, [Seconds]
    const double DeltaSP{ -12.0 * Convert::degToRad };	//swashplate rotation, [rad]
    //const double DeltaCD{ 0.005 };			            //blade drag coef   
    const double delt3{ 0.0 };		                // pitch-flap coupling(AKA Delta3), [rad] 
    //const double KDeltDot{ 1550.0 };	        // lag damper, [ft lb sec/rad]   this effects retreating blade stall onset
    //const double Fdelt{ 0.0 };                  // lagging hinge spring const, [ft lb/rad]
    const double deltAFT{ -0.3 };		        // blade lagging angle aft limit, [rad]
    const double deltFWD{ 0.25 };		        // blade lagging angle forward limit, [rad]


    //============== Fuselage constants =================
    const double SPF{ 26.0 };       // Plan (front) area of fuselage, [ft^2]
    const double SSF{ 60.0 };       // Side area of fuselage, [ft^2]
    const double FuselageYawRefLength{ 8.0 };// representative fuselage length for yaw-rate damping, [ft]
    // r=-DCS omega_y; negative Cnr makes applied My*omega_y non-positive.
    const double FuselageCnr{ -0.035 };// trial magnitude unchanged; corrected damping sign
    // Exposed skids, mast/head, tailboom interference, antennas, and fittings not represented by the fuselage table.
    const double ExposedParasiteCdA{ 1.5 };// equivalent drag area, [ft^2]

    //============== Tail constants =====================
    const double EKTR{ 0.0 };		// tail rotor wash factor on vert tail
    const double FSHT{ 290.0 };	    // FS horizontal tail, [inch]
    const double WLHT{ 90.0 };		// WL horizontal tail, [inch]
	const double iHT{ 2.0 };		// horz tail incidence, [deg], within reported AH-6 2-3 deg range
    const double SAHT{ 8.5 };       // Horizontal tail surface area, [ft^2] (7.5)
    const double HTStallAoA{ 15.0 };// NACA 0015 static peak-lift angle, [deg]
    const double HTPostStallBlendAoA{ 25.0 };// full blend to separated flat-plate lift, [deg]
    const double FSVT{ 286.83290715780396 };		// FS vertical tail, [inch]
    const double WLVT{ 69.451591654444385 };		// WL vertical tail, [inch]
    const double iVT{ 2.0 };          // vertical tail incidence, [deg]
    const double SAVT{ 8.2425053583119983 };         // Vertical tail surface area, [ft^2]

    //============== Tail Rotor Constants ===============
    const double BLTR{ -11.0 };			//buttline TR(y pos), [in]
    const double FSTR{ 292.0 };			// fuselage station(x pos) TR, [in]
    const double WLTR{ 54.1 };			//waterline(height) pos, [in]
    const double OmegaTR_T{ 297.2 };	//TR nominal rotational speed, [rad/sec] (297.2 = 2838rpm)
    const int bNTR{ 2 };				//number of TR blades
    const double cTR{ 0.4 };			//TR blade chord, [ft]
    const double RTR{ 2.375 };			//TR radius, [ft]
    const double aTR{ 5.6 };			//tail rotor blade lift curve slope, [1/rad]
    const double BTR{ 0.94 };			//TR blade tip loss factor
    const double KTRBLK{ 0.94 };			//fin-tail blockage factor ***estimate
    const double GammaTR{ 90.0 * Convert::degToRad };	//tail rotor cant(tilt) angle from up, [rad]
    const double Delt3TR{ 43.0 * Convert::degToRad };	//TR blade hinge skew angle, [rad]
    const double Theta1TR{ -8.0 };		//TR blade twist, [deg]
    const double DragTR{ 1.3 };         // Tail Rotor Drag coefficient
    // Calibrated to place the full-fuel, no-payload hover anti-torque equilibrium near mid-pedal
    // after the gearbox torque-reaction model is enabled.
    const double TailRotorThrustScale{ 1.0 };
    const double da0overdT{ 0.00129 };	// rate of change of cone angle, [deg/lb]
    const double KlambdaPrimeTR{ 0.1 };			//downwash loop filter const
    const double CdoTR{ 0.010 };				//TR blade profile drag coefficient, used for TR profile power ***estimate
    const double TRVisualOmegaMax{ 37.7 };		//visual TR spin rate at 100% rpm, [rad/s] (~6 rev/s, real 47 rev/s aliases against frame rate)

    //============== Gearbox Constants ==================
    // Five blade shaft-axis inertias (parallel-axis theorem) plus a provisional
    // 25 slug-ft^2 for hub/other rotor-side components; not measured values.
    const double JMR = 353.2040234350718;
    const double JE = 150.0;// legacy N2 inertia reflected to MR speed, [slug-ft^2]; calibration pending




    //MR module variable setup
    double Omega = 0.0;			         //current MR speed [rad/sec].  to disable rotor DOF set to OmegaT
    double OmegaDot = 0.0;		         //MR acceleration [rad/s^2].   to disable rotor DOF set to 0
    double XI = 0.0;                     //hinge offset normalized
    double XIPrime = 0.0;                //spar length
    double PsiMR = 0.0;                 //whole rotor rotation, -pi to pi [rad]
    double bladeMomentSumRoll = 0.0;    //one-revolution applied blade moment accumulator, [ft-lb*s]
    double bladeMomentSumPitch = 0.0;   //one-revolution applied blade moment accumulator, [ft-lb*s]
    double bladeMomentTime = 0.0;       //one-revolution applied blade moment duration, [s]
    double bladeMomentLastPsi = 0.0;    //last rotor azimuth used to detect a completed revolution, [rad]
    double bladeMomentAverageRoll = 0.0;//completed-revolution applied blade roll moment, [ft-lb]
    double bladeMomentAveragePitch = 0.0;//completed-revolution applied blade pitch moment, [ft-lb]
    double bladeForceSumX = 0.0;        //one-revolution applied blade force accumulator, [lb*s]
    double bladeForceSumY = 0.0;
    double bladeForceSumZ = 0.0;
    double bladeForceAverageX = 0.0;    //completed-revolution applied blade force, body axis [lb]
    double bladeForceAverageY = 0.0;
    double bladeForceAverageZ = 0.0;
    double bladeForcePitchMomentSum = 0.0;// one-revolution applied blade pitch moment accumulator, [ft-lb*s]
    double bladeForcePitchMomentAverage = 0.0;// completed-revolution applied blade pitch moment, DCS body Z axis [ft-lb]
    double bladeForceYawMomentSum = 0.0;// one-revolution applied blade yaw moment accumulator, [ft-lb*s]
    double bladeForceYawMomentAverage = 0.0;// completed-revolution applied blade yaw moment, DCS body Y axis [ft-lb]
    double mainRotorHubPitchMoment = 0.0;// direct DCS body Z moment, [ft-lb]
    double horizontalTailPitchMoment = 0.0;// DCS body Z force moment, [ft-lb]
    double verticalTailPitchMoment = 0.0;// DCS body Z force moment, [ft-lb]
    double fuselagePitchMoment = 0.0;// direct DCS body Z moment, [ft-lb]
    double fuselageYawMoment = 0.0;// direct DCS body Y moment, [ft-lb]
    double fuselageYawStaticMoment = 0.0;// static sideslip contribution, DCS body Y [ft-lb]
    double fuselageYawDampingMoment = 0.0;// yaw-rate contribution, DCS body Y [ft-lb]
    double horizontalTailRollMoment = 0.0;// DCS body X force moment, [ft-lb]
    double horizontalTailYawMoment = 0.0;// DCS body Y force moment, [ft-lb]
    double verticalTailRollMoment = 0.0;// DCS body X force moment, [ft-lb]
    double verticalTailYawMoment = 0.0;// DCS body Y force moment, [ft-lb]
    double fuselageXForce = 0.0;// DCS body X force, [lb]
    double exposedParasiteXForce = 0.0;// DCS body X force, [lb]
    double horizontalTailXForce = 0.0;// DCS body X force, [lb]
    double verticalTailXForce = 0.0;// DCS body X force, [lb]
    double LambdaMR = 0.0;               //main rotor inflow
    double CTA = 0.0;                   //calculated at end of force calcs
    double DWMR = 0.0;                  // main rotor downwash
    MainRotorWake shadowWake{};         // candidate tier-1 wake model; telemetry-only until validated
    MainRotorWake::StationSample wakeAtHT{};
    MainRotorWake::StationSample wakeAtVT{};
    MainRotorWake::StationSample wakeAtTR{};
    double Y2[NUM_BLADE_SEGMENTS] = { 0.0 };      //segment distance to center of lift, per unit radius(0-1)
    double DeltaY[NUM_BLADE_SEGMENTS] = { 0.0 };  //segment width in unit radius(0-1)
    double Psi[NUM_BLADES] = { 0.0 };             //rad, individual blade rotation
    double SinPsi[NUM_BLADES] = { 0.0 };              // sin of rotor position
    double CosPsi[NUM_BLADES] = { 0.0 };              // cos of rotor position
    double SinBeta[NUM_BLADES] = { 0.0 };             // sin of flap angle
    double CosBeta[NUM_BLADES] = { 0.0 };             // cos of flap angle
    double SinDelt[NUM_BLADES] = { 0.0 };             // sin of lag angle
    double CosDelt[NUM_BLADES] = { 0.0 };             // cos of lag angle
    double BetaDotDot[NUM_BLADES] = { 0.0 };            //blade flapping acceleration, [rad/sec^2]
    double BetaDot[NUM_BLADES] = { 0.0 };               //blade flapping velocity, [rad/sec]
    double Beta[NUM_BLADES] = { 0.0 };                  //blade flapping angle, [rad]
    double DeltDotDot[NUM_BLADES] = { 0.0 };            //blade lag acceleration, [rad/sec^2]
    double DeltDot[NUM_BLADES] = { 0.0 };               //blade lag velocity, [rad/sec]
    double Delt[NUM_BLADES] = { 0.0 };                  //blade lagging angle, [rad]
    double UP[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment perpendicular velocity, non dimen
    double UT[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment tangential velocity, non dimen
    double UR[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment radial velocity, non dimen
    double Theta[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };       //blade segment pitch angle, [rad]
    double alphaTrans[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };  //blade function angle of attack map entry, [deg]
    double alphaSigned[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };//blade section AoA before lookup mapping, [deg]
    double CLY[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };         //blade segment lift coef
    double CDY[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };         //blade segment drag coef
    double FP[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment force perpendicular, [lb]
    double FT[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment force tangential, [lb]
    double FR[NUM_BLADES][NUM_BLADE_SEGMENTS] = { 0.0 };          //blade segment force radial, [lb]
    double FXA[NUM_BLADES] = { 0.0 };//blade aerodynamic shear forces, rotating shaft axis, [lb]
    double FYA[NUM_BLADES] = { 0.0 };//blade aerodynamic shear forces, rotating shaft axis, [lb]
    double FZA[NUM_BLADES] = { 0.0 };//blade aerodynamic shear forces, rotating shaft axis, [lb]
    double MFA[NUM_BLADES] = { 0.0 };//aerodynamic moment about flapping hinge, [ft-lb]
    double MLA[NUM_BLADES] = { 0.0 };//aerodynamic moment about lagging hinge, [ft-lb]
    double MFD[NUM_BLADES] = { 0.0 };//flap damper moment, [ft-lb]
    double MLD[NUM_BLADES] = { 0.0 };//lag damper moment, [ft-lb]
    double FXT[NUM_BLADES] = { 0.0 };//blade total shear forces, RSA, [lb]
    double FYT[NUM_BLADES] = { 0.0 };//blade total shear forces, RSA, [lb]
    double FZT[NUM_BLADES] = { 0.0 };//blade total shear forces, RSA, [lb]
    double skewAngleMR = 0.0;//MR wake skew angle, [deg]
    double XMR = 0.0;// final MR force X-axis, [lb]
    double YMR = 0.0;// final MR force Y-axis, [lb]
    double ZMR = 0.0;// final MR force Z-axis, [lb]
    double LMR = 0.0;// final MR moment roll, [ft-lb]
    double MMR = 0.0;// final MR moment pitch, [ft-lb]
    double NMR = 0.0;// final MR moment yaw, [ft-lb]

    // Fuselage module variable setup
    double alphaF_deg = 0.0;    //fuselage angle of attack, [deg]
    double PsiFdeg = 0.0;      //fuselage angle of sideslip, [deg]

    // tail module variable setup
    double EKTXU = 0.0;     //rotor wash factor on upper horizontal tail
    double EKTZU = 0.0;     //rotor wash factor on upper horizontal tail
    double KQVT = 0.0;      //dynamic pressure loss factor VT
    double TauTU = 0.0;     //time lag in wing flow reaching upper HT, [sec]
    double VZIWU = 0.0;     //wing downwash velocity at upper HT, z axis, [ft/s]
    double VYIW = 0.0;      //wing sidewash velocity at VT, y axis, [ft/s]

    // tail rotor variable setup
    double OmegaTR = 0.0;   // tail rotor rotional veloctiy [rad/s]
    double PsiTR = 0.0;     // whole rotor rotation, -pi to pi [rad]
    double TTR = 0.0;       // tail rotor thrust, [lb]
    double DWTR = 0.0;      // downwash Tail rotor, normalized 0-1 (ie 1==OmegaT * RMR)
    double LambdaTR = 0.0;  //tail rotor inflow, normalized 0-1 (ie 1==OmegaT * RMR)
    double TRSolidity = 0.0; // solidity of TR, ie ratio of blade area to disk size


    // Body states
    double r = 0.0;// yaw rate [rad/s]
    double q = 0.0;// pitch rate [rad/s]
    double p = 0.0;// roll rate [rad/s]
    double rDot = 0.0;// yaw acceleration [rad/s^2]
    double qDot = 0.0;// pitch acceleration [rad/s^2]
    double pDot = 0.0;// roll acceleration [rad/s^2]
    double VXB = 0.0;// X velocity body axis [ft/s]
    double VYB = 0.0;// Y velocity body axis [ft/s]
    double VZB = 0.0;// Z velocity body axis [ft/s]
    double VXBDot = 0.0;// X acceleration body axis [ft/s^2]
    double VYBDot = 0.0;// Y acceleration body axis [ft/s^2]
    double VZBDot = 0.0;// Z acceleration body axis [ft/s^2]
    double PhiB = 0.0;// roll, [rad]
    double ThetaB = 0.0; // pitch, [rad]

    // Rotor Degree Of Freedom (DOF)
    double QMR = 0.0;// MR torque shaft axis, [ft-lb]
    double postTRInduced=0;
    double QMRfiltered = 0.0;// filtered MR torque, [ft-lb]
    double QTRfiltered = 0.0;// filtered TR torque as seen at the MR shaft, [ft-lb]
    double mainRotorDriveTorque = 0.0;// engine/gearbox torque transmitted to MR, [ft-lb]
    bool isClutchEngaged = true;
    double OmegaE = 0.0;//engine shaft speed (N2), [rad/sec]
    bool isRotorBrakeEngaged = false;
    double brakeOverLimitTime = 0.0;// time the rotor brake has been applied above the rotor speed limit, [s]
    double strapTime = 0.0;// time collective has been held up with the rotor brake applied and the rotor turning, [s]
    double strapDamage = 0.0;// strap pack damage from collective held up while braking, 0..1
    bool rotorWasTurning = false;// the rotor has been turning faster than a few rpm since it was last stopped
    double lastBrakeInteg = 1.0;// blade 1 integrity as left by the brake damage code last frame (repair detection)
    bool strapFailed = false;// a strap pack has let go and a blade is lost
    double brakeDamage = 0.0;// accumulated rotor / strap pack damage from brake misuse, 0..1
// PROFILE_META_BEGIN
    FlightModelProfiles::WakeLoadingTransport experimentalWakeTransport;
    SharedWakeCurvature::Model sharedWakeCurvature;
    double experimentalFinAirY=0; // r4 lateral induced AIR at fin, ft/s; Experimental only
    void ExperimentalEmpennageModule(); // r5 periodic tail polars; separate from frozen Classic
    void updateExperimentalStep(double engtorque); // r6 internal aero/drivetrain step
    void resetExperimentalSubstepDiagnostics();
    void resetExperimentalWakeTransport();
    void applyExperimentalFinWake(std::size_t firstEmpennageForce);
    void fullPackageEmpennage();
    FullPackage::V fullMRNormal{0,0,1},fullMRAirTR{};
// PROFILE_META_END
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
    ShadowModels::FlightLab flightLab;
    ShadowModels::LabInput labInput{};
    void UpdateShadowLab();
    RotorLoading::Observer bladeLoading;
    SectionFlowObserver::Observer sectionFlow;
    void UpdateBladeLoadingDiagnostics(double thrust,double pureTorque,double groundGain);
#endif
// SHADOW_LAB_END

};


