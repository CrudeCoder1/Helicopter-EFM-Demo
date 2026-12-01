-- One immutable Mission Editor installation choice, independent of bus power.
-- Also loaded by each separate add_plugin_systems Lua context.
local M={}
function M.enabled()
    local getter=get_aircraft_property_or_nil or get_aircraft_property
    if type(getter)~='function'then return false end
    local ok,value=pcall(getter,'MFDsInstalled')
    return ok and(value==true or value==1)
end
return M
