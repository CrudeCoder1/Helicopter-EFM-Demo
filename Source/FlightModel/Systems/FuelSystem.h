#pragma once
#include <iterator>
#include <string>
#include <algorithm>
#include <cmath>
#include <vector>
 
 // using JP-8 fuel @6.7lb/gallon
 // 
// TODO: add 2nd aux tank logic

class FuelTank
{
private:
	double capacity = 0.0; // max capacity of tank [kg]
	Vec3 position;// for weight and balance
public:	
	double currentFuel = 0.0; // amount of fuel currently in tank [kg]

	FuelTank(double maxCapacity = 0, double posX = 0, double posY = 0, double posZ = 0)
		: capacity(maxCapacity)
		, position(posX, posY, posZ)
	{}
	~FuelTank() {}

	// add what is possible, return remaining if full
	double addFuel(const double addition)
	{
		if (!std::isfinite(addition) || addition <= 0) return 0;
		double space = capacity - currentFuel;
		if (space < addition)
		{
			currentFuel = capacity; // set to max
			return (addition - space); // overflow
		}
		currentFuel += addition;
		return 0.0;
	}

	double decFuel(const double decrement)
	{
		if (!std::isfinite(decrement) || decrement <= 0) return 0;
		const double removed = std::min(currentFuel, decrement);
		currentFuel -= removed;
		return decrement - removed;
	}

};

class FuelSystem
{
private:
	EDPARAM cockpitAPI;

	bool isUnlimitedFuel = false;
	bool isIdleCutoff = false; // true means no fuel flow
	float auxValvePos = 0;
	bool shutoffValveOpen = true;
	bool pumpSwitchOn = false;
	double feedVoltage = 0;

	FuelTank MainTank{ 401 / Convert::kg_to_lb };
	FuelTank AftTank{ 412 / Convert::kg_to_lb };// aux tank #1

	const double fuelCautionAmt = 80.0 * Convert::lb_to_kg;// caution light threshold
	const double Fuel_transferRate_kgs = 197.0/3600.0;//manual says 65gal/hr == 435lb/hr == 197kg/hr

	EFMData* p_EFMdata;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	AH6LDamage* p_Damage = nullptr;
	double leakRate[2]{}, leakedFuel[2]{};
	double observationSequence = 0;
	void resetFuelObservation()
	{
		leakRate[0]=leakRate[1]=leakedFuel[0]=leakedFuel[1]=0;
		publishFuelObservation(0,false); // no valid simulation-step sample yet
	}
	void publishFuelObservation(double dt, bool stepValid)
	{
		static const char* const fuelNames[] = {
			"SCHEMA", "SEQ", "SNAPSHOT_VALID", "TIME_S", "DT_S", "MAIN_KG", "AFT_KG",
			"MAIN_LEVEL", "AFT_LEVEL", "MAIN_LEAK_KG_S", "AFT_LEAK_KG_S",
			"MAIN_LOST_KG", "AFT_LOST_KG", "UNLIMITED", "PROTECTED"
		};
		static void* handles[std::size(fuelNames)]{};
		if (!handles[0]) for (std::size_t i=0;i<std::size(fuelNames);++i)
			handles[i]=cockpitAPI.getParamHandle((std::string("AH6L_FUEL_")+fuelNames[i]).c_str());
		double values[] = {1,++observationSequence,stepValid&&p_Damage?1.0:0.0,p_EFMdata->time,dt,
			MainTank.currentFuel,AftTank.currentFuel,
			p_Damage?static_cast<double>(p_Damage->fuelLeakState().severity(0)):0,
			p_Damage?static_cast<double>(p_Damage->fuelLeakState().severity(1)):0,
			leakRate[0],leakRate[1],leakedFuel[0],leakedFuel[1],isUnlimitedFuel?1.0:0.0,
			p_Damage&&p_Damage->componentProgressProtected()?1.0:0.0};
		static_assert(std::size(values)==std::size(fuelNames),"Fuel observation schema mismatch");
		for (double& value:values) if (!std::isfinite(value) || value<0) {value=0;values[2]=0;}
		if (MainTank.currentFuel>401/Convert::kg_to_lb || AftTank.currentFuel>412/Convert::kg_to_lb) values[2]=0;
		cockpitAPI.setParamNumber(handles[1],-observationSequence);
		for (std::size_t i=0;i<std::size(values);++i) if (i!=1) cockpitAPI.setParamNumber(handles[i],values[i]);
		cockpitAPI.setParamNumber(handles[1],observationSequence);
	}
	double updateLeakingFuel(double dt)
	{
		const auto& leaks=p_Damage->fuelLeakState();
		const bool protectedFuel=isUnlimitedFuel || p_Damage->componentProgressProtected();
		const auto main=FuelLeaks::drain(MainTank.currentFuel,401/Convert::kg_to_lb,dt,leaks.severity(0),0,protectedFuel);
		const auto aft=FuelLeaks::drain(AftTank.currentFuel,412/Convert::kg_to_lb,dt,leaks.severity(1),1,protectedFuel);
		MainTank.currentFuel=main.remaining_kg;
		AftTank.currentFuel=aft.remaining_kg;
		leakRate[0]=main.rate_kgS; leakRate[1]=aft.rate_kgS;
		leakedFuel[0]+=main.lost_kg; leakedFuel[1]+=aft.lost_kg; // leaks ONLY, not burn/transfer/venting
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_MAIN_KG_S"),main.rate_kgS);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_AFT_KG_S"),aft.rate_kgS);
		return main.lost_kg + aft.lost_kg;
	}
#endif

	void* MainFuelTank_lb = cockpitAPI.getParamHandle("MainFuelTank_lb");
	void* AftFuelTank_lb = cockpitAPI.getParamHandle("AftFuelTank_lb");
	void* FuelPumpOn = cockpitAPI.getParamHandle("FUEL_PUMP_ON");
	void* FuelFeedAvailable = cockpitAPI.getParamHandle("FUEL_FEED_AVAILABLE");

public:
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	void attachDamage(AH6LDamage& damage) { p_Damage=&damage; }
#endif
	bool isFuelFlow = false;
	std::vector<double> fuelMassDelta{};

	FuelSystem(EFMData& ptr_EFMdata)
		: p_EFMdata(&ptr_EFMdata) 
		{}
	~FuelSystem() {}

	void initCold()
	{
		pumpSwitchOn = false; feedVoltage = 0; auxValvePos = 0; shutoffValveOpen = true;
		fuelMassDelta.clear();
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		resetFuelObservation();
#endif
		isIdleCutoff = true;
		prepareFeed(feedVoltage);
		fuelMassDelta.push_back(MainTank.currentFuel);
		fuelMassDelta.push_back(AftTank.currentFuel);
	}
	void initHot()
	{
		pumpSwitchOn = true; feedVoltage = 28; auxValvePos = 0; shutoffValveOpen = true;
		fuelMassDelta.clear();
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		resetFuelObservation();
#endif
		isIdleCutoff = false;
		prepareFeed(feedVoltage);
		fuelMassDelta.push_back(MainTank.currentFuel);
		fuelMassDelta.push_back(AftTank.currentFuel);
	}


	// is low fuel indication
	bool isLowFuel() const
	{
		return getInternalFuel() <= fuelCautionAmt;		
	}

	// called on initialization and on refueling
	void setInternalFuel(const double fuel_kg) // <- in kg
	{
		if (!std::isfinite(fuel_kg) || fuel_kg < 0) return;
		MainTank.currentFuel = 0;
		refuelAdd(fuel_kg);
	}

	void setExternalFuel(int station, double fuel, double x, double y, double z)
	{
		if (station == 2 && std::isfinite(fuel) && fuel >= 0 && fuel <= 412 / Convert::kg_to_lb)
		{
			if (fuel < AftTank.currentFuel)
			{
				fuelMassDelta.push_back(-(AftTank.currentFuel - fuel));
			}
			AftTank.currentFuel = fuel;
		}
	}

	// total internal fuel in kg
	double getInternalFuel() const
	{
		return MainTank.currentFuel;
	}

	// total external fuel in kg
	double getExternalFuel() const
	{
		return AftTank.currentFuel;
	}

	void refuelAdd(const double fuel_kg) // <- in kg
	{	// distribute fuel to each tank
		double addition = fuel_kg;
		addition = MainTank.addFuel(addition);
		//addition = AftTank.addFuel(addition);
	}

	void setThrottle(float value)
	{
		if (std::isfinite(value)) isIdleCutoff = value < -0.2;
	}

	// Supply is independent of unlimited-quantity and invulnerability settings.
	// No invented pressure reservoir or delay: this is a procedural feed gate.
	void prepareFeed(double busVoltage)
	{
		feedVoltage = std::isfinite(busVoltage) ? busVoltage : 0;
		isFuelFlow = MainTank.currentFuel > 0 && !isIdleCutoff && shutoffValveOpen
			&& pumpSwitchOn && feedVoltage >= 18.0;
		cockpitAPI.setParamNumber(FuelPumpOn, pumpSwitchOn ? 1.0 : 0.0);
		cockpitAPI.setParamNumber(FuelFeedAvailable, isFuelFlow ? 1.0 : 0.0);
	}

	void setUnlimitedFuel(bool status)
	{
		isUnlimitedFuel = status;
	}

	double transferFuel(double dt)
	{
		if (!std::isfinite(dt) || dt <= 0 || dt > 3600) return 0;
		const double transferAmt = std::min(AftTank.currentFuel, Fuel_transferRate_kgs * dt);
		const double vented = MainTank.addFuel(transferAmt);
		AftTank.decFuel(transferAmt); // includes the last partial transfer, never strands a residual
		return vented;
	}

	void setCommand(int command, const float value)
	{
		if (!std::isfinite(value)) return;
		switch (command)
		{
			case (int)device_commands::AuxHandle:
				if (value == -1 || value == 0 || value == 1) auxValvePos = value;
				break;
			case (int)device_commands::FuelShutoffSw:
				if (value == 0 || value == 1) shutoffValveOpen = value == 0;
				break;
			case (int)device_commands::FuelPumpSw:
				if (value == 0 || value == 1) pumpSwitchOn = value == 1;
				break;
		}
	}


	void update(const double FF_kgHr, const double dt)
	{
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		leakRate[0]=leakRate[1]=0;
	#endif
		if(!std::isfinite(dt) || dt<=0.0 || dt>3600.0 || !std::isfinite(FF_kgHr) || FF_kgHr<0.0) {
			#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
			publishFuelObservation(dt,false);
			#endif
			return;
		}
		prepareFeed(feedVoltage);
		const bool supplied = isFuelFlow;
		double fuelFlow_KgS = FF_kgHr / 3600.0;//fuel flow [Kg/s]
		double fuelBurnPerFrame_kg = fuelFlow_KgS * dt;
		if (isUnlimitedFuel || !supplied)
		{
			fuelBurnPerFrame_kg = 0.0;
		}

#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_MAIN_KG_S"),0.0);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_AFT_KG_S"),0.0);
	#endif
		// The module carries only the AFT auxiliary. FWD remains an unconnected
		// selector position, never a second path to the same tank. Cockpit arg152
		// is +1 physically AFT, -1 physically FWD; keep that sign through dispatch.
		double lost = auxValvePos == 1 ? transferFuel(dt) : 0;
		const double burned = std::min(MainTank.currentFuel, fuelBurnPerFrame_kg);
		MainTank.decFuel(burned);
		lost += burned;
	#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		if(p_Damage && p_Damage->fuelLeakState().active()) lost += updateLeakingFuel(dt);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_MAIN_LEVEL"),p_Damage ? static_cast<int>(p_Damage->fuelLeakState().severity(0)) : 0);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_FUEL_AFT_LEVEL"),p_Damage ? static_cast<int>(p_Damage->fuelLeakState().severity(1)) : 0);
#endif

		if (lost > 0) fuelMassDelta.push_back(-lost); // actual burn + vent + damage leakage, exactly once
		prepareFeed(feedVoltage);

		G_Params.cautionLight[CL_FuelLow] = isLowFuel();

		cockpitAPI.setParamNumber(AftFuelTank_lb, AftTank.currentFuel * Convert::kg_to_lb);
		cockpitAPI.setParamNumber(MainFuelTank_lb, MainTank.currentFuel * Convert::kg_to_lb);
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		publishFuelObservation(dt,true);
#endif
	}

};
