-- Discrete private input; separate release identities handle DCS packed values.
-- Handles the captured DCS packed press/release convention without external state.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
function M.new(keys)
    local input={press={},release={},down={}}
    for _,key in ipairs(keys)do
        assert(not input.press[key.press]and not input.release[key.release])
        input.press[key.press]=key;input.release[key.release]=key
    end
    for id in pairs(input.press)do assert(not input.release[id])end
    function input:reset()self.down={}end
    function input:receive(command,value)
        local key=self.press[command]or self.release[command]
        if not key or not finite(value)then return end
        if self.release[command]then self.down[key.press]=nil;return key,'release'end
        if value>1 then value=(value-math.floor(value))*8-2 end
        if value<=0 then self.down[command]=nil;return key,'release'end
        if math.abs(value-1)>1e-6 or self.down[command]then return end
        self.down[command]=true;return key,'press'
    end
    return input
end
return M
