#pragma once
#include <algorithm>
#include "SkidDamage.h"
#include "RotorBrakeDamage.h"
#include "AerodynamicDamage.h"
#include "StructuralImpactDamage.h"
#if defined(AH6L_SEPARATION_CANDIDATE)
#include "SeparationDamage.h"
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
#include "ComponentFailures.h"
#include "FuelLeaks.h"
#include "EngineAbuse.h"
#include "RotorOverspeed.h"
#include "../Diagnostics/DamageCallbacks.h"
#include <cstring>
#endif

class AH6LDamage
{
private:

	// damage status of section in 0.01 increments. 0 is fully broken, 1 is full health
	static const int maxElem = 137;// max number of damage elements from Scripts\Aircrafts\_Common\Damage.lua
	bool isImmortal = false; // <- ignore damage
	SkidDamage skids;
	RotorBrakeDamage::State rotorBrake;
	StructuralImpactDamage::State structuralImpact;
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
	DamageCallbacks::State hostCallbacks;
	static_assert(maxElem == DamageCallbacks::CellCount, "Host callback accounting must match cell admission bounds");
#endif

public:

	AH6LDamage() {}
	~AH6LDamage() {}

	double elementIntegrity[maxElem]{ 0.0 }; // store each damage element 


	void init()
	{
		skids.reset();
		rotorBrake.reset();
		structuralImpact.reset();
#if defined(AH6L_SEPARATION_CANDIDATE)
		separation.reset();
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		components.reset();
		fuelLeaks.reset();
		engineAbuse.reset();
		rotorOverspeed.reset();
		hostCallbacks.reset();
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
			// Damage callbacks cannot heal a previous hit or amplify blade loads.
			// Only explicit repair/initialization restores integrity.
			elementIntegrityFactor = std::min(elementIntegrity[element], std::clamp(elementIntegrityFactor, 0.0, 1.0));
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
		rotorBrake.reset();
		structuralImpact.reset();
#if defined(AH6L_SEPARATION_CANDIDATE)
		separation.reset();
#endif
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		components.reset();
		fuelLeaks.reset();
		engineAbuse.reset();
		rotorOverspeed.reset();
		hostCallbacks.reset();
#endif
		for (int i = 0; i < maxElem; i++)
		{
			elementIntegrity[i] = 1.0;
		}
	}

	bool isRepairNeeded() const
	{
		if (structuralImpact.tailWear > 0 || structuralImpact.skidWear[0] > 0 || structuralImpact.skidWear[1] > 0) return true;
		if (rotorBrake.repairNeeded()) return true;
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

	const RotorBrakeDamage::State& rotorBrakeState() const { return rotorBrake; }
	const StructuralImpactDamage::State& impactState() const { return structuralImpact; }
	bool suspensionFeedback(int index, double force, double compression=0, double integrity=1) {
		return structuralImpact.feedback(index, force, compression, integrity);
	}
	void rejectedSuspensionFeedback(int reason) { structuralImpact.rejectFeedback(reason); }
	void updateStructuralImpact(double dt, const GroundImpact::Motion& motion={}, double now=-1)
	{
#if defined(AH6L_DAMAGE_CAUSES_CANDIDATE)
		structuralImpact.update(dt, {{elementIntegrity[35], elementIntegrity[36]}}, elementIntegrity[55], isImmortal,motion,true,now);
		if (!isImmortal) {
			// Internal impact failures go through exactly the same latches/events
			// as host damage. Permanent set is retained in the policy index; the
			// native skid remains intact until full side failure.
			for (int side=0;side<2;++side)
				if (structuralImpact.skidWear[side] >= 1) onAirframeDamage(35 + side, 0);
			if (structuralImpact.tailWear >= 1) onAirframeDamage(55, 0);
		}
#else
		structuralImpact.update(dt, {{elementIntegrity[35], elementIntegrity[36]}}, elementIntegrity[55], isImmortal,motion,false,now);
#endif
	}
	void updateRotorBrake(double dt, double rpm, bool engaged, double collective)
	{
		rotorBrake.update(dt, rpm, engaged, collective, isImmortal);
		if (!isImmortal && rotorBrake.repairNeeded())
			for (int blade = 0; blade < 5; ++blade)
				// Distributed brake wear must still affect the full blade when
				// section health (rather than the centre alone) drives its loads.
				// A strap failure loses the attachment and cascades outward.
				for (int section = 0; section < 3; ++section)
					onAirframeDamage(64 + blade * 3 + section, rotorBrake.bladeIntegrityLimit(blade));
	}

	std::array<double, 4> tailSurfaceIntegrity() const
	{
		if (elementIntegrity[55] <= 0) return {{0, 0, 0, 0}};
		// No separate endplate cells: they belong to the stabilizer, not fin.
		return {{elementIntegrity[100], elementIntegrity[57], elementIntegrity[100], elementIntegrity[100]}};
	}
	bool tailDriveConnected() const { return elementIntegrity[55] > 0 && elementIntegrity[56] > 0; }
	double tailRotorBladeIntegrity() const
	{
		return elementIntegrity[55] > 0 ? (elementIntegrity[79] + elementIntegrity[81]) * .5 : 0;
	}
	double mainBladeSectionIntegrity(int blade, double inner, double outer, double liftingRoot) const
	{
		if (blade < 0 || blade >= 5 || elementIntegrity[63] <= 0) return 0;
		const int root = 64 + blade * 3;
		return AerodynamicDamage::spanIntegrity(inner, outer, liftingRoot,
			{{elementIntegrity[root], elementIntegrity[root + 1], elementIntegrity[root + 2]}});
	}
	double mainBladeMinimumIntegrity(int blade) const
	{
		if (blade < 0 || blade >= 5) return 0;
		const int root = 64 + blade * 3;
		return std::min({elementIntegrity[63], elementIntegrity[root], elementIntegrity[root + 1], elementIntegrity[root + 2]});
	}

	// Structural reporting only: equal-weight declared sections, bounded by hub/
	// boom integrity. Not aerodynamic efficiency, remaining mass or a life model.
	// Engine-side drive disconnection must not report physically destroyed blades.
	double mainRotorIntegrity() const
	{
		double total = 0.0;
		for (int cell = 64; cell <= 78; ++cell) total += elementIntegrity[cell];
		return std::min(elementIntegrity[63], total / 15.0);
	}
	double tailRotorIntegrity() const
	{
		return std::min(elementIntegrity[55], (elementIntegrity[79] + elementIntegrity[81]) * .5);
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
	DamageCallbacks::State& callbackState() { return hostCallbacks; }
	void onHostDamage(int element,double integrity,double now)
	{
		const bool validCell=element>=0&&element<maxElem;
		const double before=validCell?elementIntegrity[element]:0;
		onAirframeDamage(element,integrity);
		hostCallbacks.record(element,integrity,before,validCell?elementIntegrity[element]:0,isImmortal,now);
	}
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
		if (std::strcmp(name, "engine_core_failure") == 0 || std::strcmp(name, "engfail") == 0)
		{
			components.forceEngineOut();
			elementIntegrity[11] = 0.0;
		}
		else if (std::strcmp(name, "engine_oil_leak") == 0)
		{
			components.forceOilLeak();
			elementIntegrity[12] = 0.0;
		}
		// Historical mission-editor IDs remain accepted. "rotor" means loss of
		// engine coupling, not a rotor seizure or invented physical separation.
		else if (std::strcmp(name, "main_drive_disconnect") == 0 || std::strcmp(name, "rotor") == 0) components.forceDriveDisconnect();
		else return false;
		return true;
	}
#endif

	void setImmortal(bool value)
	{
		isImmortal = value;
	}

};
