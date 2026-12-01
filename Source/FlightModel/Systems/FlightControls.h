#pragma once

// Flight controls in the AH-6L are very simple. Other aircraft will require hydraulics and flight control systems (FCS, SAS etc.)

class FlightControls
{
private:
	
public:
	enum class TrimMode { Instant = 0, ForceFeedback = 1 };
	TrimMode trimMode = TrimMode::Instant;
	FlightControls() {}
	~FlightControls() {}

	EDPARAM cockpitAPI;

	double CollectiveInput = 0.0;// Raw collective input
	double PedalInput = 0.0;	// Raw pedal input	
	double PitchInput = 0.0;	// Raw pitch input
	double RollInput = 0.0;		// Raw roll input

	double rollTrim = 0.0;
	double pitchTrim = 0.0;
	double pedalTrim = 0.0;
	bool pedalTrimEnabled = false; // Optional twist-stick aid; off by default.

	double pitchOutput = 0.0;
	double rollOutput = 0.0;
	double pedalOutput = 0.0; // Effective command; PedalInput remains the raw axis.

	// Both modes keep inputs live, without centre waits or output holds.
	// Instant captures software offsets on press; FFB captures force centres
	// on release and uses the physical cyclic position directly for control.
	bool trimHeld = false; // Button edge detection only.

	// These are used for the controls indicator
	void* PITCH_INPUT = cockpitAPI.getParamHandle("PITCH_INPUT");
	void* ROLL_INPUT = cockpitAPI.getParamHandle("ROLL_INPUT");
	void* PEDAL_INPUT = cockpitAPI.getParamHandle("PEDAL_INPUT");
	void* COLLECTIVE_INPUT = cockpitAPI.getParamHandle("COLLECTIVE_INPUT");

	void init()
	{
		CollectiveInput = 0.0;
		PedalInput = 0.0;
		PitchInput = 0.0;
		RollInput = 0.0;
		rollTrim = 0.0;
		pitchTrim = 0.0;
		pedalTrim = 0.0;
		pedalTrimEnabled = false;
		trimMode = TrimMode::Instant;
		trimHeld = false;
		pitchOutput = 0.0;
		rollOutput = 0.0;
		pedalOutput = 0.0;
	}

	void setPedalTrimEnabled(bool enabled)
	{
		pedalTrimEnabled = enabled;
		if (!enabled) pedalTrim = 0.0;
	}

	void setTrimMode(TrimMode mode)
	{
		if (trimMode == mode) return;
		resetTrim(); // Do not reinterpret old software offsets as force centres.
		trimMode = mode;
		update();
	}

	// Internal pitch uses -JoystickPitch; DCS FFB centres use the device axis sign.
	double forceCenterPitch() const { return trimMode == TrimMode::ForceFeedback ? -pitchTrim : 0.0; }
	double forceCenterRoll() const { return trimMode == TrimMode::ForceFeedback ? rollTrim : 0.0; }
	double forceFactor() const { return trimMode == TrimMode::ForceFeedback && trimHeld ? 0.0 : 1.0; }

	// Same button/IDs in both modes. Always read current axes, not stale output.
	void setTrimmer(const float value)
	{
		if (value > 0.5f)
		{
			if (!trimHeld)
			{
				trimHeld = true;
				if (trimMode == TrimMode::Instant)
				{
					pitchTrim = limit(trimmedAxis(PitchInput, 0.0, pitchTrim), -1, 1);
					rollTrim = limit(trimmedAxis(RollInput, 0.0, rollTrim), -1, 1);
					if (pedalTrimEnabled)
						pedalTrim = limit(trimmedAxis(PedalInput, 0.0, pedalTrim), -1, 1);
				}
				update();
			}
		}
		else if (trimHeld)
		{
			if (trimMode == TrimMode::ForceFeedback)
			{
				pitchTrim = limit(PitchInput, -1, 1);
				rollTrim = limit(RollInput, -1, 1);
				if (pedalTrimEnabled)
					pedalTrim = limit(trimmedAxis(PedalInput, 0.0, pedalTrim), -1, 1);
			}
			trimHeld = false;
			update();
		}
	}

	// 'Trimmer reset': cyclic neutral back to the stick centre
	void resetTrim()
	{
		pitchTrim = 0.0;
		rollTrim = 0.0;
		pedalTrim = 0.0;
		trimHeld = false;
	}

	void release()
	{
		CollectiveInput = 0.0;
		PedalInput = 0.0;
		PitchInput = 0.0;
		RollInput = 0.0;
		rollTrim = 0.0;
		pitchTrim = 0.0;
		pedalTrim = 0.0;
		pedalTrimEnabled = false;
		trimMode = TrimMode::Instant;
		trimHeld = false;
		pitchOutput = 0.0;
		rollOutput = 0.0;
		pedalOutput = 0.0;
	}

	void setPedLeft()
	{
		PedalInput = limit(PedalInput + 0.008, -1.0, 1.0);
	}
	void setPedRight()
	{
		PedalInput = limit(PedalInput - 0.008, -1.0, 1.0);
	}
	void setPedStop()
	{
		PedalInput = limit(PedalInput, -0.5, 0.5);
	}
	void setCollUp()
	{
		CollectiveInput = limit(CollectiveInput + 0.007, 0, 1.0);
	}
	void setCollDown()
	{
		CollectiveInput = limit(CollectiveInput - 0.007, 0, 1.0);
	}
	void setCyclicForward()
	{
		PitchInput = limit(PitchInput + 0.007, -1.0, 1.0);
	}
	void setCyclicBack()
	{
		PitchInput = limit(PitchInput - 0.007, -1.0, 1.0);
	}
	void setCyclicLeft()
	{
		RollInput = limit(RollInput - 0.007, -1.0, 1.0);
	}
	void setCyclicRight()
	{
		RollInput = limit(RollInput + 0.007, -1.0, 1.0);
	}

	/*
	void setCommand(int command, const float value)
	{
		if (command == JoystickRoll)
		{
			RollInput = limit(value, -1.0, 1.0);
		}
		else if (command == JoystickPitch)
		{
			PitchInput = limit(-value, -1.0, 1.0);
		}
		else if (command == JoystickYaw)
		{
			PedalInput = limit(-value, -1.0, 1.0);
		}
		else if (command == JoystickThrottle)
		{
			CollectiveInput = limit(((-value + 1.0) / 2.0), 0.0, 1.0);
		}

		else if (command == trimUp)
		{
			pitchTrim = limit(flightControls.pitchTrim - 0.0015, -1, 1);
		}
		else if (command == trimDown)
		{
			pitchTrim = limit(flightControls.pitchTrim + 0.0015, -1, 1);
		}
		else if (command == trimLeft)
		{
			rollTrim = limit(flightControls.rollTrim - 0.0015, -1, 1);
		}
		else if (command == trimRight)
		{
			rollTrim = limit(flightControls.rollTrim + 0.0015, -1, 1);
		}
	}*/

	// Stick to control mapping with trim. A real trimmed stick still reaches both mechanical stops: trim moves where the
	// stick rests, it does not take away travel. So the output is scaled on each side of the trimmed position so that full
	// forward stick always gives full forward control and full aft stick full aft control, whatever the trim.
	// (Before, output = stick + trim, so +72% forward trim left only -28% of aft control at full aft stick.)
	static double trimmedAxis(double stick, double ref, double trim)
	{
		double u = stick - ref;						// stick movement from the position it had when the trim was set
		if (u >= 0.0)
		{
			double room = 1.0 - ref;				// stick travel left towards the forward stop
			if (room < 0.05) room = 0.05;
			return trim + u * (1.0 - trim) / room;	// reaches +1.0 at full forward stick
		}
		double room = 1.0 + ref;					// stick travel left towards the aft stop
		if (room < 0.05) room = 0.05;
		return trim + u * (1.0 + trim) / room;		// reaches -1.0 at full aft stick
	}
	void update()
	{
		pitchOutput = trimMode == TrimMode::ForceFeedback ? PitchInput : limit(trimmedAxis(PitchInput, 0.0, pitchTrim), -1, 1);
		rollOutput = trimMode == TrimMode::ForceFeedback ? RollInput : limit(trimmedAxis(RollInput, 0.0, rollTrim), -1, 1);
		pedalOutput = pedalTrimEnabled ? limit(trimmedAxis(PedalInput, 0.0, pedalTrim), -1, 1) : PedalInput;

		//----- for lua Control Indicator ------------------------
		cockpitAPI.setParamNumber(PITCH_INPUT, pitchOutput);
		cockpitAPI.setParamNumber(ROLL_INPUT, rollOutput);
		cockpitAPI.setParamNumber(PEDAL_INPUT, pedalOutput);
		cockpitAPI.setParamNumber(COLLECTIVE_INPUT, CollectiveInput);
	}

};
