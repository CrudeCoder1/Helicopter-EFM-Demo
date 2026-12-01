-- Temporary, read-only API inventory. Does not discover a code by guessing
-- parameter names or invoking unfamiliar methods. Remove after the live trial.
local Diagnostics = {}
local hellfireStores = {
    OH58D_AGM_114_L=true, OH58D_AGM_114_R=true,
    OH58D_AGM_114_L1=true, OH58D_AGM_114_R1=true,
}

local function isHellfire(info)
    if type(info) ~= "table" then return false end
    if hellfireStores[rawget(info,"CLSID")] then return true end
    local weapon = rawget(info,"weapon")
    return type(weapon) == "table" and rawget(weapon,"level2") == wsType_Missile
        and rawget(weapon,"level3") == wsType_AS_Missile
        and rawget(weapon,"level4") == AGM_114K
end

function Diagnostics.new(dev, updateStep)
    local self = {done=false, elapsed=0}

    function self:report(left, right)
        local lines, truncated = 0, false
        local maxLines, maxChars, maxEntries, maxDepth = 240, 400, 96, 5
        local seen = {}
        local function emit(text, final)
            if lines >= maxLines - (final and 0 or 1) then
                truncated = true
                return false
            end
            if #text > maxChars then
                text = text:sub(1, maxChars-14).." <line-limit>"
                truncated = true
            end
            log.write("AH6L_WEAPON_API", log.INFO, text)
            lines = lines + 1
            return true
        end
        local function scalar(value)
            local kind = type(value)
            if kind == "string" then
                if #value > 96 then value=value:sub(1,96).."<string-limit>"; truncated=true end
                -- No embedded newlines/control bytes, including in native errors.
                return '"'..value:gsub('[%c\\"]', function(c)
                    return string.format("\\x%02X", string.byte(c))
                end)..'"'
            elseif kind == "number" or kind == "boolean" or kind == "nil" then
                return tostring(value)
            end
            -- Do not call __tostring on native userdata, tables or functions.
            return "<"..kind..">"
        end
        local dump
        dump = function(path, value, depth)
            if lines >= maxLines-1 then truncated=true; return end
            if type(value) ~= "table" then emit(path.." = "..scalar(value)); return end
            if seen[value] then emit(path.." = <already-seen-table>"); return end
            seen[value] = true
            emit(path.." = <table>")
            if depth >= maxDepth then truncated=true; emit(path.." <depth-limit>"); return end
            -- raw next/rawget avoid __pairs/__index and never call field values.
            local keys, key = {}, next(value)
            while key ~= nil and #keys < maxEntries do
                keys[#keys+1] = key
                key = next(value, key)
            end
            if key ~= nil then truncated=true; emit(path.." <entry-limit>") end
            table.sort(keys, function(a,b)
                return type(a)..scalar(a) < type(b)..scalar(b)
            end)
            for _, k in ipairs(keys) do
                if lines >= maxLines-1 then truncated=true; break end
                dump(path.."["..scalar(k).."]", rawget(value,k), depth+1)
            end
        end

        emit("BEGIN version=1 baseline=038eec3 read_only=true receiver_code=UNKNOWN; no programming attempted")
        -- Prioritize both racks before potentially large native method tables.
        dump("station[0]", left, 0)
        dump("station[5]", right, 0)
        dump("device", dev, 0)
        -- A protected or function-backed metatable is reported, not bypassed.
        dump("device_metatable", getmetatable(dev), 0)
        emit("END truncated="..tostring(truncated).."; missing fields/methods do not prove no native capability", true)
    end

    function self:update()
        if self.done or not (log and type(log.write) == "function") then return end
        self.elapsed = self.elapsed + updateStep
        if self.elapsed < 1 then return end
        self.elapsed = 0
        local ok = pcall(function()
            -- These are existing, read-only calls on valid native stations.
            local left = dev:get_station_info(0)
            local right = dev:get_station_info(5)
            if not (isHellfire(left) or isHellfire(right)) then return end
            self.done = true -- one report per device lifetime, not per rearm
            self:report(left, right)
        end)
        if not ok then
            self.done = true
            -- Never let optional diagnostics interrupt weapon operation, even
            -- if native metadata access or log output is unavailable.
            pcall(function()
                log.write("AH6L_WEAPON_API", log.INFO,
                    "STOP metadata/read/log error; diagnostics disabled; no programming attempted")
            end)
        end
    end
    return self
end

return Diagnostics
