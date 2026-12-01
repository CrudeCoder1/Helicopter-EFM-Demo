-- Additional cockpit context: never substitutes the original AH-6L panel.
-- add_plugin_systems' per-unit table is NOT an aircraft whitelist.
creators={};indicators={};MainPanel=nil
local ok,aircraft=pcall(function()return get_aircraft_type()end)
if not ok or aircraft~='AH-6L'then return end
if not dofile(LockOn_Options.script_path..'../Scripts/Modern/installation.lua').enabled()then return end
MainPanel={'ccMainPanel',LockOn_Options.script_path..'mainpanel_init.lua'}
creators[1]={'AH6LMFDButtonBridge',LockOn_Options.script_path..'bridge.lua'}
