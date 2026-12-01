-- SPDX-License-Identifier: GPL-3.0-only
-- One pilot master drives both housings and every UI/shared-TGP plane.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<1000 end
function M.housing(side)
    assert(side=='PILOT'or side=='COPILOT','Unknown MFD head')
    -- This relative path works from main Scripts/ and either child cockpit.
    local position=dofile(LockOn_Options.script_path..'../MFD10/placement.lua')
    for _,key in ipairs({'x','y','z'})do assert(finite(position[key]),'MFD placement needs finite metres: '..key)end
    assert((position.yaw or 0)==0 and(position.pitch or 0)==0 and(position.roll or 0)==0,
        'Installation tilt is baked into the model; tune x/y/z only')
    return {x=position.x,y=position.y,z=side=='PILOT'and position.z or-position.z,yaw=0,pitch=0,roll=0}
end
function M.indicator(side)
    local position=M.housing(side)
    local rig=dofile(LockOn_Options.script_path..'MFDL/rig.lua')[side]
    local result={};for key,value in pairs(rig.indicator)do result[key]=value end
    result.sx_l=result.sx_l+position.x-rig.root_native_m[1]
    result.sy_l=result.sy_l+position.y-rig.root_native_m[2]
    result.sz_l=result.sz_l+position.z-rig.root_native_m[3]
    return result
end
function M.offset(shared,head)
    local angle=-math.rad(shared.rz_l);local c,s=math.cos(angle),math.sin(angle)
    local x,y=head.sx_l-shared.sx_l,head.sy_l-shared.sy_l
    -- Element horizontal points toward native -Z; vertical/normal inherit tilt.
    return {shared.sz_l-head.sz_l,-s*x+c*y,c*x+s*y}
end
function M.shared(pilot,copilot)
    for _,key in ipairs({'rx_l','ry_l','rz_l'})do assert(pilot[key]==copilot[key],'Shared sensor requires matching screen orientation')end
    local result={rx_l=pilot.rx_l,ry_l=pilot.ry_l,rz_l=pilot.rz_l,
        sx_l=(pilot.sx_l+copilot.sx_l)/2,sy_l=(pilot.sy_l+copilot.sy_l)/2,sz_l=(pilot.sz_l+copilot.sz_l)/2}
    local p,c=M.offset(result,pilot),M.offset(result,copilot)
    result.sw=math.max(pilot.sw,copilot.sw)+math.abs(p[1]-c[1])
    result.sh=math.max(pilot.sh,copilot.sh)+math.abs(p[2]-c[2])
    return result
end
return M
