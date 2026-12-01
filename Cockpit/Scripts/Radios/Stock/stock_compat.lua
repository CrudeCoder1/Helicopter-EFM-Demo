-- SPDX-License-Identifier: GPL-3.0-only
-- Original Lua boundary for engine-owned avDefaultLuaRadio. No pointer parsing.
local M = {}
local function finite(value) return type(value) == 'number' and value == value and math.abs(value) < math.huge end
local function unit(value) if not finite(value) then return nil end; return math.max(0, math.min(1, value)) end
function M.create(native, range)
    assert((type(native) == 'table' or type(native) == 'userdata') and type(range) == 'table')
    assert(finite(range.min) and finite(range.max) and finite(range.step)
        and range.min >= 0 and range.max <= 2147483647 and range.max >= range.min and range.step > 0)
    for _, name in ipairs({'push_frequency_range','set_frequency','get_commanded_frequency','set_modulation',
        'get_modulation','set_volume','set_on_off','is_on','set_squelch_on_off'}) do
        assert(type(native[name]) == 'function', 'Missing stock radio method: ' .. name)
    end
    native:push_frequency_range(range.min, range.max, range.step)
    local function accepts(hz)
        if not finite(hz) or hz < range.min or hz > range.max then return false end
        local channel = (hz - range.min) / range.step
        return math.abs(channel - math.floor(channel + .5)) < .01
    end
    local methods = {}
    function methods:set_frequency(hz)
        if not accepts(hz) then return false end
        native:set_frequency(math.floor(hz + .5)); return true
    end
    function methods:is_frequency_in_range(hz) return accepts(hz) end
    -- Preserve legacy commanded-frequency semantics; never fabricate readback.
    function methods:get_frequency() return native:get_commanded_frequency() end
    function methods:set_modulation(value)
        if value ~= 0 and value ~= 1 then return false end
        native:set_modulation(value); return true
    end
    function methods:set_volume(value)
        local bounded = unit(value); if bounded == nil then return false end
        native:set_volume(bounded); return true
    end
    function methods:set_on(value)
        if type(value) ~= 'boolean' then return false end
        native:set_on_off(value); return true
    end
    function methods:set_squelch(value)
        if type(value) ~= 'boolean' then return false end
        -- Native squelch-presence configuration still needs separate validation.
        native:set_squelch_on_off(value); return true
    end
    return setmetatable({}, {__index = function(_, name)
        if methods[name] then return methods[name] end
        local value = native[name]
        if type(value) == 'function' then
            return function(_, ...) return value(native, ...) end
        end
        return value
    end})
end
return M
