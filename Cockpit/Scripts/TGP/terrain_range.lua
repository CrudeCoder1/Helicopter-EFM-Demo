-- Terrain-only centre ray estimate, NOT a laser or object collision test.
local M = {}
local unpack_values=unpack or table.unpack
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
function M.cast(height,x,y,z,dx,dy,dz,max_range)
    if not (finite(x) and finite(y) and finite(z) and finite(dx) and finite(dy)
        and finite(dz) and finite(max_range)) then return -1,'INVALID' end
    local norm=math.sqrt(dx*dx+dy*dy+dz*dz)
    if math.abs(norm-1)>0.001 or max_range<=0 or max_range>30000 then return -1,'INVALID' end
    local function gap(t)
        local ok,h=pcall(height,x+dx*t,z+dz*t)
        if not ok or not finite(h) then return nil end
        return y+dy*t-h
    end
    local previous=gap(0)
    if not previous then return -1,'TERRAIN ERROR' end
    if previous<=0.05 then return -1,'ORIGIN BELOW TERRAIN' end
    local low=0
    -- Bounded 10 m sampling, then bisection. Thin ridges can be missed; no
    -- building/tree/vehicle occlusion is represented. No upward-ray rejection:
    -- an upward ray can still meet a nearby mountain.
    local high=0
    while high<max_range do
        high=math.min(max_range,high+10)
        local g=gap(high)
        if not g then return -1,'TERRAIN ERROR' end
        if g<=0 then
            local hi=high
            for _=1,18 do
                local middle=(low+hi)*0.5;local m=gap(middle)
                if not m then return -1,'TERRAIN ERROR' end
                if m>0 then low=middle else hi=middle end
            end
            local distance=(low+hi)*0.5
            return distance,'TERRAIN EST',x+dx*distance,y+dy*distance,z+dz*distance
        end
        low=high
    end
    return -1,'NO TERRAIN HIT'
end

-- One exact query per simulation tick, scoped to this Lua device/module instance.
-- Never reuse across time, changed rays/providers/ranges, or unavailable clocks.
-- Keep the 10 m march: coarse far-field steps can skip foreground ridges and
-- incorrectly clear locked/laser LOS. Bisection cannot recover a missed bracket.
function M.new_tick_cache()
    local last_stamp,last_args,last_result
    local function pack(...)return {n=select('#',...),...}end
    return function(stamp,height,x,y,z,dx,dy,dz,max_range)
        local a=last_args
        if finite(stamp) and stamp>=0 and stamp==last_stamp and a and last_result
            and a[1]==height and a[2]==x and a[3]==y and a[4]==z and a[5]==dx
            and a[6]==dy and a[7]==dz and a[8]==max_range then
            return unpack_values(last_result,1,last_result.n)
        end
        last_stamp,last_args,last_result=nil,nil,nil
        local result=pack(M.cast(height,x,y,z,dx,dy,dz,max_range))
        if finite(stamp) and stamp>=0 and (result[1]>=0 or result[2]=='NO TERRAIN HIT') then
            last_stamp=stamp;last_args={height,x,y,z,dx,dy,dz,max_range};last_result=result
        end
        return unpack_values(result,1,result.n)
    end
end
return M
