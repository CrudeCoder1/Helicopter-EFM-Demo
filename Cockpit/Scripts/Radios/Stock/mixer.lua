-- SPDX-License-Identifier: GPL-3.0-only
local M = {}
local function unit(value)
    if type(value)~='number' or value~=value or math.abs(value)==math.huge then return nil end
    return math.max(0,math.min(1,value))
end
function M.new(ops,before_mode,radios)
    radios=radios or{17,18}
    local master, monitors = .8,{.9,.9,.9,.9}
    local selected_mode=1
    local api = {}
    local function apply(slot) if radios[slot]then return ops.set_monitor_gain(radios[slot],master*monitors[slot]) end end
    function api:set_master_volume(value)
        local bounded=unit(value);if bounded==nil then return false end
        master=bounded;for i=1,#radios do apply(i)end;return true
    end
    for index=1,4 do
        local slot=index
        api['set_receiver'..slot..'_Volume']=function(_,value)
            local bounded=unit(value);if bounded==nil then return false end
            monitors[slot]=bounded;apply(slot);return true
        end
    end
    function api:set_mode(mode)
        if type(mode)~='number' or mode~=math.floor(mode) or mode<0 or mode>4 then return false end
        if before_mode then before_mode(mode) end
        local result=ops.select_radio(radios[mode]or 0)
        selected_mode=mode
        return type(result)=='table' and result.dispatched==true
    end
    function api:snapshot()return{master=master,monitor1=monitors[1],monitor2=monitors[2],monitor3=monitors[3],mode=selected_mode}end
    return api
end
return M
