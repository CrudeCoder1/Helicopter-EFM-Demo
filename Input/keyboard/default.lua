local cockpit = folder.."../../Cockpit/Scripts/"
dofile(cockpit.."devices.lua")
dofile(cockpit.."command_defs.lua")
local res = external_profile("Config/Input/Aircrafts/common_keyboard_binding.lua")

-- down = single instance,  pressed = continuous input

join(res.keyCommands,{
	{combos = {{key = 'V', reformers = {'LCtrl'}}}, down = 3990, up = 3990,
	 cockpit_device_id = 20, value_down = 1.0, value_up = 0.0,
	 name = _('Paste Clipboard to Hovered MFK RTN / Trimble ENT (Cheat)'), category = _('Cheats')},

-- Systems
	{combos = {{key = 'Home'}}, down = device_commands.starterButton, up = device_commands.starterButton, value_down = 1.0, value_up = 0.0, name = _('Starter Button'), category = _('Systems')},
    {combos = {{key = 'End'}}, down = Keys.ThrottleCutoff, name = _('Throttle Idle Stop - Toggle'), category = _('Systems')},
	{combos = {{key = 'PageUp'}}, pressed = Keys.ThrottleIncrease, up = Keys.ThrottleStop,  name = _('Throttle Up'), category = _('Systems')},
    {combos = {{key = 'PageDown'}}, pressed = Keys.ThrottleDecrease, up = Keys.ThrottleStop,  name = _('Throttle Down'), category = _('Systems')},
    {combos = {{key = 'R', reformers = {'LCtrl'}}}, down = Keys.RotorBrakeToggle, name = _('AH6L_Rotor Brake - Toggle'), category = _('Systems')},
    {combos = {{key = 'B'}}, down = Keys.BattSwitch, name = _('Battery Switch'), category = _('Systems')}, 
	{combos = {{key = 'B', reformers = {'LCtrl'}}}, down = Keys.ExtPwrSwitch, name = _('External Power Switch'), category = _('Systems')}, 
	


-- Weapons                                                                        
    {combos = {{key = 'Space'}}, down = device_commands.GunTrigger, up = device_commands.GunTrigger,cockpit_device_id = devices.WEAPON_SYSTEM,value_down = 1.0, value_up = 0.0, name = _('Gun Fire Trigger'), category = _('Weapons')},
    {combos = {{key = 'Space', reformers = {'LAlt'}}}, down = device_commands.RocketFireButton, up = device_commands.RocketFireButton,cockpit_device_id = devices.WEAPON_SYSTEM,value_down = 1.0, value_up = 0.0, name = _('Rocket Fire Button'), category = 'Weapons'},
	{combos = {{key = 'M'}}, down = Keys.MasterArmToggle, name = _('Master Arm - Toggle'), category = _('Weapons Panel')},
	
-- Lighting
    {combos = {{key = 'L', reformers = {'RShift'}}},	down = Keys.LandingLight, 							name = _('Pilot Landing Light - Toggle'),	category = _('Lighting Panel')},
	
-- Debug
	{combos = {{key = 'D', reformers = {'LCtrl', 'LAlt'}}}, down = device_commands.DebugToggle, cockpit_device_id = devices.AVIONICS, value_down = 1.0, name = _('Debug Readout On/Off'), category = _('General')},
	{combos = {{key = 'U', reformers = {'LCtrl', 'LAlt'}}}, down = device_commands.DebugDensityToggle, cockpit_device_id = devices.AVIONICS, value_down = 1.0, name = _('Debug Air Density Effect On/Off'), category = _('General')},
	{combos = {{key = 'M', reformers = {'LCtrl', 'LAlt'}}}, down = device_commands.DebugMarker, cockpit_device_id = devices.AVIONICS, value_down = 1.0, name = _('Mark Debug CSV Event'), category = _('General')},

-- Others
	{combos = {{key = 'E', reformers = {'LCtrl'}}}, down 	= iCommandPlaneEject, 				 name = _('Eject (3 times)'), category = _('General')},
	
-- Night Vision Goggles
	{combos = {{key = 'N'}}	, down = iCommandViewNightVisionGogglesOn,	 name = _('Toggle Night Vision Goggles'), 	category = _('NVG')},
	{combos = {{key = 'N', reformers = {'RCtrl'}}}, pressed = iCommandPlane_Helmet_Brightess_Up  , name = _('Gain NVG up')  , category = _('NVG')},
	{combos = {{key = 'N', reformers = {'RAlt'}}} , pressed = iCommandPlane_Helmet_Brightess_Down, name = _('Gain NVG down'), category = _('NVG')},

-- Multicrew
	{combos = {{key = '1'}},	down = iCommandViewCockpitChangeSeat, value_down = 1, name = _('Occupy Pilot Seat'),	category = _('Crew Control')},
	{combos = {{key = '2'}},	down = iCommandViewCockpitChangeSeat, value_down = 2, name = _('Occupy Copilot Seat'),	category = _('Crew Control')},	
	{combos = {{key = 'C'}},	down = iCommandNetCrewRequestControl,				name = _('Request Aircraft Control'),category = _('Crew Control')},
	
	--{combos = {{key = 'P', reformers = {'RShift'}}}, down = iCommandCockpitShowPilotOnOff, name = _('Show Pilot Body'), category = _('General')},

-- Flight Controls
	{combos = {{key = 'Z'}}, pressed = Keys.KeyRudderLeft,	up = Keys.KeyRudderStop, name = _('Aircraft Yaw Left'),	category = _('Flight Control')},
	{combos = {{key = 'X'}}, pressed = Keys.KeyRudderRight,	up = Keys.KeyRudderStop, name = _('Aircraft Yaw Right'),category = _('Flight Control')},
    {combos = defaultDeviceAssignmentFor("thrust_up"), pressed = Keys.KeyCollectiveUp, name = _('Collective up'), category = _('Flight Control')},
	{combos = defaultDeviceAssignmentFor("thrust_down"), pressed = Keys.KeyCollectiveDown, name = _('Collective down'), category = _('Flight Control')},

	{combos = {{key = 'Down'}}, pressed = Keys.KeyCyclicBack,	name = _('Aircraft Pitch Up'),category = _('Flight Control')},
	{combos = {{key = 'Up'}}, pressed = Keys.KeyCyclicForward,	name = _('Aircraft Pitch Down'),category = _('Flight Control')},
	{combos = {{key = 'Left'}}, pressed = Keys.KeyCyclicLeft,	name = _('Aircraft Roll Left'),category = _('Flight Control')},
	{combos = {{key = 'Right'}}, pressed = Keys.KeyCyclicRight,	name = _('Aircraft Roll Right'),category = _('Flight Control')},   

	{combos = {{key = ';', reformers = {'RCtrl'}}}, pressed = Keys.trimUp, name = _('Cyclic Trim Up'), category = _('Flight Control')},
	{combos = {{key = '.', reformers = {'RCtrl'}}}, pressed = Keys.trimDown, name = _('Cyclic Trim Down'), category = _('Flight Control')},
	{combos = {{key = ',', reformers = {'RCtrl'}}}, pressed = Keys.trimLeft, name = _('Cyclic Trim Left'), category = _('Flight Control')},
	{combos = {{key = '/', reformers = {'RCtrl'}}}, pressed = Keys.trimRight, name = _('Cyclic Trim Right'), category = _('Flight Control')},

	-- Instant trim sim aid: capture/apply on press without blocking the stick. Unbound by default, assign in Controls.
	{down = Keys.trimHere, up = Keys.trimHere, value_down = 1.0, value_up = 0.0, name = _('Trim (sim aid: Instant press / FFB hold-release; mode in Special Options)'), category = _('Flight Control')},
	{down = Keys.trimReset, name = _('Trimmer Reset (sim aid, not in the real aircraft)'), category = _('Flight Control')},

})
-- All additional cockpit actions are unassigned: keep personal/default keys.
local cockpitKeys = dofile(cockpit.."CockpitBindings.lua").profile(_)
join(res.keyCommands, cockpitKeys)
join(res.keyCommands,dofile(cockpit.."TGP/bindings.lua").profile(_))
join(res.keyCommands,dofile(cockpit.."Radios/Stock/bindings.lua").profile(_,devices.P_INTERCOM_PANEL))
-- TEMPORARY skid-damage trial: deliberately unassigned; restart to restore.
join(res.keyCommands, {
    {down=10090, up=10090, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Remove LEFT skid"), category=_("Skid damage test (temporary)")},
    {down=10091, up=10091, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Remove RIGHT skid"), category=_("Skid damage test (temporary)")},
})
-- TEMPORARY component flight-test commands; deliberately unassigned.
join(res.keyCommands, {
    {down=10092, up=10092, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Engine core integrity 50 percent"), category=_("Component damage test (temporary)")},
    {down=10093, up=10093, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Engine core FAILURE"), category=_("Component damage test (temporary)")},
    {down=10094, up=10094, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Engine OIL LEAK (full)"), category=_("Component damage test (temporary)")},
    {down=10095, up=10095, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Main drive DISCONNECT"), category=_("Component damage test (temporary)")},
    {down=10096, up=10096, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - Damage STATUS"), category=_("Component damage test (temporary)")},
    {down=10097, up=10097, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - MAIN fuel leak MINOR"), category=_("Component damage test (temporary)")},
    {down=10098, up=10098, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - MAIN fuel leak MODERATE"), category=_("Component damage test (temporary)")},
    {down=10099, up=10099, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - MAIN fuel leak SEVERE"), category=_("Component damage test (temporary)")},
    {down=10100, up=10100, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - AFT fuel leak MINOR"), category=_("Component damage test (temporary)")},
    {down=10101, up=10101, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - AFT fuel leak MODERATE"), category=_("Component damage test (temporary)")},
    {down=10102, up=10102, value_down=1.0, value_up=0.0,
     name=_("TEST ONLY - AFT fuel leak SEVERE"), category=_("Component damage test (temporary)")},
})
return res
