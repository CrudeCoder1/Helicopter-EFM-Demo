#pragma once
#include "SkidDamage.h"
#if defined(AH6L_SEPARATION_CANDIDATE)
#include "SeparationDamage.h"
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
#include "ComponentFailures.h"
#include "FuelLeaks.h"
#include "EngineAbuse.h"
#include "RotorOverspeed.h"
#include <cstring>
#endif

class AH6LDamage
{
private:

	// damage status of section in 0.01 increments. 0 is fully broken, 1 is full health
	static const int maxElem = 137;// max number of damage elements from Scripts\Aircrafts\_Common\Damage.lua
	bool isImmortal = false; // <- ignore damage
	SkidDamage skids;
#if defined(AH6L_SEPARATION_CANDIDATE)
	SeparationDamage separation;
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	static ComponentFailures::Policy componentPolicy()
	{
		ComponentFailures::Policy policy;
#if defined(AH6L_DAMAGE_CAUSES_CANDIDATE)
		policy.automaticOvertorqueFailure=true; // explicit cause-enabled WIP build only
#endif
		return policy;
	}
	ComponentFailures::State components{componentPolicy()};
	FuelLeaks::State fuelLeaks;
	EngineAbuse::State engineAbuse;
	RotorOverspeed::State rotorOverspeed;
#endif

public:

	AH6LDamage() {}
	~AH6LDamage() {}

	double elementIntegrity[maxElem]{ 0.0 }; // store each damage element 


	void init()
	{
		skids.reset();
#if defined(AH6L_SEPARATION_CANDIDATE)
		separation.reset();
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		components.reset();
		fuelLeaks.reset();
		engineAbuse.reset();
		rotorOverspeed.reset();
#endif
		for (int i = 0; i < maxElem; i++)
		{
			elementIntegrity[i] = 1.0;
		}
	}


	// Scripts\Aircrafts\_Common\Damage.lua	 for element numbers
	void onAirframeDamage(int element, double elementIntegrityFactor)
	{
		if (element >= 0 && element < maxElem && !isImmortal && std::isfinite(elementIntegrityFactor))
		{
			elementIntegrity[element] = elementIntegrityFactor;
			skids.onDamage(element, elementIntegrityFactor);
#if defined(AH6L_SEPARATION_CANDIDATE)
			separation.onDamage(element, elementIntegrityFactor);
			separation.enforce(elementIntegrity, maxElem);
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
			components.onDamage(element, elementIntegrityFactor);
			fuelLeaks.onDamage(element, elementIntegrityFactor);
			if (element == 11) elementIntegrity[11] = components.engineCoreIntegrity();
			if (element == 12) elementIntegrity[12] = components.engineCompartmentIntegrity();
#endif
			// Only repair/reinitialization can restore an already detached skid.
			for (int slot = 0; slot < 6; ++slot)
			{
				if (skids.isBroken(slot / 3)) elementIntegrity[SkidDamage::cell(slot)] = 0.0;
			}
		}
	}

	void onRepair()
	{
		skids.reset();
#if defined(AH6L_SEPARATION_CANDIDATE)
		separation.reset();
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		components.reset();
		fuelLeaks.reset();
		engineAbuse.reset();
		rotorOverspeed.reset();
#endif
		for (int i = 0; i < maxElem; i++)
		{
			elementIntegrity[i] = 1.0;
		}
	}

	bool isRepairNeeded() const
	{
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		if (components.repairNeeded()) return true;
		if (fuelLeaks.active()) return true;
		if (rotorOverspeed.wear > 0.0) return true;
#endif
		// zero is fully broken
		for (int i = 0; i < maxElem; i++)
		{
			if (elementIntegrity[i] < 1)
			{
				return true;
			}
		}
		return false;
	}

	void writeSkidDrawArgs(float* args, std::size_t count) const
	{
		skids.writeDrawArgs(args, count);
#if defined(AH6L_SEPARATION_CANDIDATE)
		separation.writeDrawArgs(args, count);
#endif
	}

	bool popSkidStructureDamage(int& element)
	{
		return skids.popStructureDamage(element);
	}

#if defined(AH6L_SEPARATION_CANDIDATE)
	bool tailSeparated() const { return separation.tailLost(); }
	bool popSeparationStructureDamage(int& element) { return separation.popStructureDamage(element); }
	void syncSeparation()
	{
		// Existing rotor-brake failure can change blade integrity internally,
		// without a DCS callback. Feed those failures through the same latch.
		if (!isImmortal)
			for (int cell = 63; cell <= 78; ++cell) separation.onDamage(cell, elementIntegrity[cell]);
		separation.enforce(elementIntegrity, maxElem);
	}
#endif

#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	const ComponentFailures::State& componentState() const { return components; }
	const FuelLeaks::State& fuelLeakState() const { return fuelLeaks; }
	bool componentProgressProtected() const { return isImmortal; }
	const EngineAbuse::State& engineAbuseState() const { return engineAbuse; }
	const RotorOverspeed::State& rotorOverspeedState() const { return rotorOverspeed; }
	void updateRotorOverspeed(double dt, double nrPct)
	{
#if defined(AH6L_DAMAGE_CAUSES_CANDIDATE)
		rotorOverspeed.update(dt, nrPct, isImmortal);
		// Separate, latched loss of coupling. Never reinterpret rotor fatigue as
		// engine-core damage or silently multiply down otherwise healthy power.
		if (!isImmortal && rotorOverspeed.failed()) components.forceDriveDisconnect();
#else
		(void)dt; (void)nrPct;
#endif
	}
	void updateEngineAbuse(double dt,double n1,double tot,bool starting,bool running)
	{
#if defined(AH6L_DAMAGE_CAUSES_CANDIDATE)
		engineAbuse.update(dt,n1,tot,starting,running,isImmortal);
		components.applyEngineAbuse(engineAbuse.wear());
#else
		(void)dt;(void)n1;(void)tot;(void)starting;(void)running;
#endif
	}
	void updateComponentEngine(double dt, double n1Pct) { components.updateEngine(dt, n1Pct, isImmortal); }
	void updateComponentDrive(double dt, double transmittedTorqueNm) { components.updateDrive(dt, transmittedTorqueNm, isImmortal); }
	bool plannedComponentFailure(const char* name)
	{
		if (!name || isImmortal) return false;
		if (std::strcmp(name, "engine_core_failure") == 0)
		{
			components.forceEngineOut();
			elementIntegrity[11] = 0.0;
		}
		else if (std::strcmp(name, "engine_oil_leak") == 0)
		{
			components.forceOilLeak();
			elementIntegrity[12] = 0.0;
		}
		else if (std::strcmp(name, "main_drive_disconnect") == 0) components.forceDriveDisconnect();
		else return false;
		return true;
	}
#endif

	void setImmortal(bool value)
	{
		isImmortal = value;
	}

};
