-- Terrain-only centre ray estimate, NOT a laser or object collision test.
local M = {}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
function M.cast(height,x,y,z,dx,dy,dz,max_range)
    for _,v in ipairs({x,y,z,dx,dy,dz,max_range}) do if not finite(v) then return -1,'INVALID' end end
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
    for high=10,max_range,10 do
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
return M
