-- Shared physical dimensions of the qualified MX-15D export, aircraft axes.
-- No simulator calls; placement.lua remains the user's installation authority.
local M={gimbal_centre={0,-0.30343281703817687,0},radius_m=0.2095,bottom_clearance_m=0.23,aft_offset_m=0.30}
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
function M.cameraMount(placement)
    assert(type(placement)=='table' and #placement==3)
    for i=1,3 do assert(finite(placement[i]),'Invalid TGP installation coordinate')end
    -- Fixed-origin fallback. The user-tunable bottom clearance and aft offset
    -- above move only the optical origin; physical pod placement is unchanged.
    -- Orientation still follows the compensated optical LOS. This does NOT
    -- claim that the lens origin articulates with the exterior gimbal.
    return {placement[1]+M.gimbal_centre[1]-M.aft_offset_m,
            placement[2]+M.gimbal_centre[2]-M.radius_m-M.bottom_clearance_m,
            placement[3]+M.gimbal_centre[3]}
end
return M
