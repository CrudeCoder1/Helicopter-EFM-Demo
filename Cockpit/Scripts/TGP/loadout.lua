-- Read-only, fail-closed physical inventory. Station 7 is zero-based index 6.
local M={CLSID='{AH6L_MX15D_CHIN}',station=6}
function M.present(info)
    return type(info)=='table' and info.CLSID==M.CLSID and
        type(info.count)=='number' and info.count==info.count and info.count>0 and info.count<math.huge
end
function M.sample(getDevice)
    local ok,info=pcall(function()
        local weapons=getDevice(2) -- existing avSimpleWeaponSystem, no new weapon device
        return weapons and weapons:get_station_info(M.station)
    end)
    return ok and M.present(info) or false
end
return M
