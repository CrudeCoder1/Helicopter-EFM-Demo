#include "Aero.h"
#include "R13Physics.h"
#include "../include/PostR14Math.h"
#include "BladeForceGuard.h"

//!!!!!!!!!!! TODO bugs/missing stuff: !!!!!!!!!!!!
//rotor wash factors

/// Helicopter flight model using blade element analysis
/// Source Data: 
/// 1) NASA TM-78629 (RSRA) -for math model equations
/// 2) NASA TM-88360 for clutch model
/// 3) NASA CR-166309 (GenHel) -similar to RSRA with small variations
/// 4) Helicopter Flight Dynamics by Gareth Padfield 3rd Edition -for generalized fuselage data
/// 5) Aerodynamic Tests of an Operational OH-6A Helicopter in the Ames Wind Tunnel -for specific Convert to OH-6
/// 6) NASA CR-3144 for specific constants to OH-6/AH-6
/// 
/*
Force and velocity units are imperial, angle units are in both radians and degrees.
All variables should be labeled with units denoted by brackets [unit].

Shaft axis is body axis with rotor shaft tilt (typically ~3deg forward).
Blade span axis is the local axis to each blade and
includes tangential, radial, and perpendicular components.
*/

AH6LAero::AH6LAero(EFMData& ptr_EFMdata, AH6LDamage& ptr_Damage, FlightControls& ptr_fltCntrl)
	: p_EFMdata(&ptr_EFMdata)
	, p_Damage(&ptr_Damage)
	, p_flightControl(&ptr_fltCntrl)
{
	Initialize();
}


// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
void AH6LAero::UpdateShadowLab()
{
	const auto& values=flightLab.update(labInput);
	static std::array<void*,ShadowModels::Count> handles{};
	if(!handles[0])for(int i=0;i<ShadowModels::Count;++i)
		handles[i]=cockpitAPI.getParamHandle(ShadowModels::diagnosticNames()[i]);
	for(int i=0;i<ShadowModels::Count;++i)cockpitAPI.setParamNumber(handles[i],values[i]);
}
#endif
// SHADOW_LAB_END
void AH6LAero::Initialize()
{
	//blade segment measurements
	XI = e / RMR;//hinge offset normalized to unit radius
	XIPrime = ePrime / RMR;//spar length, unit radius
	Y2[0] = sqrt(((1.0 - pow(XI + XIPrime, 2)) / (2.0 * NUM_BLADE_SEGMENTS)) + pow(XI + XIPrime, 2)) - XI;//1st segment distance
	double YINB[NUM_BLADE_SEGMENTS] = { 0.0 };//distance to inboard end of segment from centerline, unit radius
	double YOUTB[NUM_BLADE_SEGMENTS] = { 0.0 };//distance to outboard end of segment from centerline, unit radius
	YINB[0] = sqrt(pow(XI + Y2[0], 2) - (1.0 - pow(XI + XIPrime, 2)) / (2.0 * NUM_BLADE_SEGMENTS));
	YOUTB[0] = sqrt(pow(XI + Y2[0], 2) + (1.0 - pow(XI + XIPrime, 2)) / (2.0 * NUM_BLADE_SEGMENTS));
	DeltaY[0] = YOUTB[0] - YINB[0];
	
	for (int s = 1; s < NUM_BLADE_SEGMENTS; s++)
	{
		Y2[s] = sqrt(((1.0 - pow(XI + XIPrime, 2)) / NUM_BLADE_SEGMENTS) + pow(XI + Y2[s - 1], 2)) - XI;//2-nS segment distance
		YINB[s] = sqrt(pow(XI + Y2[s], 2) - (1.0 - pow(XI + XIPrime, 2)) / (2.0 * NUM_BLADE_SEGMENTS));
		YOUTB[s] = sqrt(pow(XI + Y2[s], 2) + (1.0 - pow(XI + XIPrime, 2)) / (2.0 * NUM_BLADE_SEGMENTS));
		DeltaY[s] = YOUTB[s] - YINB[s];
	}
	//cy mean chord of segment 

	TRSolidity = bNTR * cTR / (M_PI * RTR);
}
	
void AH6LAero::InitializeOff()
{
// PROFILE_META_BEGIN
	resetExperimentalWakeTransport();
	sharedWakeCurvature.reset();
// PROFILE_META_END
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
	flightLab.reset();labInput={};
	bladeLoading.reset();
	sectionFlow.reset();
#endif
// SHADOW_LAB_END
	Omega = 0.0;
	OmegaE = 0.0;
	OmegaDot = 0.0;
	mainRotorDriveTorque = 0.0;
	isClutchEngaged = false;
	QMRfiltered = QTRfiltered = postTRInduced = 0.0;
	LambdaMR = -0.0008;
	CTA = 0.00001;
	DWMR = 0.0008;
	shadowWake.reset(DWMR);
}

void AH6LAero::InitializeOn()
{
// PROFILE_META_BEGIN
	resetExperimentalWakeTransport();
	sharedWakeCurvature.reset();
// PROFILE_META_END
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
	flightLab.reset();labInput={};
	bladeLoading.reset();
	sectionFlow.reset();
#endif
// SHADOW_LAB_END
	Omega = OmegaT;
	OmegaE = OmegaT;
	OmegaDot = 0.0;
	mainRotorDriveTorque = 0.0;
	isClutchEngaged = false;
	QMRfiltered = QTRfiltered = postTRInduced = 0.0;
	LambdaMR = 0.022;
	CTA = -0.0005;
	DWMR = -0.022;
	shadowWake.reset(DWMR);
}




// TODO:  
// check control input pitch amounts
void AH6LAero::MainRotorModule()
{
	double ThetaCUFF = p_flightControl->CollectiveInput * CollectiveRange + CollectiveMin;//impressed MR collective pitch, [deg]
	double A1S = p_flightControl->rollOutput * LatCyclicMax;//total lat cyclic input, -8 to 8 [deg]
	double B1S = p_flightControl->pitchOutput * LongCyclicMax;//total long cyclic input, [deg]
	cockpitAPI.setParamNumber(DBG_PITCH_RATE_DPS, q * Convert::radToDeg);
	cockpitAPI.setParamNumber(DBG_YAW_RATE_DPS, r * Convert::radToDeg);
	cockpitAPI.setParamNumber(DBG_AFT_AUTHORITY_PCT, (1.0 + p_flightControl->pitchOutput) * 50.0);
	double bladeRollMoment = 0.0;
	double bladePitchMoment = 0.0;
	double bladeForceX = 0.0;
	double bladeForceY = 0.0;
	double bladeForceZ = 0.0;
	double bladeForcePitchMoment = 0.0;
	double bladeForceYawMoment = 0.0;
	double hingeRollMoment = 0.0;
	double hingeYawMoment = 0.0;
	BladeForceGuard::Blade bladeForces[NUM_BLADES]{};


	double Weight = p_EFMdata->mass_kg * Convert::kg_to_lb;
	double Wbd = Weight - NUM_BLADES * Wb;//aircraft weight without rotor blades, [lb]
	double FSCGB = (FSCG * Weight - NUM_BLADES * FSMR * Wb) / Wbd;//COG FS without blades, [in]
	double WLCGB = (WLCG * Weight - NUM_BLADES * WLMR * Wb) / Wbd;//COG WL without blades, [in]
	double BLCGB = (BLCG * Weight - NUM_BLADES * BLMR * Wb) / Wbd;//COG BL without blades, [in]
	double lMR = (FSCGB - FSMR) / 12.0;//MR moment arm, x axis, [ft]
	double bMR = (BLCGB - BLMR) / 12.0;//MR moment arm, y axis, [ft]
	double hMR = (WLCGB - WLMR) / 12.0;//MR moment arm, z axis, [ft]

	// body translational accelerations at the rotor hub
	double VXHDot = VXBDot - r * VYB + q * VZB - lMR * (q * q + r * r) + bMR * (p * q - rDot) + hMR * (p * r + qDot) + Convert::gravity_fts2 * sin(ThetaB);
	double VYHDot = VYBDot - p * VZB + r * VXB + lMR * (p * q + rDot) - bMR * (p * p + r * r) + hMR * (q * r - pDot) - Convert::gravity_fts2 * sin(PhiB) * cos(ThetaB);
	double VZHDot = VZBDot - q * VXB + p * VYB + lMR * (p * r - qDot) + bMR * (q * r + pDot) - hMR * (p * p + q * q) - Convert::gravity_fts2 * cos(PhiB) * cos(ThetaB);

	// body translational velocities at the rotor hub
	double MuXH = (VXB + q * hMR - r * bMR) / (OmegaT * RMR);//x body axis velocity at MR hub, non dimensionalized
	double MuYH = (VYB - p * hMR + r * lMR) / (OmegaT * RMR);//y body axis velocity at MR hub, non dimensionalized
	double MuZH = (VZB - q * lMR + p * bMR) / (OmegaT * RMR);//z body axis velocity at MR hub, non dimensionalized

	//body axis to shaft axis transformation
	double VXSDot = VXHDot * cos(iS) - VZHDot * sin(iS);	//MR x shaft axis acceleration, [ft/sec^2]
	double VYSDot = VYHDot;									//MR y shaft axis acceleration, [ft/sec^2]
	double VZSDot = VXHDot * sin(iS) + VZHDot * cos(iS);	//MR z shaft axis acceleration, [ft/sec^2]
	double pDotS = pDot * cos(iS) - rDot * sin(iS);			//shaft axis roll acceleration, [rad/sec^2]
	double qDotS = qDot;									//shaft axis pitch acceleration, [rad/sec^2]
	double rDotS = pDot * sin(iS) + rDot * cos(iS);			//shaft axis yaw acceleration, [rad/sec^2]
	double MuXS = MuXH * cos(iS) - MuZH * sin(iS);			//x shaft axis velocity at MR hub
	double MuYS = MuYH;										//y shaft axis velocity at MR hub
	double MuZS = MuXH * sin(iS) + MuZH * cos(iS);			//z shaft axis velocity at MR hub
	double pS = p * cos(iS) - r * sin(iS);					//shaft axis roll rate, [rad/sec]
	double qS = q;											//shaft axis pitch rate, [rad/sec]
	double rS = p * sin(iS) + r * cos(iS);					//shaft axis yaw rate, [rad/sec]

	// Retain the former one-pass wake as telemetry while the dynamic wake drives the main rotor.
	const double legacyMuTOT = sqrt(MuXS * MuXS + MuYS * MuYS + LambdaMR * LambdaMR);
	double Klambda = KlambdaPrime / p_EFMdata->deltaTime;//downwash filter constant
	const double legacyDW = ((Klambda - 1.0) / Klambda) * DWMR + (1.0 / Klambda) * (CTA / legacyMuTOT);
	const double legacyLambda = MuZS - legacyDW;

	// Translate half-CT and descent-positive axial velocity at the wake interface.
	MainRotorWake::Output shadow = shadowWake.updateFromEfm(p_EFMdata->deltaTime, CTA, MuXS, MuYS, MuZS);
	DWMR = shadow.induced;
	LambdaMR = -shadow.inflow;
	double MuTOT = std::max(1e-8, sqrt(MuXS * MuXS + MuYS * MuYS + LambdaMR * LambdaMR));
	double KGL = sqrt(pow(MuXS, 2) + pow(MuYS, 2)) / MuTOT;//1st harmonic inflow coef
	double K1X = KGL * (MuXS / MuTOT);//cos component of 1st harmonic 
	double K1Y = KGL * (MuYS / MuTOT);//sin component of 1st harmonic 
// PROFILE_META_BEGIN
	const auto curvature=sharedWakeCurvature.update(Beta,Psi,Delt,NUM_BLADES,RMR,e,iS,p,q,r,Omega,OmegaT,CTA,MuXS,MuYS,MuZS,DWMR,p_EFMdata->deltaTime);
	{
		static const char* names[]={"CURVATURE_ACTIVE","CURVATURE_GATE","CURVATURE_LIMITED","CURVATURE_SKEW","CURVATURE_DISK_Q","CURVATURE_DISK_P","CURVATURE_MEAN","CURVATURE_SINE","CURVATURE_COSINE"};
		static void* handles[9]{};if(!handles[0])for(int i=0;i<9;++i)handles[i]=cockpitAPI.getParamHandle(names[i]);
		const double values[]={curvature.active?1.0:0.0,curvature.gate,curvature.limited?1.0:0.0,curvature.skew,curvature.diskQ,curvature.diskP,curvature.mean,curvature.sine,curvature.cosine};
		for(int i=0;i<9;++i)cockpitAPI.setParamNumber(handles[i],values[i]);
	}
// PROFILE_META_END
	wakeAtHT = shadowWake.sampleStation((FSHT - FSMR) / 12.0 / RMR, (WLHT - WLMR) / 12.0 / RMR);
	wakeAtVT = shadowWake.sampleStation((FSVT - FSMR) / 12.0 / RMR, (WLVT - WLMR) / 12.0 / RMR);
	wakeAtTR = shadowWake.sampleStation((FSTR - FSMR) / 12.0 / RMR, (WLTR - WLMR) / 12.0 / RMR);
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
	labInput.time=p_EFMdata->time;
	labInput.hubVelocity={MuXH*OmegaT*RMR,MuYH*OmegaT*RMR,MuZH*OmegaT*RMR};
	labInput.diskDown={sin(iS),0,cos(iS)};
	labInput.induced=DWMR*OmegaT*RMR;labInput.radius=RMR;
	labInput.htPosition={-(FSHT-FSMR)/12.0,0,-(WLHT-WLMR)/12.0};
	labInput.vtPosition={-(FSVT-FSMR)/12.0,0,-(WLVT-WLMR)/12.0};
	labInput.trPosition={-(FSTR-FSMR)/12.0,(BLTR-BLMR)/12.0,-(WLTR-WLMR)/12.0};
	labInput.density=p_EFMdata->rho_SlgFt3;
	labInput.htArea=SAHT;labInput.vtArea=SAVT;
	labInput.htArm=(FSHT-FSCG)/12.0;labInput.htHeight=(WLHT-WLCG)/12.0;labInput.vtArm=(FSVT-FSCG)/12.0;
	labInput.htIncidence=iHT;labInput.vtIncidence=iVT;
	labInput.htStall=HTStallAoA;labInput.htSeparated=HTPostStallBlendAoA;
	labInput.drive.blade.weight=Wb;labInput.drive.blade.gravity=Convert::gravity_fts2;
	labInput.drive.blade.hingeOffset=e;labInput.drive.blade.rootFromHinge=ePrime;
	labInput.drive.blade.tipFromHinge=RMR-e;labInput.drive.blade.firstMoment=Mb;
	labInput.drive.blade.hingeInertia=Ib;labInput.drive.blade.blades=NUM_BLADES;
#endif
// SHADOW_LAB_END
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_INDUCED, shadow.induced);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_INFLOW, shadow.inflow);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_SKEW, shadow.skewDeg);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_TAIL, shadow.tailWake);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_REGIME, static_cast<int>(shadow.regime));
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT, wakeAtHT.induced);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_VT, wakeAtVT.induced);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_TR, wakeAtTR.induced);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT_X, wakeAtHT.axial);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_HT_Z, wakeAtHT.downward);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_VT_X, wakeAtVT.axial);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_VT_Z, wakeAtVT.downward);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_TR_X, wakeAtTR.axial);
	cockpitAPI.setParamNumber(DBG_WAKE_SHADOW_TR_Z, wakeAtTR.downward);
	cockpitAPI.setParamNumber(DBG_WAKE_LEGACY_DW, legacyDW);
	cockpitAPI.setParamNumber(DBG_WAKE_LEGACY_INFLOW, legacyLambda);
	cockpitAPI.setParamNumber(DBG_MR_CT_STANDARD, 2.0 * CTA);
	cockpitAPI.setParamNumber(DBG_MR_AXIAL_FLOW, MuZS);
	cockpitAPI.setParamNumber(DBG_MR_INFLOW_RESIDUAL, LambdaMR + shadow.inflow);
	cockpitAPI.setParamNumber(DBG_WAKE_TARGET_INDUCED, shadow.targetInduced);
	cockpitAPI.setParamNumber(DBG_WAKE_EMPIRICAL_BLEND, shadow.empiricalBlend);
	cockpitAPI.setParamNumber(DBG_WAKE_AXIAL_HOVER, shadow.axialOverHover);

	// Main Rotor rotational position
	//Omega = OmegaT;// uncomment to disable rotor degree of freedom (ie make rotor speed constant)
	double DeltaPsi = Omega * p_EFMdata->deltaTime;//MR advance angle, [rad]
	PsiMR += DeltaPsi;//MR rotational position
	if (PsiMR > M_PI)
	{
		PsiMR -= 2.0 * M_PI;
	}

	// Individual blade rotations
	// zero azimuth is aligned over tail (i.e. negative X axis)
	Psi[0] = PsiMR;
	for (int b = 1; b < NUM_BLADES; b++)
	{
		Psi[b] = Psi[b - 1] + 2.0 * M_PI / NUM_BLADES;
		if (Psi[b] > M_PI)
		{
			Psi[b] -= 2.0 * M_PI;
		}
	}

	double Z_rotor = limit(p_EFMdata->altitudeAGL_ft  + (WLMR - WLCG) / 12.0, 1.0, 1000.0);//rotor height above ground, [ft] 	(limit to avoid divide by zero)
	double Kge = limit(pow(1.0 + 0.13 * pow(RMR / Z_rotor, 2) * LambdaMR / sqrt(pow(MuXS, 2) + pow(MuYS, 2) + pow(LambdaMR, 2)), -2.0 / 3.0), 1.0, 1.5);//ground effect gain factor

	//---------------------------
	//----Calculations for each blade-------
	for (int b = 0; b < NUM_BLADES; b++)
	{
		// pre-calculate commonly used functions
		SinPsi[b] = sin(Psi[b]);
		CosPsi[b] = cos(Psi[b]);
		//-------- Blade flapping angle and rates----------------------
		double OmegaB = limit(Omega, OmegaT / 10.0, OmegaT * 5.0);//this variable is only for beta and betaDot equations to avoid divide by 0
		#if R13_FLAP
        const double r13HalfKick=.5*p_EFMdata->deltaTime*BetaDotDot[b];
        Beta[b] += p_EFMdata->deltaTime*(BetaDot[b]+r13HalfKick);
#else
        Beta[b] = Beta[b] + BetaDot[b] * sin(DeltaPsi) / OmegaB + BetaDotDot[b] * (1.0 - cos(DeltaPsi)) / pow(OmegaB, 2);
#endif
		Beta[b] = limit(Beta[b], betaDown, betaUp);//limit to avoid divide by zero. flapping angle shouldn't get past ~30deg anyways

		
		

		#if R13_FLAP
        BetaDot[b] += r13HalfKick;
#else
        BetaDot[b] = BetaDot[b] * cos(DeltaPsi) + BetaDotDot[b] * sin(DeltaPsi) / OmegaB;
#endif
		BetaDot[b] = limit(BetaDot[b], -50.0, 50.0);

		BetaDotDot[b] = (Mb / Ib) * (cos(Beta[b]) * (VZSDot + e * (2.0 * Omega * (pS * CosPsi[b] - qS * SinPsi[b]) + pDotS * SinPsi[b] + qDotS * CosPsi[b])) + sin(Beta[b]) * cos(Delt[b]) * (VYSDot * SinPsi[b] - VXSDot * CosPsi[b] - e * pow(Omega - rS, 2)) + sin(Delt[b]) * sin(Beta[b]) * (VXSDot * SinPsi[b] + VYSDot * CosPsi[b] - e * (rDotS - OmegaDot)))
			+ pow(cos(Beta[b]), 2) * (cos(Delt[b]) * (pDotS * SinPsi[b] + qDotS * CosPsi[b] - 2.0 * (DeltDot[b] + Omega) * (qS * SinPsi[b] - pS * CosPsi[b])) - sin(Delt[b]) * (2.0 * (Omega + DeltDot[b]) * (pS * SinPsi[b] + qS * CosPsi[b]) + qDotS * SinPsi[b] - pDotS * CosPsi[b]))
			+ cos(Beta[b]) * sin(Beta[b]) * (2.0 * DeltDot[b] * (rS - Omega) - pow(Omega - rS, 2) - pow(DeltDot[b], 2))
			+ (MFA[b] / Ib) + (MFD[b] / Ib);
		BetaDotDot[b] = limit(BetaDotDot[b], -2000.0, 2000.0);

		// pre-calculate commonly used functions
		SinBeta[b] = sin(Beta[b]);
		CosBeta[b] = cos(Beta[b]);

#ifdef USE_LAG_DOF
		//---------- Blade lagging angle and rates----------------------------
		Delt[b] = Delt[b] + DeltDot[b] * sin(DeltaPsi) / OmegaB + DeltDotDot[b] * (1.0 - cos(DeltaPsi)) / pow(OmegaB, 2);
		Delt[b] = limit(Delt[b], deltAFT, deltFWD);

		DeltDot[b] = DeltDot[b] * cos(DeltaPsi) + DeltDotDot[b] * sin(DeltaPsi) / OmegaB;
		DeltDot[b] = limit(DeltDot[b], -500.0, 500.0);

		DeltDotDot[b] = (Mb / (Ib * cos(Beta[b]))) * (sin(Delt[b]) * (VYSDot * SinPsi[b] - VXSDot * CosPsi[b] - e * pow(Omega - rS, 2)) - cos(Delt[b]) * (VXSDot * SinPsi[b] + VYSDot * CosPsi[b] + e * (OmegaDot - rDotS)))
			+ (sin(Beta[b]) / cos(Beta[b])) * (2.0 * BetaDot[b] * (Omega + DeltDot[b] - rS) + qDotS * sin(Psi[b] + Delt[b]) - pDotS * cos(Psi[b] + Delt[b])) + (rDotS - OmegaDot)
			+ 2.0 * BetaDot[b] * (cos(Delt[b]) * (qS * SinPsi[b] - pS * CosPsi[b]) + sin(Delt[b]) * (pS * SinPsi[b] + qS * CosPsi[b]))
			- MLA[b] / (Ib * cos(Beta[b])) - MLD[b] / (Ib * cos(Beta[b]));
		DeltDotDot[b] = limit(DeltDotDot[b], -2000.0, 2000.0);		
#endif
		// pre-calculate commonly used functions
		SinDelt[b] = sin(Delt[b]);
		CosDelt[b] = cos(Delt[b]);

		//-----------------------------
		//----Calculations for each segment--------
		for (int s = 0; s < NUM_BLADE_SEGMENTS; s++) //calculate for each segment
		{
			//Blade segment velocities (blade span axis)
			UP[b][s] = LambdaMR * CosBeta[b] + MuYS * SinBeta[b] * sin(Psi[b] + Delt[b]) - MuXS * SinBeta[b] * cos(Psi[b] + Delt[b])
				+ XI * CosBeta[b] * ((qS / OmegaT - K1X * DWMR) * CosPsi[b] + (pS / OmegaT + K1Y * DWMR) * SinPsi[b])
				+ XI * SinBeta[b] * SinDelt[b] * ((Omega - rS) / OmegaT)
				+ Y2[s] * (-(BetaDot[b] / OmegaT) + (qS / OmegaT - K1X * DWMR * CosBeta[b]) * cos(Psi[b] + Delt[b]) + (pS / OmegaT + K1Y * DWMR * CosBeta[b]) * sin(Psi[b] + Delt[b]));

// PROFILE_META_BEGIN
			const double curvatureFlow=curvature.mean+(XI+Y2[s])*(curvature.cosine*cos(Psi[b]+Delt[b])+curvature.sine*sin(Psi[b]+Delt[b]));
			UP[b][s]-=curvatureFlow*CosBeta[b];
// PROFILE_META_END
			UT[b][s] = MuXS * sin(Psi[b] + Delt[b]) + MuYS * cos(Psi[b] + Delt[b])
				+ XI * CosDelt[b] * ((Omega - rS) / OmegaT)
				+ Y2[s] * ((DeltDot[b] / OmegaT) + (pS / OmegaT * cos(Psi[b] + Delt[b]) - qS / OmegaT * sin(Psi[b] + Delt[b])) * SinBeta[b] + CosBeta[b] * ((Omega - rS) / OmegaT));
			if (UT[b][s] == 0.0) { UT[b][s] = 0.00001; }

			UR[b][s] = LambdaMR * SinBeta[b] + MuXS * CosBeta[b] * cos(Psi[b] + Delt[b]) - MuYS * CosBeta[b] * sin(Psi[b] + Delt[b])
				+ XI * SinBeta[b] * ((qS / OmegaT - K1X * DWMR) * CosPsi[b] + (pS / OmegaT + K1Y * DWMR) * SinPsi[b])
				- XI * CosBeta[b] * SinDelt[b] * ((Omega - rS) / OmegaT)
				+ Y2[s] * SinBeta[b] * (-K1X * DWMR * cos(Psi[b] + Delt[b]) + K1Y * DWMR * sin(Psi[b] + Delt[b]));

// PROFILE_META_BEGIN
			UR[b][s]-=curvatureFlow*SinBeta[b];
// PROFILE_META_END
			// Resultant velocity at blade segment
			double UYAW = sqrt(pow(UT[b][s], 2) + pow(UP[b][s], 2) + pow(UR[b][s], 2));//blade segment resultant velocity, non dimen

			//blade segment flow skew angle, non dimen
			double cosGamma = abs(UT[b][s]) / sqrt(pow(UT[b][s], 2) + pow(UR[b][s], 2));
			if (cosGamma == 0.0) { cosGamma = 0.00001; }//to avoid divide by zero later

			// Blade segment geometric pitch angle
			Theta[b][s] = (ThetaCUFF - A1S * cos(Psi[b] + DeltaSP) - B1S * sin(Psi[b] + DeltaSP) + Theta1 * (Y2[s] - XIPrime) - 57.3 * Beta[b] * tan(delt3)) * Convert::degToRad;


			//ThetaA[b][n] + pow(ThetaA[b][s], 3) / 3.0 + (2.0 / 15.0) * pow(ThetaA[b][s], 5) = tan(ThetaA[b][s])
			//blade segment angle of attack, [deg]
			double alphaY = atan2((UT[b][s] * tan(Theta[b][s]) + UP[b][s]) * cosGamma, UT[b][s] - UP[b][s] * tan(Theta[b][s]) * pow(cosGamma, 2)) * Convert::radToDeg;
			alphaY = limit(alphaY, -180.0, 180.0);
			alphaSigned[b][s] = alphaY;


			//yawed alpha is modified here for input to CL lookup table (sweep theory-> unyawed alpha)
			if (abs(alphaY) >= 0 && abs(alphaY) <= 13.5 / cosGamma)
			{
				if (abs(alphaY) > 90.0)
				{
					alphaTrans[b][s] = abs(alphaY * cosGamma + alphaY / abs(alphaY) * 180.0 * (1.0 - cosGamma));
				}
				else
				{
					alphaTrans[b][s] = abs(alphaY * cosGamma);
				}
			}
			else if (abs(alphaY) >= (180.0 - 8.0 / cosGamma) && abs(alphaY) <= 180.0)
			{
				if (abs(alphaY) > 90.0)
				{
					alphaTrans[b][s] = abs(alphaY * cosGamma + alphaY / abs(alphaY) * 180.0 * (1.0 - cosGamma));
				}
				else
				{
					alphaTrans[b][s] = abs(alphaY * cosGamma);
				}
			}
			else if (abs(alphaY) >= 13.5 / cosGamma && abs(alphaY) <= (180.0 - 8.0 / cosGamma))
			{
				alphaTrans[b][s] = abs(alphaY);
			}
			alphaTrans[b][s] = limit(alphaTrans[b][s], 0.0, 180.0);
			if (alphaY < 0.0)
			{
				//alphaTrans[b][s] = -alphaTrans[b][s];
			}

			//double MachS = pow(UT[b][s] * UT[b][s] + UP[b][s] * UP[b][s], 0.5) * OmegaT * RMR / p_EFMdata.speedOfSound_fts;// blade segment mach, for Cd&Cl table lookup

			// Blade segment lift and drag coefficients
			double CLfinal = 0.0;
			double CDfinal = 0.0;
			//if (alphaTrans[b][s] <= 30.0)
			//{
			//	CLfinal = _CL_NACA0015_30(alphaTrans[b][s], MachS);
			//	CDfinal = _CD_NACA0015_30(abs(alphaY), MachS);
			//}
			//else if (alphaTrans[b][s] > 30.0)
			//{
			CLfinal = fn_CL_NACA0015.interpnf1(alphaTrans[b][s]);// _CL_NACA0015(alphaTrans[b][s]);
			CDfinal = fn_CD_NACA0015.interpnf1(abs(alphaY));//_CD_NACA0015(abs(alphaY));
			//}
			
			if (s < NUM_BLADE_SEGMENTS - 1)
			{
				CLY[b][s] = CLfinal * 1.0;// _CL_NACA0015(alphaTrans[b][n]);
			}
			if (s == NUM_BLADE_SEGMENTS - 1)//last segment only
			{
				CLY[b][s] = (1.0 - ((1.0 - BMR) / DeltaY[NUM_BLADE_SEGMENTS - 1])) * CLfinal;// _CL_NACA0015(alphaTrans[b][n]);
			}
			if (alphaY < 0.0)
			{
				CLY[b][s] = -CLY[b][s];
			}

			CDY[b][s] = CDfinal;// _CD_NACA0015(limit(abs(alphaY), 0.0, 180.0)) + DeltaCD;

			// Blade segment forces (blade span axis)
			FP[b][s] = 0.5 * p_EFMdata->rho_SlgFt3 * pow(OmegaT, 2) * pow(RMR, 3) * (CR * DeltaY[s]) * UYAW * (CLY[b][s] * (UT[b][s] / cosGamma) + CDY[b][s] * UP[b][s]);// main source of lift
			FT[b][s] = 0.5 * p_EFMdata->rho_SlgFt3 * pow(OmegaT, 2) * pow(RMR, 3) * (CR * DeltaY[s]) * UYAW * (CDY[b][s] * UT[b][s] - CLY[b][s] * UP[b][s] * cosGamma);
			FR[b][s] = 0.5 * p_EFMdata->rho_SlgFt3 * pow(OmegaT, 2) * pow(RMR, 3) * (CR * DeltaY[s]) * UYAW * (CDY[b][s] - CLY[b][s] * (UP[b][s] / UT[b][s]) * cosGamma) * UR[b][s];

		}// end of blade segment calculations

		//Blade aerodynamic shears (blade span axis)
		double FPB = 0.0;//blade shear force perp., [lb]
		double FTB = 0.0;//blade shear force tangential, [lb]
		double FRB = 0.0;//blade shear force radial, [lb]
		for (int s = 0; s < NUM_BLADE_SEGMENTS; s++)
		{
			FPB += FP[b][s];
			FTB += FT[b][s];
			FRB += FR[b][s];
		}


		// Blade aerodynamic shears (shaft axis)
		FXA[b] = FRB * CosBeta[b] * SinDelt[b] - FTB * CosDelt[b] - FPB * SinBeta[b] * SinDelt[b];
		FYA[b] = FRB * CosBeta[b] * CosDelt[b] + FTB * SinDelt[b] - FPB * SinBeta[b] * CosDelt[b];
		FZA[b] = -(FRB * SinBeta[b] + FPB * CosBeta[b]);

		// Moments about blade flap+lag hinges
		MFA[b] = 0.0;
		for (int s = 0; s < NUM_BLADE_SEGMENTS; s++)
		{
			MFA[b] += Y2[s] * FP[b][s];
		}
		MFA[b] = MFA[b] * RMR;

		MLA[b] = 0.0;
		for (int s = 0; s < NUM_BLADE_SEGMENTS; s++)
		{
			MLA[b] += Y2[s] * FT[b][s];
		}
		MLA[b] = MLA[b] * RMR;

		// Blade hinge contraint moments
		MFD[b] = -(Kbeta * Beta[b] + KbetaDot * BetaDot[b]);
#if R13_FLAP
        BetaDotDot[b]=limit((Mb / Ib) * (cos(Beta[b]) * (VZSDot + e * (2.0 * Omega * (pS * CosPsi[b] - qS * SinPsi[b]) + pDotS * SinPsi[b] + qDotS * CosPsi[b])) + sin(Beta[b]) * cos(Delt[b]) * (VYSDot * SinPsi[b] - VXSDot * CosPsi[b] - e * pow(Omega - rS, 2)) + sin(Delt[b]) * sin(Beta[b]) * (VXSDot * SinPsi[b] + VYSDot * CosPsi[b] - e * (rDotS - OmegaDot)))
			+ pow(cos(Beta[b]), 2) * (cos(Delt[b]) * (pDotS * SinPsi[b] + qDotS * CosPsi[b] - 2.0 * (DeltDot[b] + Omega) * (qS * SinPsi[b] - pS * CosPsi[b])) - sin(Delt[b]) * (2.0 * (Omega + DeltDot[b]) * (pS * SinPsi[b] + qS * CosPsi[b]) + qDotS * SinPsi[b] - pDotS * CosPsi[b]))
			+ cos(Beta[b]) * sin(Beta[b]) * (2.0 * DeltDot[b] * (rS - Omega) - pow(Omega - rS, 2) - pow(DeltDot[b], 2))
			+ (MFA[b] / Ib) + (MFD[b] / Ib),-2000.0,2000.0);
        BetaDot[b]=limit(BetaDot[b]+.5*p_EFMdata->deltaTime*BetaDotDot[b],-50.0,50.0);
#endif// this is 0 for articulated rotors, non-zero for hingeless rotors
		
#ifdef USE_LAG_DOF
		//double FdeltDot = fn_lagDamp.interpnf1(limit(abs(DeltDot[b]), 0.0, 0.82));// lagging hinge damper const, [ft-lb-sec/rad]
		//if (DeltDot[b] < 0.0)
		//{
		//	FdeltDot = -FdeltDot;
		//}
		//MLD[b] = 1450.0 * DeltDot[b];// LagDampArm * FdeltDot;
#endif

		// Blade inertia shear forces at hinge (rotating shaft axis), [lb]
		double FXI = Mb * (CosBeta[b] * CosDelt[b] * (rDotS - OmegaDot - DeltDotDot[b])
			+ 2.0 * SinBeta[b] * CosDelt[b] * (DeltDot[b] * BetaDot[b] + (Omega - rS) * BetaDot[b])
			+ CosBeta[b] * SinDelt[b] * (pow(DeltDot[b], 2) + pow(BetaDot[b], 2) + 2.0 * (Omega - rS) * DeltDot[b] + pow(Omega - rS, 2))
			+ 2.0 * BetaDot[b] * CosBeta[b] * (pS * CosPsi[b] - qS * SinPsi[b])
			+ BetaDotDot[b] * SinBeta[b] * SinDelt[b])
			- (Wb / Convert::gravity_fts2) * (VXSDot * SinPsi[b] + VYSDot * CosPsi[b]);
		double FYI = Mb * (CosBeta[b] * CosDelt[b] * (pow(DeltDot[b], 2) + pow(BetaDot[b], 2) + 2.0 * (Omega - rS) * DeltDot[b] + pow(Omega - rS, 2))
			+ BetaDotDot[b] * SinBeta[b] * CosDelt[b] + DeltDotDot[b] * CosBeta[b] * SinDelt[b] - 2.0 * BetaDot[b] * CosBeta[b] * (pS * SinPsi[b] + qS * CosPsi[b])
			+ (Wb * e / (Convert::gravity_fts2 * Mb)) * pow(Omega - rS, 2))
			+ (Wb / Convert::gravity_fts2) * (VXSDot * CosPsi[b] - VYSDot * SinPsi[b]);
		double FZI = Mb * (BetaDotDot[b] * CosBeta[b] - pow(BetaDot[b], 2) * SinBeta[b] + 2.0 * BetaDot[b] * SinBeta[b] * CosDelt[b] * (pS * SinPsi[b] + qS * CosPsi[b])
			+ CosBeta[b] * SinDelt[b] * (2.0 * (Omega + DeltDot[b]) * (pS * SinPsi[b] + qS * CosPsi[b]) + qDotS * SinPsi[b] - pDotS * CosPsi[b])
			- CosBeta[b] * CosDelt[b] * (2.0 * (Omega + DeltDot[b]) * (pS * CosPsi[b] - qS * SinPsi[b]) + pDotS * SinPsi[b] + qDotS * CosPsi[b])
			- (Wb * e / (Convert::gravity_fts2 * Mb)) * (2.0 * Omega * (pS * CosPsi[b] - qS * SinPsi[b]) + pDotS * SinPsi[b] + qDotS * CosPsi[b]))
			- (Wb / Convert::gravity_fts2) * VZSDot;

		
		// Total blade shear forces at hinge (shaft axis)
		FXT[b] = FXA[b] + FXI;
		FYT[b] = FYA[b] + FYI;
		FZT[b] = (FZA[b] + FZI) * Kge;

		double bladeHealth = p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
		FXT[b] *= bladeHealth;
		FYT[b] *= bladeHealth;
		FZT[b] *= bladeHealth;

		// convert rotating shaft axis to rotor hub axis
		double XB = -(FYT[b] * CosPsi[b] - FXT[b] * SinPsi[b]);
		double YB = (FXT[b] * CosPsi[b] + FYT[b] * SinPsi[b]);
		double ZB = FZT[b];

		if (p_EFMdata->time > 0.25)//p_EFMdata.deltaTime * 2)//delay adding forces for smooth initialization
		{
			// Log the moment from the same five blade forces and positions sent to DCS.
			bladeForces[b].force = {XB * cos(iS) + ZB * sin(iS), XB * sin(iS) - ZB * cos(iS), YB};
			bladeForces[b].position = {lMR - e * CosPsi[b], -hMR, bMR + e * SinPsi[b]};
		}

	}// end of individual blade calculations

	static void* guardScale=cockpitAPI.getParamHandle("BLADE_FORCE_GUARD_SCALE");
	static void* guardInvalid=cockpitAPI.getParamHandle("BLADE_FORCE_GUARD_INVALID");
	const auto guard=BladeForceGuard::apply(bladeForces,NUM_BLADES);
	cockpitAPI.setParamNumber(guardScale,guard.scale);
	cockpitAPI.setParamNumber(guardInvalid,guard.invalid?1.0:0.0);
	if(p_EFMdata->time>0.25){
		for(int b=0;b<NUM_BLADES;++b){
			const double forceX=bladeForces[b].force.x,forceY=bladeForces[b].force.y,forceZ=bladeForces[b].force.z;
			const double posX=bladeForces[b].position.x,posY=bladeForces[b].position.y,posZ=bladeForces[b].position.z;
			bladeForceX += forceX;
			bladeForceY += forceY;
			bladeForceZ += forceZ;
			bladeRollMoment += posY * forceZ - posZ * forceY;
			bladePitchMoment += posZ * forceX - posX * forceZ;
			bladeForcePitchMoment += posX * forceY - posY * forceX;
			bladeForceYawMoment += posZ * forceX - posX * forceZ;
			// Intrinsic hinge moments only: retain all hub-offset r x F moments.
			if(!guard.invalid){
				hingeRollMoment += -(posZ - bMR) * forceY;
				hingeYawMoment += (posZ - bMR) * forceX - (posX - lMR) * forceZ;
			}
		ForceComponent bladeForce;
		bladeForce.dir.x = forceX * Convert::lbf_to_N;
		bladeForce.dir.y = forceY * Convert::lbf_to_N;
		bladeForce.dir.z = forceZ * Convert::lbf_to_N;
		bladeForce.pos.x = posX * Convert::feetToMeter;
		bladeForce.pos.y = posY * Convert::feetToMeter;
		bladeForce.pos.z = posZ * Convert::feetToMeter;
		aeroForces.push_back(bladeForce);
		}
	}


	/*
	//double T = 0.0;//Total thrust force shaft axis, [lb]
	for (int b = 0; b < NUM_BLADES; b++)
	{
	//	T += FZT[b]* p_Damage.elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	//T *= KGE;

	//double H = 0.0;//Total drag force shaft axis, [lb]
	for (int b = 0; b < NUM_BLADES; b++)
	{
		//H += (FYT[b] * CosPsi[b] - FXT[b] * SinPsi[b])* p_Damage.elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	//H = -H;

	//double J = 0.0;//Total side force shaft axis, [lb]
	for (int b = 0; b < NUM_BLADES; b++)
	{
		//J += (FXT[b] * CosPsi[b] + FYT[b] * SinPsi[b])* p_Damage.elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	*/
	double TA = 0.0;//aerodynamic thrust for downwash calc, [lb]
	for (int b = 0; b < NUM_BLADES; b++)
	{
		TA += FZA[b] * p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	TA = -TA;

	CTA = TA / (2.0 * p_EFMdata->rho_SlgFt3 * pow(OmegaT, 2) * pow(RMR, 4) * M_PI);// MR thrust coef used for downwash calc
	// Retreating-blade outboard state shows whether a low-collective descent has unloaded the disk.
	double retreatingAlpha = 0.0;
	double retreatingPitch = 0.0;
	double advancingAlpha = 0.0;
	double advancingPitch = 0.0;
	for (int b = 0; b < NUM_BLADES; b++)
	{
		bool retreating = MuXS * sin(Psi[b] + Delt[b]) < 0.0;
		for (int s = NUM_BLADE_SEGMENTS / 2; s < NUM_BLADE_SEGMENTS; s++)
		{
			if (retreating)
			{
				if (abs(alphaSigned[b][s]) > abs(retreatingAlpha)) retreatingAlpha = alphaSigned[b][s];
				if (abs(Theta[b][s] * Convert::radToDeg) > abs(retreatingPitch)) retreatingPitch = Theta[b][s] * Convert::radToDeg;
			}
			else
			{
				if (abs(alphaSigned[b][s]) > abs(advancingAlpha)) advancingAlpha = alphaSigned[b][s];
				if (abs(Theta[b][s] * Convert::radToDeg) > abs(advancingPitch)) advancingPitch = Theta[b][s] * Convert::radToDeg;
			}
		}
	}
	cockpitAPI.setParamNumber(DBG_MR_THRUST_LB, TA);
	cockpitAPI.setParamNumber(DBG_MR_CTA, CTA);
	cockpitAPI.setParamNumber(DBG_MR_LAMBDA, LambdaMR);
	cockpitAPI.setParamNumber(DBG_MR_DW, DWMR);
	cockpitAPI.setParamNumber(DBG_MR_MU, sqrt(MuXS * MuXS + MuYS * MuYS));
	cockpitAPI.setParamNumber(DBG_MR_RET_ALPHA, retreatingAlpha);
	cockpitAPI.setParamNumber(DBG_MR_RET_PITCH, retreatingPitch);
	cockpitAPI.setParamNumber(DBG_MR_ADV_ALPHA, advancingAlpha);
	cockpitAPI.setParamNumber(DBG_MR_ADV_PITCH, advancingPitch);
	cockpitAPI.setParamNumber(DBG_BODY_VZ, VZB);


	if (PsiMR < bladeMomentLastPsi)
	{
		if (bladeMomentTime > 0.0)
		{
			bladeMomentAverageRoll = bladeMomentSumRoll / bladeMomentTime;
			bladeMomentAveragePitch = bladeMomentSumPitch / bladeMomentTime;
			bladeForceAverageX = bladeForceSumX / bladeMomentTime;
			bladeForceAverageY = bladeForceSumY / bladeMomentTime;
			bladeForceAverageZ = bladeForceSumZ / bladeMomentTime;
			bladeForcePitchMomentAverage = bladeForcePitchMomentSum / bladeMomentTime;
			bladeForceYawMomentAverage = bladeForceYawMomentSum / bladeMomentTime;
		}
		bladeMomentSumRoll = 0.0;
		bladeMomentSumPitch = 0.0;
		bladeForceSumX = 0.0;
		bladeForceSumY = 0.0;
		bladeForceSumZ = 0.0;
		bladeForcePitchMomentSum = 0.0;
		bladeForceYawMomentSum = 0.0;
		bladeMomentTime = 0.0;
	}
	bladeMomentSumRoll += bladeRollMoment * p_EFMdata->deltaTime;
	bladeMomentSumPitch += bladePitchMoment * p_EFMdata->deltaTime;
	bladeForceSumX += bladeForceX * p_EFMdata->deltaTime;
	bladeForceSumY += bladeForceY * p_EFMdata->deltaTime;
	bladeForceSumZ += bladeForceZ * p_EFMdata->deltaTime;
	bladeForcePitchMomentSum += bladeForcePitchMoment * p_EFMdata->deltaTime;
	bladeForceYawMomentSum += bladeForceYawMoment * p_EFMdata->deltaTime;
	bladeMomentTime += p_EFMdata->deltaTime;
	bladeMomentLastPsi = PsiMR;
	cockpitAPI.setParamNumber(DBG_MR_BLADE_ROLL_MOMENT, bladeMomentAverageRoll);
	cockpitAPI.setParamNumber(DBG_MR_BLADE_PITCH_MOMENT, bladeMomentAveragePitch);
	cockpitAPI.setParamNumber(DBG_MR_BLADE_FORCE_X, bladeForceAverageX);
	cockpitAPI.setParamNumber(DBG_MR_X_FORCE, bladeForceAverageX);
	cockpitAPI.setParamNumber(DBG_MR_BLADE_FORCE_Y, bladeForceAverageY);
	cockpitAPI.setParamNumber(DBG_MR_BLADE_FORCE_Z, bladeForceAverageZ);
	cockpitAPI.setParamNumber(DBG_MR_FORCE_PITCH_MOMENT, bladeForcePitchMomentAverage);
	cockpitAPI.setParamNumber(DBG_MR_FORCE_ROLL_MOMENT, bladeMomentAverageRoll);
	cockpitAPI.setParamNumber(DBG_MR_FORCE_YAW_MOMENT, bladeForceYawMomentAverage);
	cockpitAPI.setParamNumber(DBG_MR_TILT_LON, atan2(bladeForceAverageX, bladeForceAverageY) * Convert::radToDeg);
	cockpitAPI.setParamNumber(DBG_MR_TILT_LAT, atan2(bladeForceAverageZ, bladeForceAverageY) * Convert::radToDeg);

	double Q = 0.0;//MR torque shaft axis, [ft-lb]
	for (int b = 0; b < NUM_BLADES; b++)
	{
		//Q += (e* FXT[b] + MLD[b] * CosBeta[b]);//note: if lag DOF enabled
		Q += (e * FXT[b] - MLA[b] * CosBeta[b])* p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];// if no lag DOF
	}
	Q = -Q;
	QMR = Q;
	cockpitAPI.setParamNumber(DBG_MR_TORQUE, QMR);
	// Diagnostic separation only; the existing QMR load still drives rotor DOF.
	// Positive aerodynamic load resists rotation, negative drives autorotation.
	double pureAeroLoad = 0.0;
	for (int b = 0; b < NUM_BLADES; ++b)
	{
		pureAeroLoad -= (e * FXA[b] - MLA[b] * CosBeta[b])
			* p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	cockpitAPI.setParamNumber(DBG_MR_PURE_AERO_TORQUE, pureAeroLoad);
	cockpitAPI.setParamNumber(DBG_MR_NONAERO_TORQUE, QMR - pureAeroLoad);
	cockpitAPI.setParamNumber(DBG_MR_AERO_POWER, -pureAeroLoad * Omega / 550.0);
	cockpitAPI.setParamNumber(DBG_MR_UPFLOW, LambdaMR > 0.0 ? 1.0 : 0.0);

	// Single-count trial: use the existing lumped transmitted-drive target once.
	// Its MR/TR power split and clutch dynamics remain separate audit items.
	// Cancel only the shaft-axis hinge moment already present in applied forces;
	// preserve perpendicular hinge moments and hub-to-CG force moments.
	const auto reaction = RotorReaction::singleCount(hingeRollMoment, hingeYawMoment,
		mainRotorDriveTorque, iS, p_EFMdata->time > 0.25);
	LMR = reaction.roll;
	NMR = -reaction.yaw;
	MMR = 0.0; // articulated rotor: no direct pitch spring moment in this model
	mainRotorHubPitchMoment = MMR;
	cockpitAPI.setParamNumber(DBG_SHAFT_REACTION_TARGET, reaction.target);
	cockpitAPI.setParamNumber(DBG_SHAFT_REACTION_EMBEDDED, reaction.embedded);
	cockpitAPI.setParamNumber(DBG_SHAFT_REACTION_CORRECTION, reaction.correction);
	cockpitAPI.setParamNumber(DBG_SHAFT_REACTION_RESIDUAL, reaction.residual);



	double a1SF = 0.0;//fourier series coef, flapping, [deg]
	for (int b = 0; b < NUM_BLADES; b++)
	{
		a1SF += Beta[b] * CosPsi[b] * p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	a1SF *= -2.0 / NUM_BLADES * Convert::radToDeg;
	double b1SF = 0.0;
	double beta0 = 0.0;
	for (int b = 0; b < NUM_BLADES; b++)
	{
		b1SF += Beta[b] * SinPsi[b] * p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
		beta0 += Beta[b] * p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
	}
	b1SF *= -2.0 / NUM_BLADES * Convert::radToDeg;
	beta0 /= NUM_BLADES;
	cockpitAPI.setParamNumber(DBG_MR_CONING, beta0 * Convert::radToDeg);
	cockpitAPI.setParamNumber(DBG_MR_FLAP_LON, a1SF);
	cockpitAPI.setParamNumber(DBG_MR_FLAP_LAT, b1SF);
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
	UpdateBladeLoadingDiagnostics(TA,pureAeroLoad,Kge);
#endif
// SHADOW_LAB_END
	cockpitAPI.setParamNumber(DBG_MR_ROLL_MOMENT, LMR);
	cockpitAPI.setParamNumber(DBG_MR_PITCH_MOMENT, MMR);
	cockpitAPI.setParamNumber(DBG_MR_HUB_PITCH_MOMENT, mainRotorHubPitchMoment);
	cockpitAPI.setParamNumber(DBG_MR_HUB_ROLL_MOMENT, LMR);
	cockpitAPI.setParamNumber(DBG_MR_HUB_YAW_MOMENT, -NMR);
	cockpitAPI.setParamNumber(DBG_MR_TORQUE_REACTION, mainRotorDriveTorque);

	skewAngleMR = atan2(MuXS, abs(LambdaMR)) * Convert::radToDeg + a1SF;//[deg], angle between rotor wake and MR shaft (i.e. is rotor wake straight down or washed rearward due to forward velocity)

	double animPos = PsiMR / (2.0*M_PI);//animation is 0-1, but PsiMR is -Pi to Pi
	if (animPos < 0)
	{
		animPos += 1.0;
	}
	cockpitAPI.setExternalDrawArg(EXT_RotorSpin, (float)animPos);
	cockpitAPI.setExternalDrawArg(EXT_RotorDroop, (float)LinInterp(Omega, 0, OmegaT * 0.1, -1.0f, 0.0f));
	

	if (p_EFMdata->time > 0.25)//p_EFMdata.deltaTime * 2)//delay adding forces for smooth initialization
	{
		//ForceComponent MainRotorForce;
		//MainRotorForce.dir.x = limit(XMR, -10000.0, 10000.0) * Convert::lbf_to_N;
		//MainRotorForce.dir.y = 0;// limit(-ZMR, -10000.0, 10000.0)* Convert::lbf_to_N;
		//MainRotorForce.dir.z = limit(YMR, -10000.0, 10000.0) * Convert::lbf_to_N;
		//MainRotorForce.pos.x = lMR * Convert::feetToMeter;
		//MainRotorForce.pos.y = -hMR * Convert::feetToMeter;
		//MainRotorForce.pos.z = bMR * Convert::feetToMeter;
		//aeroForces.push_back(MainRotorForce);

		Vec3 mrMoment;
		mrMoment.x = LMR * Convert::lbft_to_Nm;
		mrMoment.y = -NMR * Convert::lbft_to_Nm;
		mrMoment.z = limit(MMR, -5000.0, 5000.0) * Convert::lbft_to_Nm;
		aeroMoments.push_back(mrMoment);
	}
}

//todo add rearward n coef table
//todo validate wash factor tables
void AH6LAero::FuselageModule()
{
	double EKFX = fn_EKFX.interpnf1(limit(skewAngleMR, -20.0, 90.0));//rotor wash factor on fuselage
	double EKFZ = fn_EKFZ.interpnf1(limit(skewAngleMR, -20.0, 90.0));//rotor wash factor on fuselage

	double VXF = VXB + EKFX * (DWMR * OmegaT * RMR);//fuselage x body axis velocity, [ft/s]
	double VYF = VYB;								//fuselage y body axis velocity, [ft/s]
	double VZF = VZB - EKFZ * (DWMR * OmegaT * RMR);//fuselage z body axis velocity, [ft/s]
	double qF = 0.5 * p_EFMdata->rho_SlgFt3 * (VXF * VXF + VYF * VYF + VZF * VZF);//dynamic pressure at fuselage, [lb/ft^2]

	double alphaF = atan2(VZF, VXF);//AoA of fuselage, [rad]
	alphaF_deg = alphaF * Convert::radToDeg;
	double BetaF = atan2(VYF, hypot(VXF, VZF));//angle of sideslip fuselage, [rad]
	double BetaF_deg = BetaF * Convert::radToDeg;
	PsiFdeg = -BetaF * Convert::radToDeg;

	double Xf = qF * SPF * fn_Cx_Fuselage.interpnf1(alphaF_deg);
	double Yf = qF * SSF * fn_Cz_Fuselage.interpnf1(BetaF_deg);
	double Zf = qF * SPF * fn_Cz_Fuselage.interpnf1(alphaF_deg);

	double Mf = qF * SPF * fn_Cm_Fuselage.interpnf1(alphaF_deg);
	double Nf = qF * SSF * fn_Cna_Fuselage.interpnf1(BetaF_deg);
	const double fuseSpeed = sqrt(VXF * VXF + VYF * VYF + VZF * VZF);
	const double dampingDcsYaw = RotorReaction::fuselageYawDamping(p_EFMdata->rho_SlgFt3,
		fuseSpeed, SSF, FuselageYawRefLength, FuselageCnr, r);
	const double bodyAirspeed = sqrt(VXB * VXB + VYB * VYB + VZB * VZB);
	const double exposedParasiteDrag = 0.5 * p_EFMdata->rho_SlgFt3 * bodyAirspeed * bodyAirspeed * ExposedParasiteCdA;
	const double parasiteScale = bodyAirspeed > 0.1 ? -exposedParasiteDrag / bodyAirspeed : 0.0;
	const double Xparasite = parasiteScale * VXB;
	const double Yparasite = parasiteScale * VYB;
	const double Zparasite = parasiteScale * VZB;


	ForceComponent FuseForce;
	FuseForce.dir.x = Xf * Convert::lbf_to_N;
	FuseForce.dir.y = -Zf * Convert::lbf_to_N;
	FuseForce.dir.z = Yf * Convert::lbf_to_N;
	FuseForce.pos.x = 0;
	FuseForce.pos.y = 0;
	FuseForce.pos.z = 0;
	aeroForces.push_back(FuseForce);

	ForceComponent ExposedParasiteForce;
	ExposedParasiteForce.dir.x = Xparasite * Convert::lbf_to_N;
	ExposedParasiteForce.dir.y = -Zparasite * Convert::lbf_to_N;
	ExposedParasiteForce.dir.z = Yparasite * Convert::lbf_to_N;
	ExposedParasiteForce.pos.x = 0;
	ExposedParasiteForce.pos.y = 0;
	ExposedParasiteForce.pos.z = 0;
	aeroForces.push_back(ExposedParasiteForce);

	Vec3 fuseMoment;
	fuseMoment.x = 0;
	fuseMoment.y = (-Nf + dampingDcsYaw) * Convert::lbft_to_Nm;
	fuseMoment.z = Mf * Convert::lbft_to_Nm;
	aeroMoments.push_back(fuseMoment);
	{
		static void* P_F_M = cockpitAPI.getParamHandle("DBG_M_F");
		cockpitAPI.setParamNumber(P_F_M, Mf);
		cockpitAPI.setParamNumber(DBG_FUSE_PITCH_MOMENT, Mf);
		fuselagePitchMoment = Mf;
		fuselageYawStaticMoment = -Nf;
		fuselageYawDampingMoment = dampingDcsYaw;
		fuselageYawMoment = fuselageYawStaticMoment + fuselageYawDampingMoment;
		cockpitAPI.setParamNumber(DBG_FUSE_YAW_MOMENT, fuselageYawMoment);
		cockpitAPI.setParamNumber(DBG_FUSE_YAW_STATIC_MOMENT, fuselageYawStaticMoment);
		cockpitAPI.setParamNumber(DBG_FUSE_YAW_DAMPING_MOMENT, fuselageYawDampingMoment);
		fuselageXForce = Xf;
		cockpitAPI.setParamNumber(DBG_FUSE_X_FORCE, fuselageXForce);
		exposedParasiteXForce = Xparasite;
		cockpitAPI.setParamNumber(DBG_PARASITE_X_FORCE, exposedParasiteXForce);
	}

}//end fuselage module


void AH6LAero::TailRotorModule()
{
#if defined(AH6L_SEPARATION_CANDIDATE)
	const bool tailSeparated = p_Damage->tailSeparated();
	if (tailSeparated) TTR = DWTR = LambdaTR = QTRfiltered = 0;
#endif
	double ThetaCTR = p_flightControl->pedalOutput * 16.0 + 9.0;//TR collective pitch, 14.0 + 4.0

	// visual spin only: real TR speed (2838 rpm) aliases against the frame rate, so scale it down (still proportional to rpm)
	double DeltaPsi = (OmegaTR / OmegaTR_T) * TRVisualOmegaMax * p_EFMdata->deltaTime;//TR visual advance angle, [rad]
	PsiTR += DeltaPsi;//TR visual rotational position
	if (PsiTR > M_PI)
	{
		PsiTR -= 2.0 * M_PI;
	}
	double animPos = PsiTR / (2.0 * M_PI);//animation is 0-1, but PsiTR is -Pi to Pi
	if (animPos < 0)
	{
		animPos += 1.0;
	}
	cockpitAPI.setExternalDrawArg(EXT_TRspin, (float)animPos);

	double lTR = (FSTR - FSCG) / 12.0;//TR moment arm x axis, [ft]
	double hTR = (WLTR - WLCG) / 12.0;//TR moment arm z axis, [ft]
	double bTR = BLTR / 12.0;		  //TR moment arm y axis, [ft]

	// Keep tail-rotor wake telemetry active, but leave its force coupling disabled until hover
	// directional stability is validated against a dedicated anti-torque model.
	constexpr double TR_WAKE_BLEND = 0.0;
	double VXTRBBase = VXB * KQVT - q * hTR + r * bTR;
	double VZTRBBase = VZB + q * lTR - p * bTR;
	double wakeScale = TR_WAKE_BLEND * OmegaT * RMR;
	double VXTRB = VXTRBBase - fullMRAirTR.x / .3048;
	double VYTRB = VYB - r * lTR + p * hTR - fullMRAirTR.y / .3048;			// -VYIW * TauTU;//TR y body axis velocity, [ft/sec]
	double VZTRB = VZTRBBase - fullMRAirTR.z / .3048;

	double VXTR = VXTRB;										//TR x shaft axis velocity, [ft/sec]
	double VYTR = VYTRB * cos(GammaTR) + VZTRB * sin(GammaTR);	//TR y shaft axis velocity, [ft/sec]
	double VZTR = -VYTRB * sin(GammaTR) + VZTRB * cos(GammaTR);	//TR z shaft axis velocity, [ft/sec]

    const double postPreviousFiltered=QTRfiltered;
	double MuXTRBase = VXTRBBase / (OmegaTR_T * RTR);
	double MuZTRBase = VZTRBBase / (OmegaTR_T * RTR);
	double MuXTR = VXTR / (OmegaTR_T * RTR);//x shaft axis velocity at TR hub
	double MuYTR = VYTR / (OmegaTR_T * RTR);//y shaft axis velocity at TR hub
	double MuZTR = VZTR / (OmegaTR_T * RTR);//z shaft axis velocity at TR hub
	double MuTR2 = pow(MuXTR, 2) + pow(MuYTR, 2);

	double ThetaTR = (ThetaCTR - TTR * da0overdT * tan(Delt3TR)) / 57.3;//actual TR collective pitch angle, [rad]

	double t31 = pow(BTR, 2) / 2.0 + MuTR2 / 4.0;//bailey coef
	double t32 = pow(BTR, 3) / 3.0 + (BTR / 2.0) * MuTR2;//bailey coef
	double t33 = pow(BTR, 4) / 4.0 + (pow(BTR, 2) / 4.0) * MuTR2;//bailey coef

	double GTR = (aTR / 2.0) * TRSolidity;
	double Klambda = KlambdaPrimeTR / p_EFMdata->deltaTime;//downwash filter constant
	DWTR = ((Klambda - 1.0) / Klambda) * DWTR + (1.0 / Klambda) * (GTR * (MuZTR * t31 + ThetaTR * t32 + t33 * Theta1TR / 57.3) / (2.0 * sqrt(MuTR2 + pow(LambdaTR, 2)) + GTR * t31));// TR downwash
	LambdaTR = MuZTR - DWTR;

	double CTHTR = 2.0 * DWTR * sqrt(MuTR2 + pow(LambdaTR, 2));//TR thrust coef
	TTR = CTHTR * pow(Omega / OmegaT, 2) * p_EFMdata->rho_SlgFt3 * M_PI * pow(RTR, 4) * pow(OmegaTR_T, 2) * KTRBLK * TailRotorThrustScale;//Thrust TR, [lb]
	cockpitAPI.setParamNumber(DBG_TR_WAKE_MUX_BASE, MuXTRBase);
	cockpitAPI.setParamNumber(DBG_TR_WAKE_MUZ_BASE, MuZTRBase);
	cockpitAPI.setParamNumber(DBG_TR_WAKE_MUX, MuXTR);
	cockpitAPI.setParamNumber(DBG_TR_WAKE_MUZ, MuZTR);
	cockpitAPI.setParamNumber(DBG_TR_WAKE_THRUST, TTR);
	cockpitAPI.setParamNumber(DBG_TR_YAW_MOMENT, TTR * lTR);
	cockpitAPI.setParamNumber(DBG_TR_THRUST_SCALE, TailRotorThrustScale);

	// TR power draw: induced power + profile power, reflected to the MR shaft as a torque load
	double OmegaRatio = Omega / OmegaT;
	double TRTipSpeed = OmegaTR_T * RTR;//[ft/s]
	double TRDiskArea = M_PI * pow(RTR, 2);//[ft^2]
	double PTRInduced = fabs(TTR * DWTR * TRTipSpeed);//[ft-lb/s]
	double PTRProfile = (TRSolidity * CdoTR / 8.0) * p_EFMdata->rho_SlgFt3 * TRDiskArea * pow(TRTipSpeed * OmegaRatio, 3);//[ft-lb/s]
	#if R13_TAIL_POWER
    // Preserve accepted force/pedal calibration. Reconstruct gross DISK thrust
    // before blockage for an independent momentum-consistent power estimate.
    const auto power=R13Physics::diskPower(TTR/KTRBLK,p_EFMdata->rho_SlgFt3,TRDiskArea,
        hypot(VXTR,VYTR),VZTR);
    const bool usePower=power.valid && power.unique;
    if(usePower) PTRInduced=power.power;
    else PTRInduced=fabs(TTR*DWTR*TRTipSpeed*OmegaRatio);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("R13_TR_POWER_UNSUPPORTED"),usePower?0:1);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("R13_TR_MOMENTUM_RESIDUAL"),usePower?power.residual:0);
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("R13_TR_INDUCED_FTPS"),usePower?power.induced:DWTR*TRTipSpeed*OmegaRatio);
#endif
    double QTR = (PTRInduced + PTRProfile) / limit(Omega, OmegaT * 0.2, OmegaT * 1.2);//torque at MR shaft [ft-lb]
	QTRfiltered = Freewheel::filterLoad(QTRfiltered, QTR, p_EFMdata->deltaTime);
    // Offline consistency hypothesis: retain geometry/gain/coning coefficients,
    // normalize ALL local velocities to actual tip speed, and put the empirical
    // gain inside the blade-load/momentum solve instead of after the force.
    bool postSupported=false;
    if(OmegaRatio>=.2 && p_EFMdata->rho_SlgFt3>0) {
        const double tip=TRTipSpeed*OmegaRatio,mu=std::hypot(VXTR,VYTR)/tip,z=VZTR/tip;
        const double c31=BTR*BTR/2+mu*mu/4,c32=BTR*BTR*BTR/3+BTR*mu*mu/2;
        const double c33=std::pow(BTR,4)/4+BTR*BTR*mu*mu/4;
        const double gain=GTR*TailRotorThrustScale;
        const double dimensional=p_EFMdata->rho_SlgFt3*TRDiskArea*tip*tip;
        const double coning=1+gain*c32*da0overdT*std::tan(Delt3TR)/57.3*dimensional*KTRBLK;
        const double aa=gain*(z*c31+ThetaCTR/57.3*c32+Theta1TR/57.3*c33)/coning;
        const double bb=gain*c31/coning;
        const auto root=PostR14::coupledDisk(aa,bb,mu,z);
        postSupported=root.valid&&root.unique;
        if(postSupported) {
            postTRInduced+=(-std::expm1(-p_EFMdata->deltaTime/KlambdaPrimeTR))*(root.induced*tip-postTRInduced);
            const double ct=aa-bb*postTRInduced/tip,gross=ct*dimensional;
            TTR=gross*KTRBLK;DWTR=postTRInduced/TRTipSpeed;LambdaTR=(VZTR-postTRInduced)/TRTipSpeed;
            PTRInduced=gross*(postTRInduced-VZTR);
            QTR=(PTRInduced+PTRProfile)/limit(Omega,OmegaT*.2,OmegaT*1.2);
            QTRfiltered=Freewheel::filterLoad(postPreviousFiltered,QTR,p_EFMdata->deltaTime);
            cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_TR_MOMENTUM_TARGET_RESIDUAL"),root.residual);
            cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_TR_MOMENTUM_TRANSIENT_RESIDUAL"),ct-2*(postTRInduced/tip)*std::hypot(mu,z-postTRInduced/tip));
            cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_TR_GROSS_LB"),gross);
            cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_TR_INDUCED_FTPS"),postTRInduced);
            cockpitAPI.setParamNumber(DBG_TR_WAKE_THRUST,TTR);cockpitAPI.setParamNumber(DBG_TR_YAW_MOMENT,TTR*lTR);
        }
    } else postTRInduced=0;
    cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("POST_TR_UNSUPPORTED"),postSupported?0:1);

#if defined(AH6L_SEPARATION_CANDIDATE)
	if (tailSeparated) {
		// No residual filtered/profile shaft load from a physically absent TR.
		TTR = DWTR = LambdaTR = QTRfiltered = 0;
		cockpitAPI.setParamNumber(DBG_TR_WAKE_THRUST,0);
		cockpitAPI.setParamNumber(DBG_TR_YAW_MOMENT,0);
	}
#endif

	double XTR = -DragTR * 0.5 * p_EFMdata->rho_SlgFt3 * pow(VXTR, 2);
	double YTR = TTR * sin(GammaTR);
	double ZTR = -TTR * cos(GammaTR);
#if defined(AH6L_SEPARATION_CANDIDATE)
	if (tailSeparated) XTR = YTR = ZTR = 0;
#endif

	ForceComponent TRForce;
	TRForce.dir.x = XTR * Convert::lbf_to_N;
	TRForce.dir.y = -ZTR * Convert::lbf_to_N;
	TRForce.dir.z = YTR * Convert::lbf_to_N;
	TRForce.pos.x = -lTR * Convert::feetToMeter;
	TRForce.pos.y = hTR * Convert::feetToMeter;
	TRForce.pos.z = bTR * Convert::feetToMeter;
	aeroForces.push_back(TRForce);
	const double tailRotorPitchMoment = lTR * ZTR - hTR * XTR;
	const double tailRotorRollMoment = hTR * YTR + bTR * ZTR;
	const double tailRotorYawMoment = bTR * XTR + lTR * YTR;
	const double totalPitchMoment = bladeForcePitchMomentAverage + mainRotorHubPitchMoment + horizontalTailPitchMoment
		+ verticalTailPitchMoment + tailRotorPitchMoment + fuselagePitchMoment;
	const double totalRollMoment = bladeMomentAverageRoll + LMR + horizontalTailRollMoment + verticalTailRollMoment + tailRotorRollMoment;
	const double totalYawMoment = bladeForceYawMomentAverage - NMR + horizontalTailYawMoment + verticalTailYawMoment + tailRotorYawMoment + fuselageYawMoment;
	const double yawEquilibriumMoment = -NMR + verticalTailYawMoment + tailRotorYawMoment + fuselageYawStaticMoment;
	const double forwardIasKt = abs(VXB) * sqrt(p_EFMdata->rho / EFMData::SEA_LEVEL_RHO_KGM3) * Convert::feetToMeter * 1.94384;
	const double totalXForce = bladeForceAverageX + fuselageXForce + exposedParasiteXForce + horizontalTailXForce + verticalTailXForce + XTR;
	cockpitAPI.setParamNumber(DBG_TR_PITCH_MOMENT, tailRotorPitchMoment);
	cockpitAPI.setParamNumber(DBG_TOTAL_PITCH_MOMENT, totalPitchMoment);
	cockpitAPI.setParamNumber(DBG_TR_ROLL_MOMENT, tailRotorRollMoment);
	cockpitAPI.setParamNumber(DBG_TR_YAW_FORCE_MOMENT, tailRotorYawMoment);
	cockpitAPI.setParamNumber(DBG_TOTAL_ROLL_MOMENT, totalRollMoment);
	cockpitAPI.setParamNumber(DBG_TOTAL_YAW_MOMENT, totalYawMoment);
	cockpitAPI.setParamNumber(DBG_YAW_EQUILIBRIUM_MOMENT, yawEquilibriumMoment);
	cockpitAPI.setParamNumber(DBG_TR_X_FORCE, XTR);
	cockpitAPI.setParamNumber(DBG_TOTAL_X_FORCE, totalXForce);
	cockpitAPI.setParamNumber(DBG_FORWARD_IAS_KT, forwardIasKt);
}

// TR torque is included via QTRfiltered. todo: tune inertias/ratios
void AH6LAero::RotorDegreeOfFreedom(double engtorque)
{
	/* Summary of operation
	* Change in collective causes change in MR torque which changes the speed of the rotor, if engine torque is constant.
	* Engine governor tries to keep constant N2 speed, therefore with a change in N2 speed,
	* the governor will change fuel flow, which changes N1, which changes N2 speed and engine torque output.
	* this change in engine torque will correct rotor speed then match required torque of MR
	* // OmegaDot (angular accel)=torque/inertia
	*/


	// torque "required/used" by main rotor	
	QMRfiltered = Freewheel::filterLoad(QMRfiltered, QMR, p_EFMdata->deltaTime);
	// Rotor brake. MD 530F RFM 2-5: apply only after engine shutdown with the rotor at or below 195 rpm.
	// Above that the lining fades and the sudden stop damages the blades and strap pack.
	// Brake torque and the spin-down friction below are estimates (no figures in the manual), tuned for a ~25 s stop from 195 rpm.
	const double BRAKE_RPM_LIMIT = 195.0;
	double nrRpm = Omega / OmegaT * 475.0;
	bool brakeOverLimit = isRotorBrakeEngaged && nrRpm > BRAKE_RPM_LIMIT;
	double rotorBrakeTorque = 0.0;
	if (isRotorBrakeEngaged)
	{
		// tuned for JMR = 600; scaled with the inertia so the stopping time stays about 23 s from 195 rpm
		rotorBrakeTorque = (JMR / 600.0) * (brakeOverLimit ? 280.0 : LinInterp(Omega, OmegaT * 0.4, 0.0, 400.0, 600.0));
	}
	if (brakeOverLimit)
	{
		brakeOverLimitTime += p_EFMdata->deltaTime;
		if (brakeOverLimitTime > 3.0)// the sudden stop starts to wreck the strap packs / blades
		{
			brakeDamage = std::min(1.0, brakeDamage + 0.12 * p_EFMdata->deltaTime);
			for (int b = 0; b < NUM_BLADES; b++)
			{
				double& integ = p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
				integ = std::min(integ, 1.0 - 0.7 * brakeDamage);
			}
		}
	}
	else
	{
		brakeOverLimitTime = std::max(0.0, brakeOverLimitTime - p_EFMdata->deltaTime);
	}
	// MD 500 / MD 530F RFM: release the rotor brake during the last revolution, sudden stoppage damages the blades and drive train.
	// The last revolution here is below about 12 rpm (2.5% rotor speed). Still braking when the rotor stops is a sudden stoppage.
	bool brakeLastRev = isRotorBrakeEngaged && Omega > 0.003 * OmegaT && Omega < 0.025 * OmegaT;
	if (Omega > 0.05 * OmegaT)
	{
		rotorWasTurning = true;
	}
	else if (Omega <= 0.003 * OmegaT && rotorWasTurning)
	{
		rotorWasTurning = false;
		if (isRotorBrakeEngaged)
		{
			brakeDamage = std::max(brakeDamage, 0.3);// sudden stoppage: some blade / drive train damage
		}
	}
	// MD 500 RFM 2-5: holding the collective anywhere but full down while the rotor brake is applied can damage the strap pack.
	bool collectiveWithBrake = isRotorBrakeEngaged && Omega > 0.02 * OmegaT && p_flightControl->CollectiveInput > 0.10;
	if (collectiveWithBrake)
	{
		strapTime += p_EFMdata->deltaTime;
		if (strapTime > 1.0)
		{
			strapDamage = std::min(1.0, strapDamage + 0.12 * p_EFMdata->deltaTime);
			if (strapDamage >= 1.0 && !strapFailed)
			{
				strapFailed = true;// the strap pack gives out and a blade is lost
				p_Damage->elementIntegrity[BLADE_1_CENTER] = 0.0;
			}
		}
	}
	else
	{
		strapTime = std::max(0.0, strapTime - p_EFMdata->deltaTime);
	}
	{
		// a DCS repair puts the blade integrity back above what this code left it at last frame
		if ((brakeDamage > 0.0 || strapDamage > 0.0 || strapFailed) && p_Damage->elementIntegrity[BLADE_1_CENTER] > lastBrakeInteg + 0.05)
		{
			brakeDamage = 0.0;// repaired
			strapDamage = 0.0;
			strapFailed = false;
		}
		double worn = std::max(brakeDamage, strapDamage);
		if (worn > 0.0)
		{
			for (int b = strapFailed ? 1 : 0; b < NUM_BLADES; b++)
			{
				double& integ = p_Damage->elementIntegrity[BLADE_1_CENTER + b * 3];
				integ = std::min(integ, 1.0 - 0.7 * worn);
			}
		}
		lastBrakeInteg = p_Damage->elementIntegrity[BLADE_1_CENTER];
	}
	{
		static void* P_BRAKE_WARN = cockpitAPI.getParamHandle("ROTOR_BRAKE_WARN");
		double warn = 0.0;
		if (strapFailed) warn = 5.0;
		else if (strapDamage > 0.0) warn = 4.0;
		else if (collectiveWithBrake) warn = 3.0;
		else if (brakeDamage > 0.0) warn = 2.0;
		else if (brakeOverLimit) warn = 1.0;
		else if (brakeLastRev) warn = 6.0;
		cockpitAPI.setParamNumber(P_BRAKE_WARN, warn);
	}
#if R13_FRICTION
    double rotorFriction=R13Physics::friction(Omega,OmegaT);
#else
	// transmission / bearing / windage drag so the rotor spins down on its own after shutdown (estimate)
	// Spin-down with the engine off, shaped after a real Jet Ranger shutdown (about 3.4 min to stop, no brake): roughly 15 s to 50%
	// rotor speed, 100 s to 10% and 3.3 min to a stop (estimates, the manuals give no coast-down figure).
	// Total drag = (JMR/600) * (24 ft-lb + 0.79*Omega^2). The blade model already supplies about 0.24*Omega^2 of that
	// (fitted from flight tests), so only the difference is added. Scaling with JMR keeps the times if the inertia is changed later.
	double rotorFriction = 0.0;
	if (Omega > 0.0)
	{
		rotorFriction = engtorque < 50.0 ? std::max(0.0, (JMR / 600.0) * (24.0 + 0.79 * Omega * Omega) - 0.24 * Omega * Omega) : 12.0 + 30.0 * (Omega / OmegaT);
		if (engtorque < 50.0)
		{
			// bearing stiction: in a flight test the blade model alone kept pushing the rotor round at about 10 rpm (about 25 ft-lb,
			// probably wind), so below 5% rotor speed extra friction holds it, up to 60 ft-lb at a standstill
			rotorFriction += (JMR / 600.0) * 60.0 * std::max(0.0, 1.0 - Omega / (0.05 * OmegaT));
		}
	}
#endif
	double netMRTorque = -QMRfiltered - QTRfiltered - rotorBrakeTorque - rotorFriction;
	cockpitAPI.setParamNumber(DBG_MR_AERO_TORQUE, -QMRfiltered - QTRfiltered);

	// torque produced by engine pre-clutch
	double QEng = engtorque; // torque produced by N1 gas producer
	// Retain the legacy loss estimate, but continue its slope above nominal N2
	// so residual idle torque has a stable unloaded equilibrium (no RPM clamp).
	double N2torque = PowerTurbineLoss::torque(OmegaE, OmegaT);
	double netEngTorque = QEng - N2torque;// remaining torque available to turn MR
	cockpitAPI.setParamNumber(DBG_ENGINE_GROSS_TORQUE, QEng);
	cockpitAPI.setParamNumber(DBG_N2_ACCESSORY_TORQUE, N2torque);
	cockpitAPI.setParamNumber(DBG_ENGINE_NET_TORQUE, netEngTorque);
	cockpitAPI.setParamNumber(DBG_MR_AERO_LOAD_TORQUE, -QMRfiltered);
	cockpitAPI.setParamNumber(DBG_TR_LOAD_TORQUE, -QTRfiltered);
	cockpitAPI.setParamNumber(DBG_ROTOR_FRICTION_TORQUE, -rotorFriction);

	// Both shafts use a common MR reference speed/inertia. Apply equal/opposite
	// clutch transfer to the two equations, not an independent engine acceleration
	// after copying rotor speed. Existing power/loss curves remain unchanged.
	const double dt = p_EFMdata->deltaTime;
	const double oldEngineSpeed = OmegaE;
	const double oldRotorSpeed = Omega;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	const auto drivetrain = ComponentFailures::driveStep(p_Damage->componentState().driveDisconnected(),
		OmegaE, Omega, netEngTorque, netMRTorque, JE, JMR, dt);
#else
	const auto drivetrain = Freewheel::step(OmegaE, Omega, netEngTorque, netMRTorque, JE, JMR, dt);
#endif
	mainRotorDriveTorque = drivetrain.transmittedTorque;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	p_Damage->updateComponentDrive(dt, mainRotorDriveTorque * Convert::lbft_to_Nm);
#endif
	isClutchEngaged = drivetrain.engaged;
	netMRTorque += mainRotorDriveTorque;
	OmegaE = limit(drivetrain.engineSpeed, 0.0, OmegaT * 1.2);
	Omega = limit(drivetrain.rotorSpeed, 0.0, OmegaT * 1.2);
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	// Actual accepted rotor speed, not N1 or the independently turning N2 shaft.
	// Evaluate once per aerodynamic substep; retain the existing speed guard.
	p_Damage->updateRotorOverspeed(dt, Omega / OmegaT * 100.0);
#endif
	const bool speedGuard = OmegaE != drivetrain.engineSpeed || Omega != drivetrain.rotorSpeed;
	const double engineAccel = dt > 0.0 ? (OmegaE - oldEngineSpeed) / dt : 0.0;
	// Feed actual rotor acceleration back into next-step blade inertial shears.
	OmegaDot = dt > 0.0 ? (Omega - oldRotorSpeed) / dt : 0.0;
	cockpitAPI.setParamNumber(DBG_MR_CLUTCH, isClutchEngaged ? 1.0 : 0.0);
	cockpitAPI.setParamNumber(DBG_MR_ENGINE_TORQUE, mainRotorDriveTorque);
	cockpitAPI.setParamNumber(DBG_ROTOR_NET_TORQUE, netMRTorque);
	cockpitAPI.setParamNumber(DBG_MR_ACCEL, OmegaDot);
	cockpitAPI.setParamNumber(DBG_ENGINE_ACCEL, engineAccel);
	cockpitAPI.setParamNumber(DBG_CLUTCH_TRANSFER_TORQUE, mainRotorDriveTorque);
	cockpitAPI.setParamNumber(DBG_CLUTCH_TRANSFER_IMPULSE, drivetrain.transferImpulse);
	cockpitAPI.setParamNumber(DBG_CLUTCH_SLIP, OmegaE - Omega);
	cockpitAPI.setParamNumber(DBG_ENGINE_BALANCE_RESIDUAL, netEngTorque - mainRotorDriveTorque - JE * engineAccel);
	cockpitAPI.setParamNumber(DBG_ROTOR_BALANCE_RESIDUAL, netMRTorque - JMR * OmegaDot);
	cockpitAPI.setParamNumber(DBG_DRIVETRAIN_SPEED_GUARD, speedGuard ? 1.0 : 0.0);
	cockpitAPI.setParamNumber(DBG_ROTOR_BRAKE_TORQUE, -rotorBrakeTorque);
	OmegaTR = OmegaTR_T * Omega / OmegaT;
// SHADOW_LAB_BEGIN
#if AH6LENABLE_SHADOW_LAB
	labInput.drive.engineSpeed=oldEngineSpeed;labInput.drive.rotorSpeed=oldRotorSpeed;
	labInput.drive.engineGross=QEng;labInput.drive.engineLoss=N2torque;
	labInput.drive.mainDrive=-QMRfiltered;labInput.drive.tailLoad=-QTRfiltered;
	labInput.drive.brakeLoad=-rotorBrakeTorque;labInput.drive.frictionLoad=-rotorFriction;
	labInput.drive.engineJ=JE;labInput.drive.rotorJ=JMR;labInput.drive.reference=OmegaT;labInput.drive.dt=dt;
#endif
// SHADOW_LAB_END


	//----- Outputs for lua indicator script -----
	cockpitAPI.setParamNumber(EFM_N2_RPM, OmegaE / OmegaT * 100.0);
	cockpitAPI.setParamNumber(EFM_NR_RPM, Omega / OmegaT * 100.0);
}
