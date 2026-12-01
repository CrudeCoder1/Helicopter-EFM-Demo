-- Experimental independent MFD. Existing indicators/devices remain untouched.
assert(creators[20]==nil, 'AH-6L TGP device ID collision')
creators[20]={'AH6LCameraControlDevice',LockOn_Options.script_path..'TGP/device.lua'}
-- Sensor installation is still loadout-driven; removable displays are not.
if not dofile(LockOn_Options.script_path..'Modern/installation.lua').enabled()then return end
local pilot=dofile(LockOn_Options.script_path..'TGP/layout.lua')
local copilot=dofile(LockOn_Options.script_path..'TGP/mirror_layout.lua')
indicators[#indicators+1]={'ccIndicator',LockOn_Options.script_path..'TGP/pilot_screen_init.lua',nil,{{},pilot,0}}
indicators[#indicators+1]={'ccIndicator',LockOn_Options.script_path..'TGP/copilot_screen_init.lua',nil,{{},copilot,0}}
local placement=dofile(LockOn_Options.script_path..'TGP/dual_layout.lua')
indicators[#indicators+1]={'AH6LForwardCamera',LockOn_Options.script_path..'TGP/init.lua',nil,
    {{},placement,0}}

assert(creators[21]==nil,'AH-6L FLT publisher ID collision')
creators[21]={'avLuaDevice',LockOn_Options.script_path..'TGP/flight_device.lua'}
assert(creators[23]==nil,'AH-6L modern NAV device ID collision; yaw recorder remains 22')
creators[23]={'avLuaDevice',LockOn_Options.script_path..'Modern/nav_device.lua'}
