dofile(LockOn_Options.script_path.."command_defs.lua")

-- This device is used to help initialize clickable switches and to interface keyboard bindings with clickables
-- performClickableAction doesn't seem to send the command to the EFM, so dispatch_action is used for that

local update_rate = 0.1
make_default_activity(update_rate)
local dev = GetSelf()

-- Shared, append-only cockpit bindings; no EFM/native command renumbering.
dofile(LockOn_Options.script_path.."devices.lua")
local cockpitCatalogue = dofile(LockOn_Options.script_path.."CockpitBindings.lua")
local cockpitInput = dofile(LockOn_Options.script_path.."Systems/CockpitInput.lua")(cockpitCatalogue, devices, device_commands, dev)

local SHOW_CONTROLS  = get_param_handle("SHOW_CONTROLS")
local option_aimingMark = get_plugin_option_value("AH-6L","aimingMarkOption","local")
local pedalTrimOption = get_param_handle("TRIM_PEDALS_ENABLED")
local optionRead, optionValue = pcall(get_plugin_option_value,"AH-6L","trimPedals","local")
local option_trimPedals = optionRead and optionValue == true and 1 or 0
local trimModeOption = get_param_handle("TRIM_MODE")
local trimModeRead, trimModeValue = pcall(get_plugin_option_value,"AH-6L","trimMode","local")
local option_trimMode = trimModeRead and trimModeValue == 1 and 1 or 0
local rotorVibrationOption = get_param_handle("FFB_ROTOR_VIBRATION_STRENGTH")
local vibrationRead, vibrationValue = pcall(get_plugin_option_value,"AH-6L","ffbRotorVibration","local")
local option_rotorVibration = 0
if vibrationRead and (vibrationValue == 20 or vibrationValue == 40
    or vibrationValue == 60 or vibrationValue == 100) then
    option_rotorVibration = vibrationValue
end
-- DCS edit boxes can return strings or numbers. Invalid text uses defaults;
-- finite values retain the frequency range/nonnegative amplitude domain.
-- Amplitude multipliers have no upper clamp during calibration.
local function vibrationNumberOption(name, default, minimum, maximum)
    local ok, value = pcall(get_plugin_option_value,"AH-6L",name,"local")
    if not ok then return default end
    if type(value) == "string" then value = tonumber((value:gsub(",", "."))) end
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return default
    end
    value = math.max(minimum, value)
    return maximum and math.min(maximum, value) or value
end
local rotorFrequencyOption = get_param_handle("FFB_ROTOR_VIBRATION_FREQUENCY_MULTIPLIER")
local rotorIntensityOption = get_param_handle("FFB_ROTOR_VIBRATION_INTENSITY_MULTIPLIER")
local option_rotorFrequency = vibrationNumberOption("ffbRotorFrequencyMultiplier",5.0,0.5,10.0)
local option_rotorIntensity = vibrationNumberOption("ffbRotorIntensityMultiplier",1.0,0.0)
local cameraShakeOption = get_param_handle("BUFFET_CAMERA_SHAKE_STRENGTH")
local option_cameraShake = vibrationNumberOption("buffetCameraShake",50.0,0.0,100.0)


function post_initialize()
	pedalTrimOption:set(option_trimPedals)
	trimModeOption:set(option_trimMode)
	rotorVibrationOption:set(option_rotorVibration)
	rotorFrequencyOption:set(option_rotorFrequency)
	rotorIntensityOption:set(option_rotorIntensity)
	cameraShakeOption:set(option_cameraShake)
	SHOW_CONTROLS:set(0)
	dev:performClickableAction(device_commands.P_N2GovTrim,0)
	dev:performClickableAction(device_commands.CP_N2GovTrim,0)
    local birth = LockOn_Options.init_conditions.birth_place
    if birth=="AIR_HOT" or birth=="GROUND_HOT" then
		dev:performClickableAction(device_commands.throttleIdleCutoff,0)
		dev:performClickableAction(device_commands.throttle,1)
		dev:performClickableAction(device_commands.batterySwitch,1) 
		dev:performClickableAction(device_commands.generatorSwitch,1)
		dev:performClickableAction(device_commands.inverterSwitch,1)
		dev:performClickableAction(device_commands.MasterRadioSw,1)
		get_param_handle("DC_Bus_Voltage"):set(28)-- allows electronics to be on before closing briefing window
    elseif birth=="GROUND_COLD" then
		dev:performClickableAction(device_commands.throttleIdleCutoff, 1)
		dev:performClickableAction(device_commands.throttle,-1)
		dev:performClickableAction(device_commands.batterySwitch,0) 
		dev:performClickableAction(device_commands.generatorSwitch,0)
		dev:performClickableAction(device_commands.inverterSwitch,0)
		dev:performClickableAction(device_commands.MasterRadioSw,0)
    end
	
	if option_aimingMark == 0 then
		set_aircraft_draw_argument_value(510,1)
	else
		set_aircraft_draw_argument_value(510,0)
	end
	
	if option_aimingMark == 1 then
		set_aircraft_draw_argument_value(511,0)
	elseif option_aimingMark == 2 then
		set_aircraft_draw_argument_value(511,0.25)
	elseif option_aimingMark == 3 then
		set_aircraft_draw_argument_value(511,0.5)
	elseif option_aimingMark == 4 then
		set_aircraft_draw_argument_value(511,0.75)
	end

	--show_param_handles_list()--see all param handles in-game
end



dev:listen_command(Keys.BattSwitch)
dev:listen_command(Keys.ExtPwrSwitch)
dev:listen_command(Keys.ThrottleIncrease)
dev:listen_command(Keys.ThrottleDecrease)
dev:listen_command(Keys.ThrottleCutoff)
dev:listen_command(Keys.throttleAxis)
dev:listen_command(Keys.RotorBrakeToggle)
dev:listen_command(Keys.iCommandPlane_ShowControls)

function SetCommand(command,value)
	if cockpitInput(command,value) then return end
	PwrSwpos = get_cockpit_draw_argument_value(17)
	Throtpos = get_cockpit_draw_argument_value(154)
	CutOffpos = get_cockpit_draw_argument_value(155)
	if command == Keys.BattSwitch then
		if PwrSwpos == 1 then
			dev:performClickableAction(device_commands.batterySwitch,0)
			dispatch_action(nil,device_commands.batterySwitch,0)
		elseif PwrSwpos < 1 then
			dev:performClickableAction(device_commands.batterySwitch,1)
			dispatch_action(nil,device_commands.batterySwitch,1)
		end
	elseif command == Keys.ExtPwrSwitch then
		if PwrSwpos == -1 then
			dev:performClickableAction(device_commands.batterySwitch,0)
			dispatch_action(nil,device_commands.batterySwitch,0)
		elseif PwrSwpos > -1 then
			dev:performClickableAction(device_commands.batterySwitch,-1)
			dispatch_action(nil,device_commands.batterySwitch,-1)
		end
	elseif command==Keys.throttleAxis then
		-- DCS axis -1 = full open, +1 = idle. Use the existing clickable path
		-- for the twist-grip animation/idle stop and dispatch the same value to
		-- both the engine and fuel cutoff handler in the EFM. Cutoff remains separate.
		local amount = math.max(0, math.min(1, (1 - value) / 2))
		dev:performClickableAction(device_commands.throttle,amount)
		dispatch_action(nil,device_commands.throttle,amount)
	elseif command==Keys.ThrottleIncrease then
		local amount = Throtpos + 0.005
		if amount > 0.998 then
			amount = 0.998
		end
		dev:performClickableAction(device_commands.throttle,amount)
		dispatch_action(nil,device_commands.throttle,amount)
	elseif command==Keys.ThrottleDecrease then
		dev:performClickableAction(device_commands.throttle,Throtpos - 0.005)
		dispatch_action(nil,device_commands.throttle,Throtpos - 0.005)
	elseif command==Keys.ThrottleCutoff then
		dev:performClickableAction(device_commands.throttleIdleCutoff,1-CutOffpos)
		dispatch_action(nil,device_commands.throttleIdleCutoff,1-CutOffpos)
	elseif command == Keys.RotorBrakeToggle then
		local brakePos = 1 - get_cockpit_draw_argument_value(151)-- toggle the handle (arg 151)
		dev:performClickableAction(device_commands.rotorBrake,brakePos)
		dispatch_action(nil,device_commands.rotorBrake,brakePos)
		print_message_to_user(brakePos > 0.5 and "AH6L_Rotor brake ON" or "AH6L_Rotor brake OFF", 3)
	elseif command == Keys.iCommandPlane_ShowControls then
		SHOW_CONTROLS:set(1-SHOW_CONTROLS:get())
		
		
	elseif command == device_commands.throttle then
		if CutOffpos==0 and value<0 then
			dev:performClickableAction(device_commands.throttle,0)--stop throttle from moving past idle stop
		elseif CutOffpos==1 and value>0 then
			dev:performClickableAction(device_commands.throttleIdleCutoff,0)--cutoff snaps into locked position
		end

	end
end

external_power = get_param_handle("EXTERNAL_POWER")
external_power:set(0)

dev:listen_event("GroundPowerOn")
dev:listen_event("GroundPowerOff")
function CockpitEvent(event,val)
    if event == "GroundPowerOn" then
        external_power:set(1)
    elseif event == "GroundPowerOff" then
        external_power:set(0)
    end
end

function update()
	-- Re-publish the saved startup option; no command/acknowledgment handshake.
	pedalTrimOption:set(option_trimPedals)
	trimModeOption:set(option_trimMode)
	rotorVibrationOption:set(option_rotorVibration)
	rotorFrequencyOption:set(option_rotorFrequency)
	rotorIntensityOption:set(option_rotorIntensity)
	cameraShakeOption:set(option_cameraShake)
	-- Update connector positions on collectives
	get_clickable_element_reference("PNT_159"):update()-- Pilot LL
	get_clickable_element_reference("PNT_157"):update()-- Pilot Clk Reset
	get_clickable_element_reference("PNT_158"):update()-- Pilot N2 gov
	--get_clickable_element_reference("PNT_156"):update()-- Pilot VAW reset
	get_clickable_element_reference("PNT_155"):update()-- Pilot Idle stop
	--get_clickable_element_reference("PNT_160"):update()-- Pilot starter button
	get_clickable_element_reference("PNT_154"):update()-- Pilot throttle

	get_clickable_element_reference("PNT_165"):update()-- CoPilot LL
	get_clickable_element_reference("PNT_163"):update()-- CoPilot Clk Reset
	get_clickable_element_reference("PNT_164"):update()-- CoPilot N2 gov
	--get_clickable_element_reference("PNT_162"):update()-- CoPilot VAW reset
	--get_clickable_element_reference("PNT_161"):update()-- CoPilot throttle
	--get_clickable_element_reference("PNT_166"):update()-- CoPilot starter button

	--print_message_to_user(FMtest:get())
end


need_to_be_closed = false -- close lua state after initialization

-- Appended only to the TEMPORARY trial copy of EFM_Helper.lua. Original helper
-- callbacks remain the owners of all normal controls and updates. No keybind,
-- model-argument write, automatic failure or private-profile/export modification.
local skidTrialOriginalCommand = SetCommand
local skidTrialOriginalUpdate = update
local skidTrialPending
local skidTrialCount = get_param_handle("AH6L_SKID_TEST_COUNT")
local skidTrialLeft = get_param_handle("AH6L_SKID_TEST_LEFT")
local skidTrialRight = get_param_handle("AH6L_SKID_TEST_RIGHT")
local skidTrialEvents = get_param_handle("AH6L_SKID_TEST_EVENTS")

local function skidTrialReport(text)
    print_message_to_user("SKID TEST: "..text)
    if log and log.write and log.INFO then log.write("AH6L_SKID_TRIAL", log.INFO, text) end
end

local function skidTrialSupport(label)
    local values = {}
    for index=0,3 do
        local suffix = tostring(index)
        local seen = get_param_handle("AH6L_SKID_SUPPORT_SEEN_"..suffix):get()
        local force = get_param_handle("AH6L_SKID_SUPPORT_FORCE_"..suffix):get()
        local integrity = get_param_handle("AH6L_SKID_SUPPORT_INTEGRITY_"..suffix):get()
        local compression = get_param_handle("AH6L_SKID_SUPPORT_COMPRESSION_"..suffix):get()
        values[#values+1] = string.format("%d: samples=%.0f F=%.1f integrity=%.3f compression=%.4f",
            index, seen, force, integrity, compression)
    end
    if log and log.write and log.INFO then
        log.write("AH6L_SKID_TRIAL", log.INFO,
            label.." contacts [0=LF,1=RF,2=LR,3=RR] "..table.concat(values,"; "))
    end
end

dev:listen_command(10090)
dev:listen_command(10091)

function SetCommand(command, value)
    if command ~= 10090 and command ~= 10091 then
        return skidTrialOriginalCommand(command, value)
    end
    if value ~= 1 then return end
    local side = command == 10090 and "LEFT" or "RIGHT"
    skidTrialPending = {side=side, count=skidTrialCount:get(), time=get_model_time()}
    skidTrialReport(side.." button received; forwarding to EFM")
    skidTrialSupport("BEFORE "..side)
    -- Explicit 3000-series dispatch follows the established native switch path.
    -- Keep the saved 10090/10091 binding identities unchanged.
    dispatch_action(nil, command == 10090 and 3998 or 3999, 1)
end

function update()
    skidTrialOriginalUpdate()
    if not skidTrialPending or get_model_time()-skidTrialPending.time < .5 then return end
    local p = skidTrialPending
    local elapsed = get_model_time()-p.time
    if p.reported and elapsed < 3 then return end
    if p.reported then
        skidTrialSupport("AFTER 3s "..p.side)
        skidTrialPending = nil
        return
    end
    p.reported = true
    local ack = skidTrialCount:get() > p.count
    local left = skidTrialLeft:get()
    local right = skidTrialRight:get()
    local a156 = get_aircraft_draw_argument_value(156)
    local a157 = get_aircraft_draw_argument_value(157)
    skidTrialReport(string.format("%s EFM ack=%s; broken L/R=%.0f/%.0f; draw 156/157=%.2f/%.2f; events=%.0f",
        p.side, tostring(ack), left, right, a156, a157, skidTrialEvents:get()))
    skidTrialSupport("AFTER 0.5s "..p.side)
end

-- Appended only to the WIP EFM helper after the accepted skid relay.
-- Original handlers retain every existing control/update. No key assignments.
local componentTrialOriginalCommand = SetCommand
local componentTrialOriginalUpdate = update
local componentTrialPending = {}
local componentTrialLabels = {
    [10092]="ENGINE CORE 50%", [10093]="ENGINE CORE FAILURE",
    [10094]="ENGINE OIL LEAK", [10095]="MAIN DRIVE DISCONNECT",
    [10096]="DAMAGE STATUS",
    [10097]="MAIN FUEL LEAK MINOR", [10098]="MAIN FUEL LEAK MODERATE", [10099]="MAIN FUEL LEAK SEVERE",
    [10100]="AFT FUEL LEAK MINOR", [10101]="AFT FUEL LEAK MODERATE", [10102]="AFT FUEL LEAK SEVERE",
}
local function componentTrialValue(name)
    return get_param_handle(name):get()
end
local function componentTrialReport(text)
    print_message_to_user("DAMAGE TEST: "..text)
    if log and log.write and log.INFO then log.write("AH6L_COMPONENT_TRIAL", log.INFO, text) end
end
for command=10092,10102 do dev:listen_command(command) end

function SetCommand(command, value)
    if not componentTrialLabels[command] then return componentTrialOriginalCommand(command, value) end
    if value ~= 1 then return end
    local native = command<=10096 and command-6100 or command-6157
    componentTrialPending[#componentTrialPending+1] = {
        label=componentTrialLabels[command], native=native,
        count=componentTrialValue("AH6L_COMPONENT_TEST_COUNT"), time=get_model_time(),
    }
    componentTrialReport(componentTrialLabels[command].." received; forwarding to EFM")
    dispatch_action(nil, native, 1)
end

function update()
    componentTrialOriginalUpdate()
    for index=#componentTrialPending,1,-1 do
        local p=componentTrialPending[index]
        if get_model_time()-p.time >= .5 then
            local ack=componentTrialValue("AH6L_COMPONENT_TEST_COUNT")>p.count
            componentTrialReport(string.format(
                "%s EFM ack=%s; core=%.0f%% power=%.0f%% oil=%.0f%% lubeWear=%.0f%% out=%.0f driveOff=%.0f; fuel M/A lvl=%.0f/%.0f leak=%.2f/%.2f kg/min; abuse/driveWear=%.0f/%.0f%% causes=%.0f; lastHit cell=%.0f integrity=%.2f",
                p.label, tostring(ack),
                100*componentTrialValue("AH6L_DMG_ENGINE_CORE"),
                100*componentTrialValue("AH6L_DMG_POWER_SCALE"),
                100*componentTrialValue("AH6L_DMG_OIL_FRACTION"),
                100*componentTrialValue("AH6L_DMG_LUBE_WEAR"),
                componentTrialValue("AH6L_DMG_ENGINE_OUT"),
                componentTrialValue("AH6L_DMG_DRIVE_DISCONNECTED"),
                componentTrialValue("AH6L_DMG_FUEL_MAIN_LEVEL"),componentTrialValue("AH6L_DMG_FUEL_AFT_LEVEL"),
                60*componentTrialValue("AH6L_DMG_FUEL_MAIN_KG_S"),60*componentTrialValue("AH6L_DMG_FUEL_AFT_KG_S"),
                100*componentTrialValue("AH6L_DMG_ENGINE_ABUSE"),100*componentTrialValue("AH6L_DMG_DRIVE_WEAR"),
                componentTrialValue("AH6L_DMG_CAUSES_ENABLED"),
                componentTrialValue("AH6L_DMG_HIT_CELL"),componentTrialValue("AH6L_DMG_HIT_INTEGRITY")))
            table.remove(componentTrialPending,index)
        end
    end
end
