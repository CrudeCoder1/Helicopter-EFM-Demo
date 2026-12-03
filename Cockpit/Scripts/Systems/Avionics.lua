dofile(LockOn_Options.script_path.."command_defs.lua")
dofile(LockOn_Options.script_path.."utilityFunctions.lua")

local dev = GetSelf()
local mainPanelDev = GetDevice(0)
local sensor_data = get_base_data()
local lfs = require("lfs")
local yawRecordEnable=get_param_handle("AH6L_YAW_RECORD_ENABLE")
local yawRecordMark=get_param_handle("AH6L_YAW_RECORD_MARK")
yawRecordEnable:set(0);yawRecordMark:set(0)
local debugCsvPath = lfs.writedir() .. "Logs\\AH6L_EFM_Debug.csv"
-- CSV rows remain in memory until recording stops. The cap creates part files for very long captures.
local DEBUG_CSV_BUFFER_MAX_S = 1800
local DEBUG_CSV_HEADER = "time_s,pa_ft,agl_ft,efm_pa_vs_fpm,efm_airspeed_kt,weight_lb,collective_pct,pedal_pct,cyclic_pitch_pct,cyclic_roll_pct,stick_pitch_pct,stick_roll_pct,trim_pitch_pct,trim_roll_pct,pitch_deg,roll_deg,pitch_rate_dps,yaw_rate_dps,aft_authority_pct,n1_pct,n2_pct,nr_pct,torque_psi,mr_thrust_lb,mr_ct,mr_lambda,mr_downwash,mr_mu,mr_torque_ftlb,mr_clutch,retreat_aoa_deg,retreat_pitch_deg,advance_aoa_deg,advance_pitch_deg,mr_roll_moment_ftlb,mr_pitch_moment_ftlb,mr_coning_deg,mr_flap_long_deg,mr_flap_lat_deg,mr_accel_rads2,mr_aero_torque_ftlb,mr_engine_torque_ftlb,body_vz_fts,mr_blade_roll_moment_ftlb,mr_blade_pitch_moment_ftlb,mr_blade_force_x_lb,mr_blade_force_y_lb,mr_blade_force_z_lb,mr_force_pitch_moment_ftlb,mr_tilt_long_deg,mr_tilt_lat_deg,mr_torque_reaction_ftlb,tr_yaw_moment_ftlb,shadow_wake_induced,shadow_wake_inflow,shadow_wake_skew_deg,shadow_wake_tail,shadow_wake_regime,shadow_wake_ht,shadow_wake_vt,shadow_wake_tr,shadow_wake_ht_x,shadow_wake_ht_z,shadow_wake_vt_x,shadow_wake_vt_z,shadow_wake_tr_x,shadow_wake_tr_z,legacy_wake_downwash,legacy_wake_inflow,ht_wake_aoa_base_deg,ht_wake_aoa_deg,ht_wake_aoa_delta_deg,ht_wake_moment_ftlb,ht_wake_vx_base_fts,ht_wake_vz_base_fts,ht_wake_vx_fts,ht_wake_vz_fts,vt_wake_beta_base_deg,vt_wake_beta_deg,vt_wake_beta_delta_deg,vt_wake_moment_ftlb,tr_wake_mux_base,tr_wake_muz_base,tr_wake_mux,tr_wake_muz,tr_wake_thrust_lb,fuselage_pitch_moment_ftlb\n"
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",mr_hub_pitch_moment_ftlb,vt_pitch_moment_ftlb,tr_pitch_moment_ftlb,total_pitch_moment_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",ht_flow_aoa_deg,ht_rate_aoa_deg,ht_incidence_deg,ht_poststall_blend\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",forward_ias_kt,mr_x_force_lb,fuselage_x_force_lb,ht_x_force_lb,vt_x_force_lb,tr_x_force_lb,total_x_force_lb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",exposed_parasite_x_force_lb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",mr_force_roll_moment_ftlb,mr_force_yaw_moment_ftlb,mr_hub_roll_moment_ftlb,mr_hub_yaw_moment_ftlb,ht_roll_moment_ftlb,ht_yaw_moment_ftlb,vt_roll_moment_ftlb,vt_yaw_moment_ftlb,tr_roll_moment_ftlb,tr_yaw_force_moment_ftlb,fuselage_yaw_moment_ftlb,total_roll_moment_ftlb,total_yaw_moment_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",fuselage_yaw_static_moment_ftlb,fuselage_yaw_damping_moment_ftlb,yaw_equilibrium_moment_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",vt_incidence_deg\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",cockpit_ias_kt,cockpit_vs_fpm\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",engine_gross_torque_ftlb,n2_accessory_torque_ftlb,engine_net_torque_ftlb,mr_aero_load_torque_ftlb,tr_load_torque_ftlb,rotor_friction_torque_ftlb,rotor_net_torque_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",ias_needle_argument\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",event_marker\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",shaft_reaction_target_ftlb,shaft_reaction_embedded_ftlb,shaft_reaction_correction_ftlb,shaft_reaction_residual_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",throttle_pct,clutch_transfer_torque_ftlb,clutch_transfer_impulse_ftlbs,clutch_slip_rads,engine_accel_rads2,engine_balance_residual_ftlb,rotor_balance_residual_ftlb,drivetrain_speed_guard,rotor_brake_torque_ftlb\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",mr_ct_standard,mr_axial_flow_mu,mr_inflow_sign_residual,mr_pure_aero_load_torque_ftlb,mr_nonaero_load_torque_ftlb,mr_aero_drive_power_hp,mr_disk_upflow\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",wake_target_induced,wake_empirical_blend,wake_axial_over_hover\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",ht_wake_vy_fts,vt_wake_vx_fts,vt_wake_vy_fts,vt_wake_vz_fts,aero_density_slugft3,ht_shield_speed_factor\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",sh_wake_sample_time_s,sh_hub_vx_fts,sh_hub_vy_fts,sh_hub_vz_fts,sh_wake_ht_x_fts,sh_wake_ht_y_fts,sh_wake_ht_z_fts,sh_wake_vt_x_fts,sh_wake_vt_y_fts,sh_wake_vt_z_fts,sh_wake_tr_x_fts,sh_wake_tr_y_fts,sh_wake_tr_z_fts,sh_wake_ht_delay_s,sh_wake_valid,sh_wake_history_ready,sh_ht_pitch_moment_ftlb,sh_vt_yaw_moment_ftlb,sh_rotor_uniform_j_slugft2,sh_blade_moments_valid,sh_inertia_rotor_accel_rads2,sh_loss_rotor_accel_rads2,sh_shaft_engine_accel_rads2,sh_shaft_rotor_accel_rads2,sh_legacy_friction_step_ftlb,sh_drive_energy_residual_ftlb,sh_clutch_dissipation_ftlb,sh_drive_valid,sh_wake_ht_coverage,sh_wake_source_vi_fts\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",sh_step_dt_s\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",fm_profile_requested,fm_profile_active,fm_profile_status,fm_profile_rejected,fm_physics_revision\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",exp_ht_transport_delay_s,exp_ht_transport_weight,exp_ht_source_current_fts,exp_ht_source_applied_fts,exp_ht_transport_history_ready,exp_ht_transport_clamped\n")
DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ",exp_vt_wake_coupled,exp_vt_wake_vz_base_fts,exp_vt_wake_vertical_fts,exp_vt_pitch_delta_ftlb,exp_vt_yaw_delta_ftlb\n")
local bladeLoadingChannels = dofile(LockOn_Options.script_path.."Systems/BladeLoadingChannels.lua")
local finDirectionChannels = dofile(LockOn_Options.script_path.."Systems/FinDirectionChannels.lua")
local numericalChannels = dofile(LockOn_Options.script_path.."Systems/NumericalChannels.lua")
local sectionFlowChannels = dofile(LockOn_Options.script_path.."Systems/SectionFlowChannels.lua")
local wakeCurvatureChannels = dofile(LockOn_Options.script_path.."Systems/WakeCurvatureChannels.lua")
local extraChannels = {}
for _, channel in ipairs(bladeLoadingChannels) do extraChannels[#extraChannels+1] = channel end
for _, channel in ipairs(finDirectionChannels) do extraChannels[#extraChannels+1] = channel end
for _, channel in ipairs(numericalChannels) do extraChannels[#extraChannels+1] = channel end
for _, channel in ipairs(sectionFlowChannels) do extraChannels[#extraChannels+1] = channel end
for _, channel in ipairs(wakeCurvatureChannels) do extraChannels[#extraChannels+1] = channel end
for _, channel in ipairs(extraChannels) do
	DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ","..channel[1].."\n")
end
local EngineStatusRecorder = dofile(LockOn_Options.script_path.."Systems/EngineStatusRecorder.lua")
local engineStatus = EngineStatusRecorder.new(get_param_handle)
for _, name in ipairs(EngineStatusRecorder.headers) do
	DEBUG_CSV_HEADER = DEBUG_CSV_HEADER:gsub("\n$", ","..name.."\n")
end
local debugCsvRows = {}
local debugCsvPart = 1
local debugCsvStarted = nil
local DEBUG_PERIOD_S = 0.5
local debugLast = -1000
-- CSV can sample faster than the readable overlay and dcs.log output. Adjust without rebuilding the EFM.
local DEBUG_CSV_PERIOD_S = 0.1
local debugCsvLast = -1000
local lastPA, lastPAtime = nil, nil
local lastCsvPA, lastCsvPAtime = nil, nil
local debugEventMarkerPending = false

local function saveDebugCsvBuffer(continueRecording)
	if #debugCsvRows == 0 then return end
	local path = debugCsvPart == 1 and debugCsvPath or debugCsvPath:gsub("%.csv$", string.format("_part%02d.csv", debugCsvPart))
	local file = io.open(path, "w")
	if file then
		file:write(table.concat(debugCsvRows, ""))
		file:close()
	end
	debugCsvRows = continueRecording and {DEBUG_CSV_HEADER} or {}
	debugCsvPart = debugCsvPart + 1
	debugCsvStarted = nil
end
local update_time_step = 0.05  
make_default_activity(update_time_step)

DCbusVoltage  = get_param_handle("DC_Bus_Voltage")

local meters_to_feet = 3.2808399
local feet_per_meter_per_minute = meters_to_feet * 60
local radian_to_degree = 57.2957795
local KG_TO_POUNDS = 2.20462
local InHg_to_Pa = 3386.39


local ALT_PRESSURE_MAX = 31.00 -- in Hg
local ALT_PRESSURE_MIN = 28.10 -- in Hg
local ALT_PRESSURE_STD = 29.92 -- in Hg
local alt_setting = ALT_PRESSURE_STD

local MAG_HEADING = get_param_handle("MAG_HEADING")

local alt_10k = get_param_handle("ALT_10000") -- 0 to 100,000
local alt_1k = get_param_handle("ALT_1000") -- 0 to 10,000
local alt_100s = get_param_handle("ALT_100") -- 0 to 1000
local alt_adj_Nxxx = get_param_handle("ALT_ADJ_Nxxx") -- 1st digit, 0-10 is input
local alt_adj_xNxx = get_param_handle("ALT_ADJ_xNxx") -- 2nd digit, 0-10 input
local alt_adj_xxNx = get_param_handle("ALT_ADJ_xxNx") -- 3rd digit, 0-10 input
local alt_adj_xxxN = get_param_handle("ALT_ADJ_xxxN") -- 4th digit, 0-10 input
local alt_adj_MBNxxx = get_param_handle("ALT_ADJ_MBNxxx") -- 
local alt_adj_MBxNxx = get_param_handle("ALT_ADJ_MBxNxx") -- 
local alt_adj_MBxxNx = get_param_handle("ALT_ADJ_MBxxNx") -- 
local alt_adj_MBxxxN = get_param_handle("ALT_ADJ_MBxxxN") -- 
alt_10k:set(0.0)
alt_1k:set(0.0)
alt_100s:set(0.0)

local current_Ralt = get_param_handle("CURRENT_RALT")
local RADALT_BRIGHTNESS = get_param_handle("RADALT_BRIGHTNESS")
current_Ralt:set(0)


local DHI_HEADING = get_param_handle("DHI_HEADING")
DHI_HEADING:set(0)
local DHI_BRIGHTNESS  = get_param_handle("DHI_BRIGHTNESS")

local alt_setting = ALT_PRESSURE_STD
local DHI_test = 0
local AttIndSw = 0


-- ENGINE OUT / low rotor horn (MD 530F RFM 1-12, 3-3). The EFM sets ENG_OUT_WARN when N1 < 55% or rotor < 453 rpm. On the
-- late generic system the horn is disabled through the generator switch, so it only sounds with the generator on.
local ENG_OUT_WARN = get_param_handle("ENG_OUT_WARN")
local DC_BUS_VOLTAGE = get_param_handle("DC_Bus_Voltage")
local engOutHorn = nil
-- Buffet intensity is calculated in the DLL and played by the world
-- sounder. No cockpit copies or shared cockpit-to-sounder Lua handles.
local function updateEngineOutHorn()
	if engOutHorn == nil then return end
	local genOn = get_cockpit_draw_argument_value(18) > 0.5
	if ENG_OUT_WARN:get() > 0.5 and genOn and DC_BUS_VOLTAGE:get() > 12 then
		engOutHorn:play_continue()
	else
		engOutHorn:stop()
	end
end

function post_initialize()

	local hornHost = create_sound_host("AH6L_HORN","HEADPHONES",-1.0,1.0,0)
	engOutHorn = hornHost:create_sound("AH6L_EngineWarning")

	update_altimeter()
	update()

    local birth = LockOn_Options.init_conditions.birth_place	
    if birth=="GROUND_HOT" or birth=="AIR_HOT" then 			  
        local self_x,self_y,self_z = sensor_data.getSelfCoordinates()
		local temp, press = require('Weather').getTemperatureAndPressureAtPoint({position = {x = self_x, y = 0, z = self_z}})
		alt_setting = press/InHg_to_Pa
		
		dev:performClickableAction(device_commands.AttIndPwrSw, 1)
    elseif birth=="GROUND_COLD" then
        		
    end
	dev:performClickableAction(device_commands.DHIbrightness, 1)
	dev:performClickableAction(device_commands.RadAltBrightness, 1)
	dev:performClickableAction(device_commands.LOset, 0.167)
	dev:performClickableAction(device_commands.HIset, 0.87)
end


function SetCommand(command,value)   
    if command == device_commands.DebugToggle then
		debugReadoutOn = not debugReadoutOn
		yawRecordEnable:set(debugReadoutOn and 1 or 0)
		if debugReadoutOn then
			debugCsvLast = -1000
			lastCsvPA, lastCsvPAtime = nil, nil
			debugCsvRows = {DEBUG_CSV_HEADER}
			debugCsvPart = 1
			debugCsvStarted = nil
		else
			saveDebugCsvBuffer(false)
		end
		print_message_to_user("AH-6L debug readout " .. (debugReadoutOn and "ON (values also written to dcs.log, tag AH6L_DBG)" or "OFF"), 4)
	elseif command == device_commands.DebugDensityToggle then
		-- debug: switch the air density effect on the rotor/airframe off (old fixed density) or on, in flight
		debugDensityOff = (debugDensityOff == 1) and 0 or 1
		densityOffParam:set(debugDensityOff)
		print_message_to_user("AH-6L air density effect " .. (debugDensityOff == 1 and "OFF (fixed density, original behaviour)" or "ON (altitude and temperature change the rotor)"), 5)
	elseif command == device_commands.DebugMarker then
		if debugReadoutOn then
			debugEventMarkerPending = true
			yawRecordMark:set((yawRecordMark:get() or 0)+1)
			debugCsvLast = -1000
			print_message_to_user("AH-6L debug CSV event marked", 2)
		end
	elseif command == device_commands.AltimeterSet then
		alt_setting = alt_setting + value/10
		if alt_setting > ALT_PRESSURE_MAX then
			alt_setting = ALT_PRESSURE_MAX
		elseif alt_setting < ALT_PRESSURE_MIN then
			alt_setting = ALT_PRESSURE_MIN
		end
	elseif command == device_commands.DHItest then
		DHI_test = value
	elseif command == device_commands.DHIbrightness then
		DHI_BRIGHTNESS:set(value)
	elseif command == device_commands.RadAltBrightness then
		RADALT_BRIGHTNESS:set(value)
	elseif command == device_commands.AttIndPwrSw then
		AttIndSw = value
	end
end


function update_altimeter()
	local self_x,self_y,self_z = sensor_data.getSelfCoordinates()
	local temp, press = require('Weather').getTemperatureAndPressureAtPoint({position = {x = self_x, y = self_y, z = self_z}})
	local adjustedBaroAlt = 145366.45*(1-math.pow(press/(alt_setting*InHg_to_Pa),0.190284))-- pressure altitude [ft] with altimeter adjustment

	alt_adj_Nxxx:set(alt_setting/10)
	alt_adj_xNxx:set(alt_setting % 10)
	alt_adj_xxNx:set((alt_setting*10) % 10)
	alt_adj_xxxN:set((alt_setting*100) % 10)
	
	local settingMB = alt_setting * 33.8638867 -- convert inches of mercury to millibars
    local MBNxxx = math.floor(settingMB/1000)         
	local MBxNxx = math.floor(settingMB/100) % 10         
    local MBxxNx = math.floor(settingMB/10) % 10
    local MBxxxN = math.floor(settingMB) % 10
    alt_adj_MBNxxx:set(MBNxxx)
	alt_adj_MBxNxx:set(MBxNxx)
    alt_adj_MBxxNx:set(MBxxNx)
    alt_adj_MBxxxN:set(MBxxxN)

    alt_10k:set(adjustedBaroAlt % 100000)
    alt_1k:set(adjustedBaroAlt  % 10000)
    alt_100s:set(adjustedBaroAlt % 1000)
end

local RALT_Off = false
local LO_On = false
local HI_On = false
function update_radar_altitude()
	local pitch = (sensor_data.getPitch()*radian_to_degree)
	local roll = (sensor_data.getRoll()*radian_to_degree)
	if (pitch < 35 and pitch > -35) and (roll < 45 and roll > -45) then -- limits radar alt to only work when the radar is pointing the ground
		current_Ralt:set(sensor_data.getRadarAltitude()*meters_to_feet-5)--gives alt from center of model, so removing 6ft to account for this height
		RALT_Off = false
		if current_Ralt:get()>1500 then -- max altitude is 1500ft
			current_Ralt:set(0)
			RALT_Off = true
		end
	else
		current_Ralt:set(0)
		RALT_Off = true
	end
	
	if DCbusVoltage:get() <= 18 then
		RALT_Off = true
	end
	
	mainPanelDev:set_argument_value(323, RALT_Off and 1 or 0)
	mainPanelDev:set_argument_value(445, RADALT_BRIGHTNESS:get())
	
	local LO_setting = get_cockpit_draw_argument_value(43)
	if LO_setting<0.667 then
		if current_Ralt:get()<LO_setting*(200/0.667) then
			LO_On = true
		else
			LO_On = false
		end
	else 
		if current_Ralt:get()< LinInterp(LO_setting, 0.667, 1, 200, 1500) then
			LO_On = true
		else
			LO_On = false
		end
	end
	mainPanelDev:set_argument_value(446, LO_On and 1 or 0)
	
	local HI_setting = get_cockpit_draw_argument_value(44)
	if HI_setting<0.667 then
		if current_Ralt:get()>HI_setting*(200/0.667) then
			HI_On = true
		else
			HI_On = false
		end
	else 
		if current_Ralt:get()> LinInterp(HI_setting, 0.667, 1, 200, 1500) then
			HI_On = true
		else
			HI_On = false
		end
	end
	mainPanelDev:set_argument_value(447, HI_On and 1 or 0)

end

local AttInd_Pitch = get_param_handle("AttInd_Pitch")
local AttInd_Roll = get_param_handle("AttInd_Roll")
function updateAttInd()
	if AttIndSw==1 and DCbusVoltage:get() >= 21 then
		AttInd_Pitch:set(sensor_data.getPitch())
		AttInd_Roll:set(sensor_data.getRoll())
	else
		AttInd_Pitch:set(0)
		AttInd_Roll:set(0)
	end
end


-- Operating limit messages. The EFM (OperatingLimits.h) sets LIM_* parameters from the MD 530F Plus flight manual limits
-- (VNE placards, torque 48.9 / 59.6 psi, TOT 694 / 768 C, rotor rpm, N1 105%).
-- Set LIMIT_MESSAGES to false to turn the on-screen messages off.
local LIMIT_MESSAGES = true
local LIMIT_MESSAGE_REPEAT_S = 10
local limitChecks = {
	{ param = get_param_handle("LIM_VNE"),         text = "VNE EXCEEDED - reduce airspeed",            last = -1000 },
	{ param = get_param_handle("LIM_TOT_MAX"),     text = "TOT OVER 768 C",                            last = -1000 },
	{ param = get_param_handle("LIM_TORQUE_MAX"),  text = "TORQUE OVER 59.6 PSI",                      last = -1000 },
	{ param = get_param_handle("LIM_TORQUE_5MIN"), text = "TORQUE OVER CONTINUOUS LIMIT FOR 5 MIN",   last = -1000 },
	{ param = get_param_handle("LIM_NR_LOW"),      text = "LOW ROTOR RPM",                             last = -1000 },
	{ param = get_param_handle("LIM_NR_HIGH"),     text = "ROTOR RPM HIGH",                            last = -1000 },
	{ param = get_param_handle("LIM_TOT_CONT"),    text = "TOT above 694 C continuous limit",          last = -1000 },
	{ param = get_param_handle("LIM_TORQUE_CONT"), text = "Torque above continuous limit",             last = -1000 },
	{ param = get_param_handle("LIM_N1_HIGH"),     text = "N1 above 105%",                             last = -1000 },
}
-- Rotor brake misuse (MD 530F RFM 2-5: apply only after shutdown, rotor at or below 195 rpm). Set by the EFM.
local brakeWarn = get_param_handle("ROTOR_BRAKE_WARN")
local brakeWarnLast = -1000
function updateRotorBrakeMessage()
	-- debug aid only: the real aircraft has no such warnings, so show these only while the debug readout is on
	if not LIMIT_MESSAGES or not debugReadoutOn then return end
	local w = brakeWarn:get()
	if w < 0.5 then brakeWarnLast = -1000 return end
	local now = get_model_time()
	if now - brakeWarnLast >= 5 then
		brakeWarnLast = now
		if w > 5.5 then
			print_message_to_user("ROTOR BRAKE - release it now, last revolution (sudden stoppage damages the rotor)", 5)
		elseif w > 4.5 then
			print_message_to_user("STRAP PACK FAILURE - main rotor blade lost", 8)
		elseif w > 3.5 then
			print_message_to_user("COLLECTIVE UP WITH ROTOR BRAKE - strap pack damaged, lower the collective and release the brake", 5)
		elseif w > 2.5 then
			print_message_to_user("COLLECTIVE NOT FULL DOWN WITH ROTOR BRAKE - strap pack at risk, lower the collective", 5)
		elseif w > 1.5 then
			print_message_to_user("ROTOR BRAKE MISUSE - blades / strap packs damaged, release the brake", 5)
		else
			print_message_to_user("ROTOR BRAKE APPLIED ABOVE 195 RPM - release, apply only after shutdown", 5)
		end
	end
end
function updateLimitMessages()
	-- debug aid only: the real aircraft has gauges and a low-rotor horn, not text warnings, so show these only while the debug readout is on
	if not LIMIT_MESSAGES or not debugReadoutOn then return end
	local now = get_model_time()
	local shown = false
	for _, c in ipairs(limitChecks) do
		if c.param:get() > 0.5 then
			if not shown and now - c.last >= LIMIT_MESSAGE_REPEAT_S then
				print_message_to_user(c.text, 4)
				c.last = now
				shown = true -- only one message per update, most severe first
			end
		end
	end
end

-- Debug readout, toggled with LCtrl+LAlt+D (rebindable in Controls: "Debug Readout On/Off").
-- Shows the main flight model values on screen once a second and writes one line per second to dcs.log (tag AH6L_DBG)
-- so test flights can be compared afterwards. Values come from the EFM (DBG_*, LIM_*, ENGINE_* parameters).
debugReadoutOn = false
debugDensityOff = 0
densityOffParam = get_param_handle("DBG_DENSITY_OFF")	-- read by the EFM (LCtrl+LAlt+Y toggles it)
densityOffParam:set(0)
local dbg = {}
for _, n in ipairs({"DBG_PA_FT","DBG_FAT_C","DBG_SIGMA","DBG_WEIGHT_LB","DBG_AGL_FT","DBG_COLLECTIVE","DBG_PEDAL","DBG_FUEL_FLOW",
	"DBG_DERATE","DBG_N1","DBG_TOT","DBG_PITCH","DBG_ROLL","DBG_CYC_PITCH","DBG_CYC_ROLL","DBG_DENSITY_ON","DBG_STICK_PITCH","DBG_STICK_ROLL","DBG_TRIM_PITCH","DBG_TRIM_ROLL",
	"ENGINE_TRQ","ENGINE_TRQ_CONT_LIMIT","EFM_N2_RPM","EFM_NR_RPM","LIM_IAS_KT","LIM_VNE_KT","DBG_M_HT","DBG_A_HT","DBG_A_F","DBG_M_F","DBG_FUSE_PITCH_MOMENT","DBG_MR_TORQUE_REACTION","DBG_TR_YAW_MOMENT","DBG_MR_THRUST_LB","DBG_MR_CTA","DBG_MR_LAMBDA","DBG_MR_DW","DBG_MR_MU","DBG_MR_TORQUE","DBG_MR_CLUTCH","DBG_MR_RET_ALPHA","DBG_MR_RET_PITCH","DBG_MR_ADV_ALPHA","DBG_MR_ADV_PITCH","DBG_MR_ROLL_MOMENT","DBG_MR_PITCH_MOMENT","DBG_MR_CONING","DBG_MR_FLAP_LON","DBG_MR_FLAP_LAT","DBG_MR_ACCEL","DBG_MR_AERO_TORQUE","DBG_MR_ENGINE_TORQUE","DBG_BODY_VZ","DBG_PITCH_RATE_DPS","DBG_YAW_RATE_DPS","DBG_AFT_AUTHORITY_PCT","DBG_MR_BLADE_ROLL_MOMENT","DBG_MR_BLADE_PITCH_MOMENT","DBG_MR_BLADE_FORCE_X","DBG_MR_BLADE_FORCE_Y","DBG_MR_BLADE_FORCE_Z","DBG_MR_FORCE_PITCH_MOMENT","DBG_MR_TILT_LON","DBG_MR_TILT_LAT","DBG_WAKE_SHADOW_INDUCED","DBG_WAKE_SHADOW_INFLOW","DBG_WAKE_SHADOW_SKEW","DBG_WAKE_SHADOW_TAIL","DBG_WAKE_SHADOW_REGIME","DBG_WAKE_SHADOW_HT","DBG_WAKE_SHADOW_VT","DBG_WAKE_SHADOW_TR","DBG_WAKE_SHADOW_HT_X","DBG_WAKE_SHADOW_HT_Z","DBG_WAKE_SHADOW_VT_X","DBG_WAKE_SHADOW_VT_Z","DBG_WAKE_SHADOW_TR_X","DBG_WAKE_SHADOW_TR_Z","DBG_WAKE_LEGACY_DW","DBG_WAKE_LEGACY_INFLOW","DBG_HT_WAKE_AOA_BASE","DBG_HT_WAKE_AOA","DBG_HT_WAKE_AOA_DELTA","DBG_HT_WAKE_MOMENT","DBG_HT_WAKE_VX_BASE","DBG_HT_WAKE_VZ_BASE","DBG_HT_WAKE_VX","DBG_HT_WAKE_VZ","DBG_VT_WAKE_BETA_BASE","DBG_VT_WAKE_BETA","DBG_VT_WAKE_BETA_DELTA","DBG_VT_WAKE_MOMENT","DBG_TR_WAKE_MUX_BASE","DBG_TR_WAKE_MUZ_BASE","DBG_TR_WAKE_MUX","DBG_TR_WAKE_MUZ","DBG_TR_WAKE_THRUST","ROTOR_BRAKE_WARN","ENG_OUT_WARN"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"DBG_MR_HUB_PITCH_MOMENT","DBG_VT_PITCH_MOMENT","DBG_TR_PITCH_MOMENT","DBG_TOTAL_PITCH_MOMENT"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"DBG_HT_FLOW_AOA","DBG_HT_RATE_AOA","DBG_HT_INCIDENCE","DBG_HT_POSTSTALL_BLEND"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"DBG_FORWARD_IAS_KT","DBG_MR_X_FORCE","DBG_FUSE_X_FORCE","DBG_HT_X_FORCE","DBG_VT_X_FORCE","DBG_TR_X_FORCE","DBG_TOTAL_X_FORCE"}) do
	dbg[n] = get_param_handle(n)
end
dbg["DBG_PARASITE_X_FORCE"] = get_param_handle("DBG_PARASITE_X_FORCE")
for _, n in ipairs({"DBG_MR_FORCE_ROLL_MOMENT","DBG_MR_FORCE_YAW_MOMENT","DBG_MR_HUB_ROLL_MOMENT","DBG_MR_HUB_YAW_MOMENT","DBG_HT_ROLL_MOMENT","DBG_HT_YAW_MOMENT","DBG_VT_ROLL_MOMENT","DBG_VT_YAW_MOMENT","DBG_TR_ROLL_MOMENT","DBG_TR_YAW_FORCE_MOMENT","DBG_FUSE_YAW_MOMENT","DBG_TOTAL_ROLL_MOMENT","DBG_TOTAL_YAW_MOMENT"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"DBG_FUSE_YAW_STATIC_MOMENT","DBG_FUSE_YAW_DAMPING_MOMENT","DBG_YAW_EQUILIBRIUM_MOMENT"}) do
	dbg[n] = get_param_handle(n)
end
dbg["DBG_VT_INCIDENCE"] = get_param_handle("DBG_VT_INCIDENCE")
for _, n in ipairs({"DBG_ENGINE_GROSS_TORQUE","DBG_N2_ACCESSORY_TORQUE","DBG_ENGINE_NET_TORQUE","DBG_MR_AERO_LOAD_TORQUE","DBG_TR_LOAD_TORQUE","DBG_ROTOR_FRICTION_TORQUE","DBG_ROTOR_NET_TORQUE"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_SHAFT_REACTION_TARGET","DBG_SHAFT_REACTION_EMBEDDED","DBG_SHAFT_REACTION_CORRECTION","DBG_SHAFT_REACTION_RESIDUAL"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_THROTTLE_PCT","DBG_CLUTCH_TRANSFER_TORQUE","DBG_CLUTCH_TRANSFER_IMPULSE","DBG_CLUTCH_SLIP","DBG_ENGINE_ACCEL","DBG_ENGINE_BALANCE_RESIDUAL","DBG_ROTOR_BALANCE_RESIDUAL","DBG_DRIVETRAIN_SPEED_GUARD","DBG_ROTOR_BRAKE_TORQUE"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_MR_CT_STANDARD","DBG_MR_AXIAL_FLOW","DBG_MR_INFLOW_RESIDUAL","DBG_MR_PURE_AERO_TORQUE","DBG_MR_NONAERO_TORQUE","DBG_MR_AERO_POWER","DBG_MR_UPFLOW"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_WAKE_TARGET_INDUCED","DBG_WAKE_EMPIRICAL_BLEND","DBG_WAKE_AXIAL_HOVER"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_HT_WAKE_VY","DBG_VT_WAKE_VX","DBG_VT_WAKE_VY","DBG_VT_WAKE_VZ","DBG_AERO_DENSITY","DBG_HT_SHIELD_FACTOR"}) do
	dbg[n] = get_param_handle(n)
end

for _, n in ipairs({"DBG_SH_WAKE_TIME","DBG_SH_HUB_X","DBG_SH_HUB_Y","DBG_SH_HUB_Z","DBG_SH_HT_X","DBG_SH_HT_Y","DBG_SH_HT_Z","DBG_SH_VT_X","DBG_SH_VT_Y","DBG_SH_VT_Z","DBG_SH_TR_X","DBG_SH_TR_Y","DBG_SH_TR_Z","DBG_SH_HT_DELAY","DBG_SH_WAKE_VALID","DBG_SH_HISTORY_READY","DBG_SH_HT_PITCH","DBG_SH_VT_YAW","DBG_SH_UNIFORM_J","DBG_SH_MOMENTS_VALID","DBG_SH_INERTIA_ACCEL","DBG_SH_LOSS_ACCEL","DBG_SH_SHAFT_ENGINE_ACCEL","DBG_SH_SHAFT_ROTOR_ACCEL","DBG_SH_FRICTION_STEP","DBG_SH_ENERGY_RESIDUAL","DBG_SH_CLUTCH_DISSIPATION","DBG_SH_DRIVE_VALID","DBG_SH_HT_COVERAGE","DBG_SH_SOURCE_VI"}) do
	dbg[n] = get_param_handle(n)
end
dbg["DBG_SH_STEP_DT"] = get_param_handle("DBG_SH_STEP_DT")
for _, n in ipairs({"FM_PROFILE_REQUESTED","FM_PROFILE_ACTIVE","FM_PROFILE_STATUS","FM_PROFILE_REJECTED","FM_PHYSICS_REVISION"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"EXP_HT_TRANSPORT_DELAY","EXP_HT_TRANSPORT_WEIGHT","EXP_HT_SOURCE_CURRENT","EXP_HT_SOURCE_APPLIED","EXP_HT_HISTORY_READY","EXP_HT_TRANSPORT_CLAMPED"}) do
	dbg[n] = get_param_handle(n)
end
for _, n in ipairs({"EXP_VT_WAKE_COUPLED","EXP_VT_WAKE_VZ_BASE","EXP_VT_WAKE_VERTICAL","EXP_VT_PITCH_DELTA","EXP_VT_YAW_DELTA"}) do
	dbg[n] = get_param_handle(n)
end
for _, channel in ipairs(extraChannels) do dbg[channel[2]] = get_param_handle(channel[2]) end

local function writeDebugCsv(now, vs, cockpitIasKt, cockpitVsFpm, iasNeedleArgument, marker, v)
	if now - debugCsvLast < DEBUG_CSV_PERIOD_S then return end
	debugCsvLast = now
	debugCsvStarted = debugCsvStarted or now
	debugCsvRows[#debugCsvRows + 1] = string.format(string.rep("%.6f,", 86) .. "%.6f\n",
		now, v("DBG_PA_FT"), v("DBG_AGL_FT"), vs, v("LIM_IAS_KT"), v("DBG_WEIGHT_LB"), v("DBG_COLLECTIVE"), v("DBG_PEDAL"), v("DBG_CYC_PITCH"), v("DBG_CYC_ROLL"),
		v("DBG_STICK_PITCH"), v("DBG_STICK_ROLL"), v("DBG_TRIM_PITCH"), v("DBG_TRIM_ROLL"), v("DBG_PITCH"), v("DBG_ROLL"), v("DBG_PITCH_RATE_DPS"), v("DBG_YAW_RATE_DPS"), v("DBG_AFT_AUTHORITY_PCT"), v("DBG_N1"), v("EFM_N2_RPM"), v("EFM_NR_RPM"), v("ENGINE_TRQ"),
		v("DBG_MR_THRUST_LB"), v("DBG_MR_CTA"), v("DBG_MR_LAMBDA"), v("DBG_MR_DW"), v("DBG_MR_MU"), v("DBG_MR_TORQUE"), v("DBG_MR_CLUTCH"), v("DBG_MR_RET_ALPHA"), v("DBG_MR_RET_PITCH"), v("DBG_MR_ADV_ALPHA"), v("DBG_MR_ADV_PITCH"), v("DBG_MR_ROLL_MOMENT"), v("DBG_MR_PITCH_MOMENT"), v("DBG_MR_CONING"), v("DBG_MR_FLAP_LON"), v("DBG_MR_FLAP_LAT"), v("DBG_MR_ACCEL"), v("DBG_MR_AERO_TORQUE"), v("DBG_MR_ENGINE_TORQUE"), v("DBG_BODY_VZ"), v("DBG_MR_BLADE_ROLL_MOMENT"), v("DBG_MR_BLADE_PITCH_MOMENT"), v("DBG_MR_BLADE_FORCE_X"), v("DBG_MR_BLADE_FORCE_Y"), v("DBG_MR_BLADE_FORCE_Z"), v("DBG_MR_FORCE_PITCH_MOMENT"), v("DBG_MR_TILT_LON"), v("DBG_MR_TILT_LAT"), v("DBG_MR_TORQUE_REACTION"), v("DBG_TR_YAW_MOMENT"), v("DBG_WAKE_SHADOW_INDUCED"), v("DBG_WAKE_SHADOW_INFLOW"), v("DBG_WAKE_SHADOW_SKEW"), v("DBG_WAKE_SHADOW_TAIL"), v("DBG_WAKE_SHADOW_REGIME"), v("DBG_WAKE_SHADOW_HT"), v("DBG_WAKE_SHADOW_VT"), v("DBG_WAKE_SHADOW_TR"), v("DBG_WAKE_SHADOW_HT_X"), v("DBG_WAKE_SHADOW_HT_Z"), v("DBG_WAKE_SHADOW_VT_X"), v("DBG_WAKE_SHADOW_VT_Z"), v("DBG_WAKE_SHADOW_TR_X"), v("DBG_WAKE_SHADOW_TR_Z"), v("DBG_WAKE_LEGACY_DW"), v("DBG_WAKE_LEGACY_INFLOW"), v("DBG_HT_WAKE_AOA_BASE"), v("DBG_HT_WAKE_AOA"), v("DBG_HT_WAKE_AOA_DELTA"), v("DBG_HT_WAKE_MOMENT"), v("DBG_HT_WAKE_VX_BASE"), v("DBG_HT_WAKE_VZ_BASE"), v("DBG_HT_WAKE_VX"), v("DBG_HT_WAKE_VZ"), v("DBG_VT_WAKE_BETA_BASE"), v("DBG_VT_WAKE_BETA"), v("DBG_VT_WAKE_BETA_DELTA"), v("DBG_VT_WAKE_MOMENT"), v("DBG_TR_WAKE_MUX_BASE"), v("DBG_TR_WAKE_MUZ_BASE"), v("DBG_TR_WAKE_MUX"), v("DBG_TR_WAKE_MUZ"), v("DBG_TR_WAKE_THRUST"), v("DBG_FUSE_PITCH_MOMENT"))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_MR_HUB_PITCH_MOMENT"), v("DBG_VT_PITCH_MOMENT"), v("DBG_TR_PITCH_MOMENT"), v("DBG_TOTAL_PITCH_MOMENT")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_HT_FLOW_AOA"), v("DBG_HT_RATE_AOA"), v("DBG_HT_INCIDENCE"), v("DBG_HT_POSTSTALL_BLEND")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_FORWARD_IAS_KT"), v("DBG_MR_X_FORCE"), v("DBG_FUSE_X_FORCE"), v("DBG_HT_X_FORCE"), v("DBG_VT_X_FORCE"), v("DBG_TR_X_FORCE"), v("DBG_TOTAL_X_FORCE")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f\n", v("DBG_PARASITE_X_FORCE")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_MR_FORCE_ROLL_MOMENT"), v("DBG_MR_FORCE_YAW_MOMENT"), v("DBG_MR_HUB_ROLL_MOMENT"), v("DBG_MR_HUB_YAW_MOMENT"), v("DBG_HT_ROLL_MOMENT"), v("DBG_HT_YAW_MOMENT"), v("DBG_VT_ROLL_MOMENT"), v("DBG_VT_YAW_MOMENT"), v("DBG_TR_ROLL_MOMENT"), v("DBG_TR_YAW_FORCE_MOMENT"), v("DBG_FUSE_YAW_MOMENT"), v("DBG_TOTAL_ROLL_MOMENT"), v("DBG_TOTAL_YAW_MOMENT")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f\n",
		v("DBG_FUSE_YAW_STATIC_MOMENT"), v("DBG_FUSE_YAW_DAMPING_MOMENT"), v("DBG_YAW_EQUILIBRIUM_MOMENT")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f\n", v("DBG_VT_INCIDENCE")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f\n", cockpitIasKt, cockpitVsFpm))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_ENGINE_GROSS_TORQUE"), v("DBG_N2_ACCESSORY_TORQUE"), v("DBG_ENGINE_NET_TORQUE"), v("DBG_MR_AERO_LOAD_TORQUE"), v("DBG_TR_LOAD_TORQUE"), v("DBG_ROTOR_FRICTION_TORQUE"), v("DBG_ROTOR_NET_TORQUE")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f\n", iasNeedleArgument))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f\n", marker and 1 or 0))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_SHAFT_REACTION_TARGET"), v("DBG_SHAFT_REACTION_EMBEDDED"), v("DBG_SHAFT_REACTION_CORRECTION"), v("DBG_SHAFT_REACTION_RESIDUAL")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_THROTTLE_PCT"), v("DBG_CLUTCH_TRANSFER_TORQUE"), v("DBG_CLUTCH_TRANSFER_IMPULSE"), v("DBG_CLUTCH_SLIP"), v("DBG_ENGINE_ACCEL"), v("DBG_ENGINE_BALANCE_RESIDUAL"), v("DBG_ROTOR_BALANCE_RESIDUAL"), v("DBG_DRIVETRAIN_SPEED_GUARD"), v("DBG_ROTOR_BRAKE_TORQUE")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_MR_CT_STANDARD"), v("DBG_MR_AXIAL_FLOW"), v("DBG_MR_INFLOW_RESIDUAL"), v("DBG_MR_PURE_AERO_TORQUE"), v("DBG_MR_NONAERO_TORQUE"), v("DBG_MR_AERO_POWER"), v("DBG_MR_UPFLOW")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f\n",
		v("DBG_WAKE_TARGET_INDUCED"), v("DBG_WAKE_EMPIRICAL_BLEND"), v("DBG_WAKE_AXIAL_HOVER")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.9f,%.6f\n",
		v("DBG_HT_WAKE_VY"), v("DBG_VT_WAKE_VX"), v("DBG_VT_WAKE_VY"), v("DBG_VT_WAKE_VZ"), v("DBG_AERO_DENSITY"), v("DBG_HT_SHIELD_FACTOR")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("DBG_SH_WAKE_TIME"), v("DBG_SH_HUB_X"), v("DBG_SH_HUB_Y"), v("DBG_SH_HUB_Z"), v("DBG_SH_HT_X"), v("DBG_SH_HT_Y"), v("DBG_SH_HT_Z"), v("DBG_SH_VT_X"), v("DBG_SH_VT_Y"), v("DBG_SH_VT_Z"), v("DBG_SH_TR_X"), v("DBG_SH_TR_Y"), v("DBG_SH_TR_Z"), v("DBG_SH_HT_DELAY"), v("DBG_SH_WAKE_VALID"), v("DBG_SH_HISTORY_READY"), v("DBG_SH_HT_PITCH"), v("DBG_SH_VT_YAW"), v("DBG_SH_UNIFORM_J"), v("DBG_SH_MOMENTS_VALID"), v("DBG_SH_INERTIA_ACCEL"), v("DBG_SH_LOSS_ACCEL"), v("DBG_SH_SHAFT_ENGINE_ACCEL"), v("DBG_SH_SHAFT_ROTOR_ACCEL"), v("DBG_SH_FRICTION_STEP"), v("DBG_SH_ENERGY_RESIDUAL"), v("DBG_SH_CLUTCH_DISSIPATION"), v("DBG_SH_DRIVE_VALID"), v("DBG_SH_HT_COVERAGE"), v("DBG_SH_SOURCE_VI")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.9f\n", v("DBG_SH_STEP_DT")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("FM_PROFILE_REQUESTED"), v("FM_PROFILE_ACTIVE"), v("FM_PROFILE_STATUS"), v("FM_PROFILE_REJECTED"), v("FM_PHYSICS_REVISION")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("EXP_HT_TRANSPORT_DELAY"), v("EXP_HT_TRANSPORT_WEIGHT"), v("EXP_HT_SOURCE_CURRENT"), v("EXP_HT_SOURCE_APPLIED"), v("EXP_HT_HISTORY_READY"), v("EXP_HT_TRANSPORT_CLAMPED")))
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", string.format(",%.6f,%.6f,%.6f,%.6f,%.6f\n",
		v("EXP_VT_WAKE_COUPLED"), v("EXP_VT_WAKE_VZ_BASE"), v("EXP_VT_WAKE_VERTICAL"), v("EXP_VT_PITCH_DELTA"), v("EXP_VT_YAW_DELTA")))
	local loadingValues = {}
	for i, channel in ipairs(extraChannels) do loadingValues[i] = string.format("%.9f", v(channel[2])) end
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", ","..table.concat(loadingValues,",").."\n")
	local engineValues = engineStatus:read(now)
	for i, value in ipairs(engineValues) do engineValues[i] = string.format("%.12g", value) end
	debugCsvRows[#debugCsvRows] = debugCsvRows[#debugCsvRows]:gsub("\n$", ","..table.concat(engineValues,",").."\n")
	if now - debugCsvStarted >= DEBUG_CSV_BUFFER_MAX_S then saveDebugCsvBuffer(true) end
end

function updateDebugReadout()
	if not debugReadoutOn then return end
	local now = get_model_time()
	local function v(n) return dbg[n]:get() or 0 end
	-- These are the same DCS base-data sources that drive the cockpit IAS and VSI gauge controllers.
	local cockpitIasKt = sensor_data.getIndicatedAirSpeed() * 1.94384
	local cockpitVsFpm = sensor_data.getVerticalVelocity() * feet_per_meter_per_minute
	local iasNeedleArgument = get_cockpit_draw_argument_value(300)
	-- Keep the CSV independent of the lower-rate overlay/dcs.log output.
	local csvVs = 0
	if lastCsvPA and now > lastCsvPAtime then csvVs = (v("DBG_PA_FT") - lastCsvPA) / (now - lastCsvPAtime) * 60 end
	lastCsvPA, lastCsvPAtime = v("DBG_PA_FT"), now
	local marker = debugEventMarkerPending
	debugEventMarkerPending = false
	writeDebugCsv(now, csvVs, cockpitIasKt, cockpitVsFpm, iasNeedleArgument, marker, v)
	if now - debugLast < DEBUG_PERIOD_S then return end
	debugLast = now
	local nr_pct = v("EFM_NR_RPM")
	-- vertical speed from the change in pressure altitude since the last update [ft/min]
	local vs = 0
	if lastPA and now > lastPAtime then vs = (v("DBG_PA_FT") - lastPA) / (now - lastPAtime) * 60 end
	lastPA, lastPAtime = v("DBG_PA_FT"), now
	local text = string.format(
		"AH-6L DEBUG  (density effect %s)\nPA %5.0f ft  FAT %5.1f C  sigma %.3f  weight %4.0f lb  AGL %4.0f ft  VS %5.0f fpm\n" ..
		"Pitch %+5.1f  Roll %+5.1f deg\n" ..
		-- Pedal is signed: +100% is full left, 0% is centered, and -100% is full right.
		-- Stick is the physical cyclic input, Cmd includes trim, and 0% aft remaining is full aft command.
		"INPUTS  Coll %5.1f%%  Pedal L/R %+5.1f%%  Stick P/R %+5.1f/%+5.1f%%  Cmd P/R %+5.1f/%+5.1f%%  Trim P/R %+5.1f/%+5.1f%%  Aft remaining %5.1f%%\n" ..
		"Torque %5.1f psi (cont limit %4.1f)  N1 %5.1f%%  N2 %5.1f%%  Nr %5.1f%% (%3.0f rpm)\n" ..
		"TOT %4.0f C  Fuel %4.0f lb/hr  Power available %3.0f%%  IAS %4.0f kt (VNE %4.0f)   AH6L_Rotor brake %s (warn %d)\n" ..
		"MR thrust %5.0f lb  CT %+.4f  inflow %+.3f/%+.3f  mu %.3f  Q %5.0f ft-lb  clutch %d  retreat AoA/pitch %.1f/%.1f deg",
		v("DBG_DENSITY_ON") > 0.5 and "ON" or "OFF",
		v("DBG_PA_FT"), v("DBG_FAT_C"), v("DBG_SIGMA"), v("DBG_WEIGHT_LB"), v("DBG_AGL_FT"), vs,
		v("DBG_PITCH"), v("DBG_ROLL"),
		v("DBG_COLLECTIVE"), v("DBG_PEDAL"), v("DBG_STICK_PITCH"), v("DBG_STICK_ROLL"), v("DBG_CYC_PITCH"), v("DBG_CYC_ROLL"), v("DBG_TRIM_PITCH"), v("DBG_TRIM_ROLL"), v("DBG_AFT_AUTHORITY_PCT"),
		v("ENGINE_TRQ"), v("ENGINE_TRQ_CONT_LIMIT"), v("DBG_N1"), v("EFM_N2_RPM"), nr_pct, nr_pct * 4.75,
		v("DBG_TOT"), v("DBG_FUEL_FLOW"), v("DBG_DERATE"), cockpitIasKt, v("LIM_VNE_KT"), get_cockpit_draw_argument_value(151) > 0.5 and "ON" or "off", v("ROTOR_BRAKE_WARN"),
		v("DBG_MR_THRUST_LB"), v("DBG_MR_CTA"), v("DBG_MR_LAMBDA"), v("DBG_MR_DW"), v("DBG_MR_MU"), v("DBG_MR_TORQUE"), v("DBG_MR_CLUTCH"), v("DBG_MR_RET_ALPHA"), v("DBG_MR_RET_PITCH"))
	text = string.format("THROTTLE %.1f%% (0=idle, 100=open)  CLUTCH %s  Transfer %.0f ft-lb\n",
		v("DBG_THROTTLE_PCT"), v("DBG_MR_CLUTCH") > 0.5 and "ENGAGED" or "FREE", v("DBG_CLUTCH_TRANSFER_TORQUE")) .. text
	text = string.format("FM: AH-6L | physics r%.0f | blade loads %s\n",v("FM_PHYSICS_REVISION"),
		v("DBG_BL_READY") > 0.5 and "READY" or "waiting") .. text
	print_message_to_user(text, DEBUG_PERIOD_S + 0.5)
	if log and log.write then
		log.write("AH6L_DBG", log.INFO, string.format(
			"t=%.1f dens=%d pa_ft=%.0f fat_c=%.1f sigma=%.3f wt_lb=%.0f agl_ft=%.0f vs_fpm=%.0f pitch=%.1f roll=%.1f cyc_p=%.0f cyc_r=%.0f stick_p=%.0f stick_r=%.0f trim_p=%.0f trim_r=%.0f coll_pct=%.1f pedal_pct=%.1f trq_psi=%.1f trq_cont_psi=%.1f n1=%.1f n2=%.1f nr=%.1f tot_c=%.0f ff_lbhr=%.0f pwr_avail_pct=%.0f ias_kt=%.0f vne_kt=%.0f m_ht=%.0f a_ht=%.1f a_f=%.1f m_f=%.0f mr_thrust_lb=%.0f mr_ct=%+.5f mr_lambda=%+.4f mr_dw=%+.4f mr_mu=%.4f mr_q_ftlb=%.0f mr_clutch=%d mr_ret_aoa=%.1f mr_ret_pitch=%.1f brake_warn=%d brake_arg=%.0f eng_out=%d gen_sw=%.0f",
			now, v("DBG_DENSITY_ON") > 0.5 and 1 or 0, v("DBG_PA_FT"), v("DBG_FAT_C"), v("DBG_SIGMA"), v("DBG_WEIGHT_LB"), v("DBG_AGL_FT"), vs,
			v("DBG_PITCH"), v("DBG_ROLL"), v("DBG_CYC_PITCH"), v("DBG_CYC_ROLL"), v("DBG_STICK_PITCH"), v("DBG_STICK_ROLL"), v("DBG_TRIM_PITCH"), v("DBG_TRIM_ROLL"), v("DBG_COLLECTIVE"), v("DBG_PEDAL"),
			v("ENGINE_TRQ"), v("ENGINE_TRQ_CONT_LIMIT"), v("DBG_N1"), v("EFM_N2_RPM"), nr_pct, v("DBG_TOT"), v("DBG_FUEL_FLOW"),
			v("DBG_DERATE"), v("LIM_IAS_KT"), v("LIM_VNE_KT"), v("DBG_M_HT"), v("DBG_A_HT"), v("DBG_A_F"), v("DBG_M_F"), v("DBG_MR_THRUST_LB"), v("DBG_MR_CTA"), v("DBG_MR_LAMBDA"), v("DBG_MR_DW"), v("DBG_MR_MU"), v("DBG_MR_TORQUE"), v("DBG_MR_CLUTCH"), v("DBG_MR_RET_ALPHA"), v("DBG_MR_RET_PITCH"), v("ROTOR_BRAKE_WARN"), get_cockpit_draw_argument_value(151), v("ENG_OUT_WARN"), get_cockpit_draw_argument_value(18)))
	end
end

function update()
	update_altimeter()
	update_radar_altitude()
	updateAttInd()
	updateLimitMessages()
	updateRotorBrakeMessage()
	updateEngineOutHorn()
	updateDebugReadout()
	
	local maghdg = sensor_data.getMagneticHeading()*radian_to_degree
	if maghdg < 0 then maghdg = maghdg + 360 end
	if DHI_test>0 then
		DHI_HEADING:set(888)
	else
		DHI_HEADING:set(maghdg)
	end
	
	MAG_HEADING:set(maghdg)
		
	set_aircraft_draw_argument_value(38,0.9)-- to see if this affects ground crew
end

need_to_be_closed = false
