#pragma once

#include "stdafx.h"
#include "Systems/BuffetAudio.h"
#include "Systems/NativeRotorVibration.h"
#include "Systems/BuffetCameraShake.h"

// ED's API
#include "Include/Cockpit/CockpitAPI.h" // Provides param handle interfacing for use in lua
#include "include/FM/API_Declare.h"	// Provides all DCS related functions in this cpp file

// Utility headers
#include "include/ED_FM_Utility.h"		// Provided utility functions that were in the initial EFM example
#include "include/UtilityFunctions.h"

#include "include/GlobalData.h"		// Constants used throughout this DLL
#include "include/GlobalParams.h"

// Model headers
#include "EFMData.h"				// store common info from DCS in one spot
#include "Systems/Engine.h"			// Engine model functions
#include "Systems/FuelSystem.h"		// Fuel and tank usage functions
#include "Systems/Damage.h"			// damages model
#include "Systems/ElectricSystem.h"	// Generators, battery etc.
#include "Systems/FlightControls.h"
#include "Systems/CautionLights.h"
#include "FlightModel/Aero.h"		// Aerodynamic model functions
#include "Systems/OperatingLimits.h"	// VNE and exceedance tracking (OH-6A manual chapter 5)
// PROFILE_META_BEGIN
#include "FlightModel/FlightModel.h"
// PROFILE_META_END


EFM_Globals G_Params;
EDPARAM cockpitAPI;

static EFMData* EFMdata = NULL;
static FuelSystem* Fuel = NULL;
static AH6LDamage* damageModel = NULL;
static ElectricSystem* Electrics = NULL;
static FlightControls* flightControls = NULL;
static LightSystem* Lighting = NULL;
static TurboshaftEngine* Engine = NULL;
static AH6LAero* Aero = NULL;
static OperatingLimits* Limits = NULL;
static BuffetAudio::State buffetAudio;
static NativeRotorVibration::State rotorVibration;
static BuffetCameraShake::State buffetCameraShake;
// PROFILE_META_BEGIN
inline void publishFlightModelMetadata()
{
	static void* requested=cockpitAPI.getParamHandle("FM_PROFILE_REQUESTED");
	static void* active=cockpitAPI.getParamHandle("FM_PROFILE_ACTIVE");
	static void* status=cockpitAPI.getParamHandle("FM_PROFILE_STATUS");
	static void* rejected=cockpitAPI.getParamHandle("FM_PROFILE_REJECTED");
	static void* revision=cockpitAPI.getParamHandle("FM_PHYSICS_REVISION");
    // Preserve historical CSV field positions, not a runtime profile selector.
	cockpitAPI.setParamNumber(requested,FlightModel::LegacyProfileId);
	cockpitAPI.setParamNumber(active,FlightModel::LegacyProfileId);
	cockpitAPI.setParamNumber(status,1);
	cockpitAPI.setParamNumber(rejected,0);
	cockpitAPI.setParamNumber(revision,FlightModel::PhysicsRevision);
}
// PROFILE_META_END

void createHeli()
{
    buffetAudio.reset();
    rotorVibration.reset();
    buffetCameraShake.reset();
	EFMdata = new EFMData;
	Fuel = new FuelSystem(*EFMdata);
	damageModel = new AH6LDamage;
	Electrics = new ElectricSystem;
	flightControls = new FlightControls;
	Lighting = new LightSystem;
	Engine = new TurboshaftEngine(*EFMdata, *flightControls, *Electrics);
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	Engine->attachDamage(*damageModel);
	Fuel->attachDamage(*damageModel);
	Electrics->attachDamage(*damageModel);
#endif
	Aero = new AH6LAero(*EFMdata, *damageModel, *flightControls);
	Limits = new OperatingLimits;
// PROFILE_META_BEGIN
	publishFlightModelMetadata();
// PROFILE_META_END
}
void releaseHeli()
{
    buffetAudio.reset();
    rotorVibration.reset();
    buffetCameraShake.reset();
	delete EFMdata;
	delete Fuel;
	delete damageModel;
	delete Electrics;
	delete flightControls;
	delete Lighting;
	delete Engine;
	delete Aero;
	delete Limits;
	EFMdata = NULL;
	Fuel = NULL;
	damageModel = NULL;
	Electrics = NULL;
	flightControls = NULL;
	Lighting = NULL;
	Engine = NULL;
	Aero = NULL;
	Limits = NULL;
}


//This will store a parameter that can be read in LUA. Useful for transferring data between the dll and lua code
//void* TEST_mass = cockpitAPI.getParamHandle("TEST_mass");
