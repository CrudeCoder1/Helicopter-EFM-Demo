-- Read-only magnetic camera bearing using ARGUS's paired base-sensor convention.
-- No shared ARGUS state, hard-coded variation or aircraft-heading substitution.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function signed(v)return (v+math.pi)%(2*math.pi)-math.pi end
local function sample(sensors,key)
    -- Base data may be a table or an indexed native object. Protect lookup too.
    local ok,value=pcall(function()return sensors[key]()end)
    if ok and finite(value)then return value end
end
-- Reference 3=magnetic; 0=undefined. Do not label true/grid fallback as magnetic.
-- Returns bearing degrees, reference, grid-to-magnetic radians, CCW grid yaw,
-- and CW magnetic aircraft heading. References 1/2 remain reserved for true/grid.
function M.solve(sensors,x,z,fx,fz)
    if not finite(x)or not finite(z)or not finite(fx)or not finite(fz)then return 0,0,0,0,0 end
    local length2=fx*fx+fz*fz
    if not finite(length2)or length2<1e-10 then return 0,0,0,0,0 end
    local yaw,magnetic=sample(sensors,'getHeading'),sample(sensors,'getMagneticHeading')
    if not yaw or not magnetic then return 0,0,0,0,0 end
    yaw=signed(yaw);magnetic=magnetic%(2*math.pi)
    -- Grid aircraft heading=-yaw. Adding yaw+magnetic rotates ANY world LOS
    -- into the same magnetic frame as the other instruments, at aircraft location.
    local correction=signed(yaw+magnetic)
    return math.deg((math.atan2(fz,fx)+correction)%(2*math.pi)),3,correction,yaw,magnetic
end
return M
