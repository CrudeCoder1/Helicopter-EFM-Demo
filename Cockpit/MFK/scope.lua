local M={}
function M.allowed()
    local ok,name=pcall(function()return get_aircraft_type()end)
    return ok and name=='AH-6L'and
        dofile(LockOn_Options.script_path..'../Scripts/Modern/installation.lua').enabled()
end
return M
