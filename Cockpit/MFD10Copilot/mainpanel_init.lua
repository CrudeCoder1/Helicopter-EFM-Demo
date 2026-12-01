-- Defensive guard even if this script is evaluated outside device_init.lua.
shape_name=nil
local ok,aircraft=pcall(function()return get_aircraft_type()end)
if not ok or aircraft~='AH-6L'then need_to_be_closed=true;return end
if not dofile(LockOn_Options.script_path..'../Scripts/Modern/installation.lua').enabled()then need_to_be_closed=true;return end
shape_name='AH6LL_MFD_COPILOT'
draw_pilot=false
attachment_position=dofile(LockOn_Options.script_path..'placement.lua')
day_texture_set_value=0
night_texture_set_value=.1
need_to_be_closed=true
