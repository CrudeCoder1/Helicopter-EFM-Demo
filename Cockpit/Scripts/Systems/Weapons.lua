dofile(LockOn_Options.script_path.."command_defs.lua")
dofile(LockOn_Options.common_script_path.."devices_defs.lua")
dofile(LockOn_Options.common_script_path.."../../../Database/wsTypes.lua")
local StingerSeeker = dofile(LockOn_Options.script_path.."Systems/StingerSeeker.lua")
local WeaponInterfaceDiagnostics = dofile(LockOn_Options.script_path.."Systems/WeaponInterfaceDiagnostics.lua")

local dev = GetSelf()
local update_rate = 0.06 -- unchanged 60ms rocket impulse interval
local missile_interval = 1.0 -- shared Hellfire/Stinger/APKWS trial limit, not a verified AH-6L specification
make_default_activity(update_rate)
local mainPanelDev = GetDevice(0)
local stingerSeeker = StingerSeeker.new(dev, update_rate)
local weaponInterfaceDiagnostics = WeaponInterfaceDiagnostics.new(dev, update_rate)


DCbusVoltage  = get_param_handle("DC_Bus_Voltage")

local FireRocket = false
local triggerOn = false
local PwrSwOn = false
local rippleOn = false
local PairOn = true
local rocketSelect = 0
local AMSbuttonBrt = 1
local LeftStationPower = false
local LeftStationArmed = false
local RightStationPower = false
local RightStationArmed = false
local LeftGunNormal = false
local RightGunNormal = false

local isArmed = false
local AMS_hasPower = false
local L_StationReady = false
local R_StationReady = false

local L_OB_Station = 0
local L_IB_Station = 1
local R_IB_Station = 4 --ANDR0ID Edit
local R_OB_Station = 5 --ANDR0ID Edit

local singleFired = false
local salvoLeft = true
local releaseCooldown = 0
local storesDisplay
local displayValues,displayHandles={},{}
local function displaySet(key,value)
    local name='AH6LWPN_'..key
    if displayValues[name]~=value then
        displayHandles[name]=displayHandles[name]or get_param_handle(name)
        displayHandles[name]:set(value);displayValues[name]=value
        if type(value)=='string'then get_param_handle(name..'_B612'):set(1)end
    end
end
local function publishStores()
    local ok=pcall(function()
        storesDisplay({power=PwrSwOn,arm=isArmed,dc=DCbusVoltage:get()>=20,selector=rocketSelect,
            ripple=rippleOn,pair=PairOn,left={power=LeftStationPower,arm=LeftStationArmed,normal=LeftGunNormal},
            right={power=RightStationPower,arm=RightStationArmed,normal=RightGunNormal}})
        displaySet('TIME',type(get_model_time)=='function'and get_model_time()or -1)
    end)
    if not ok then pcall(displaySet,'READY',0)end -- display failure never inhibits firing
end

local function resetRelease()
	FireRocket = false
	singleFired = false
	salvoLeft = true
	releaseCooldown = 0
end

local function stationWeapon(station)
	local info = dev:get_station_info(station)
	return info and info.weapon or {}
end

-- Old saved trial missions can still contain the native, full-feed-burst guns.
-- Do not fire those here: reselect the AH-6L-owned preset/store after restart.
local legacyCannonStores = {
	["{GIAT_M621_APHE}"] = true, ["{GIAT_M621_HEAP}"] = true,
	["{GIAT_M621_HE}"] = true, ["{GIAT_M621_SAPHEI}"] = true, ["{GIAT_M621_AP}"] = true,
	["{FN_HMP400}"] = true, ["{FN_HMP400_200}"] = true, ["{FN_HMP400_100}"] = true,
}
local function launchGunStation(station)
	local info = dev:get_station_info(station)
	-- Check inner mounts too: the gun trigger must never request an empty
	-- station or a rocket/missile store.
	if not info or (info.weapon or {}).level2 ~= wsType_Shell
		or legacyCannonStores[info.CLSID] then return end
	dev:launch_station(station)
end

function post_initialize()
	resetRelease()
	stingerSeeker:initialize()
	dev:performClickableAction(device_commands.AMSbuttonBrght,1)
    dev:performClickableAction(device_commands.RippleSw,0)
	local birth = LockOn_Options.init_conditions.birth_place
	local ready = (birth == "GROUND_HOT" or birth == "AIR_HOT") and 1 or 0
	-- Initialize logic and animation; clickable callbacks at spawn are not required.
	local function initializeSwitch(command, value)
		SetCommand(command, value)
		dev:performClickableAction(command, value)
	end
	-- Master remains SAFE on every start, before enabling any hot-start gates.
	triggerOn = false
	initializeSwitch(device_commands.MasterArm,0)
	-- Hot/airborne: common power + both sides ready; cold: OFF/SAFE/CLEAR.
	-- Side PWR feeds both paths; ARM is rockets/missiles, NORM is guns only.
	initializeSwitch(device_commands.LftGunArm,ready)
	initializeSwitch(device_commands.RhtGunArm,ready)
	initializeSwitch(device_commands.LftGunMode,ready)
	initializeSwitch(device_commands.RhtGunMode,ready)
	initializeSwitch(device_commands.AMSPwrSw,ready)
	initializeSwitch(device_commands.LftGunPwr,ready)
	initializeSwitch(device_commands.RhtGunPwr,ready)
    publishStores()
end

function updateGuns()
	if isArmed and AMS_hasPower and triggerOn then
		if LeftStationPower and LeftGunNormal then
			launchGunStation(L_OB_Station)
			launchGunStation(L_IB_Station)
		end
		if RightStationPower and RightGunNormal then
			launchGunStation(R_OB_Station)
			launchGunStation(R_IB_Station)
		end
	end
	
	-- animation controls
	local gun0Info = stationWeapon(L_OB_Station).level2
	local gun1Info = stationWeapon(L_IB_Station).level2
	if gun1Info== wsType_Shell or gun0Info== wsType_Shell then
		set_aircraft_draw_argument_value(1001,1)	-- draws the left ammo box if the gun is mounted
	else 
		set_aircraft_draw_argument_value(1001,0)
	end
	
	local gun3Info = stationWeapon(R_IB_Station).level2
	local gun4Info = stationWeapon(R_OB_Station).level2
	if gun3Info== wsType_Shell or gun4Info== wsType_Shell then
		set_aircraft_draw_argument_value(1002,1)	-- draws the right ammo box if the gun is mounted
	else 		
		set_aircraft_draw_argument_value(1002,0)	
	end
end

local function releaseType(station, selected)
	if not selected then return nil end
	local info = dev:get_station_info(station)
	if not info or type(info.count) ~= "number" or not (info.count > 0)
		or info.count == math.huge then return nil end
	local weapon = info.weapon or {}
	if weapon.level2 == wsType_NURS then return "rocket" end
	if StingerSeeker.isStore(info) then return "stinger" end
	-- Generated APKWS level4 is not stable. Admit only this reviewed pod with
	-- an AS-missile round, never all missiles or the unguided AGR-20 store.
	if info.CLSID == "{M260_APKWS_M151}" and weapon.level2 == wsType_Missile
		and weapon.level3 == wsType_AS_Missile then return "apkws" end
	-- Deliberately not all missiles: exclude radar Hellfire and unrelated weapons.
	if weapon.level2 == wsType_Missile and weapon.level3 == wsType_AS_Missile
		and weapon.level4 == AGM_114K then return "hellfire" end
end

storesDisplay=dofile(LockOn_Options.script_path..'Systems/StoresDisplay.lua').new(dev,displaySet,
    {shell=wsType_Shell,rocket=wsType_NURS,missile=wsType_Missile,asMissile=wsType_AS_Missile,hellfire=AGM_114K},legacyCannonStores,releaseType)

function updateRockets()
	releaseCooldown = math.max(0, releaseCooldown - update_rate)
	if not (isArmed and AMS_hasPower and FireRocket) then return end
	if singleFired and not rippleOn then return end
	if releaseCooldown > 1e-6 then return end

	local left = releaseType(L_OB_Station, L_StationReady)
	local right = releaseType(R_OB_Station, R_StationReady)
	if not left and not right then return end

	local fireLeft, fireRight
	if PairOn then
		-- One launch request per selected, loaded station on this impulse.
		fireLeft, fireRight = left ~= nil, right ~= nil
	else
		-- Alternate when both are available, but never waste an impulse on a
		-- deselected, empty or non-releaseable station.
		fireLeft = left ~= nil and (salvoLeft or not right)
		fireRight = right ~= nil and not fireLeft
		salvoLeft = not fireLeft
	end
	if fireLeft then dev:launch_station(L_OB_Station) end
	if fireRight then dev:launch_station(R_OB_Station) end
	singleFired = true
	if (fireLeft and left ~= "rocket") or (fireRight and right ~= "rocket") then
		-- Shared cooldown: even release/repress cannot dump four missiles in
		-- 120ms. Mixed pairs also wait; use the side selector to separate types.
		releaseCooldown = missile_interval
	end
	if (fireLeft and left == "stinger") or (fireRight and right == "stinger") then
		-- The next native selection must acquire afresh after a missile leaves.
		stingerSeeker:invalidateAfterLaunch()
	end
end

function update() 

	AMS_hasPower = PwrSwOn and DCbusVoltage:get() >= 20

	if isArmed and AMS_hasPower then		
		L_StationReady = rocketSelect<=0 and LeftStationPower and LeftStationArmed
		R_StationReady = rocketSelect>=0 and RightStationPower and RightStationArmed
	else
		L_StationReady=false
		R_StationReady=false
	end
	
	mainPanelDev:set_argument_value(430, AMSbuttonBrt)
	mainPanelDev:set_argument_value(431, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(439, L_StationReady and 1 or 0)
	mainPanelDev:set_argument_value(440, R_StationReady and 1 or 0)
	-- todo zone control
	mainPanelDev:set_argument_value(432, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(433, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(434, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(435, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(436, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(437, AMS_hasPower and 1 or 0)
	mainPanelDev:set_argument_value(438, AMS_hasPower and 1 or 0)
	
	updateGuns()
	stingerSeeker:update(L_StationReady, R_StationReady, salvoLeft)
	updateRockets()
    publishStores() -- read-only; after release so ammunition reflects this tick
	weaponInterfaceDiagnostics:update() -- temporary read-only Hellfire interface trial

end


dev:listen_command(Keys.MasterArmToggle)
dev:listen_event("WeaponRearmComplete")
function CockpitEvent(event)
	if event == "WeaponRearmComplete" then
		resetRelease()
		stingerSeeker:reset()
	end
end

function SetCommand(command,value)
	if command == device_commands.JettSw then
		if value == 1 then -- direct battery connection
			dev:emergency_jettison(L_OB_Station)
			dev:emergency_jettison(R_OB_Station)		
			stingerSeeker:reset()
		end
	elseif command == device_commands.AMSPwrSw then	
		PwrSwOn = value == 1
	elseif command == device_commands.AMSbuttonBrght then		
		AMSbuttonBrt = value
    elseif command == device_commands.MasterArm then
		isArmed = value == 1
	elseif command == device_commands.RippleSw then
		rippleOn = value == 1
	elseif command == device_commands.PairSw then
		PairOn = value == 0
	elseif command == device_commands.RocketSelector then
		rocketSelect = value		
	elseif command == device_commands.LftGunPwr then
		LeftStationPower = value == 1
	elseif command == device_commands.LftGunArm then
		LeftStationArmed = value == 1
	elseif command == device_commands.RhtGunPwr then
		RightStationPower = value == 1
	elseif command == device_commands.RhtGunArm then
		RightStationArmed = value == 1
	elseif command == device_commands.LftGunMode then
		-- CLEAR is a gun inhibit only; no clearing burst/jam simulation.
		LeftGunNormal = value == 1
	elseif command == device_commands.RhtGunMode then
		RightGunNormal = value == 1
	elseif command == device_commands.RocketFireButton then
		FireRocket = value==1
        if value==0 then
			singleFired = false
		end
    elseif command == device_commands.GunTrigger then
		triggerOn = value > 0		
	elseif command == Keys.MasterArmToggle then
        dev:performClickableAction(device_commands.MasterArm,isArmed and 0 or 1)
	end
end

need_to_be_closed = false -- close lua state after initialization
--[[
available functions:
["get_station_info"] 
["set_ECM_status"] 
["get_ECM_status"]  
["launch_station"] 
["select_station"] 
["emergency_jettison"]  
["emergency_jettison_rack"] 
["set_target_range"]  
["set_target_span"]  
["get_target_range"]  
["get_target_span"]  
["get_flare_count"]  
["drop_flare"] 
["get_chaff_count"] 
["drop_chaff"] 

["listen_event"]  
["performClickableAction"] 
["SetDamage"] 
["listen_command"] 
["SetCommand"] 
--]]
