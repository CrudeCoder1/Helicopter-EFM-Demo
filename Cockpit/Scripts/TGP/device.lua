-- No aircraft systems or accepted flight-model parameters are modified.
local exterior=LockOn_Options.script_path..'../../TGPExteriorRuntimeAssets/'
AH6LCAMERA_MOUNT=dofile(exterior..'geometry.lua').cameraMount(dofile(exterior..'placement.lua'))
AH6LTGP_LOG_DIR=lfs.writedir()..'Logs/'
-- Explicit opt-in for native TGP diagnostics. No deliberately invalid log paths.
-- Effective with a matching native bundle; older DLLs ignore this flag.
AH6LTGP_DIAGNOSTICS=false
local range=dofile(LockOn_Options.script_path..'TGP/terrain_range.lua')
local cast_range=range.new_tick_cache()
local ok,terrain=pcall(require,'terrain')
local heading=dofile(LockOn_Options.script_path..'TGP/heading.lua')
local sensors
function AH6LCOMPASS_SAMPLE(x,z,fx,fz)
    -- Retry if unavailable during initialization; never use stale heading values.
    if not sensors and type(get_base_data)=='function'then
        local available,data=pcall(get_base_data);if available then sensors=data end
    end
    return heading.solve(sensors,x,z,fx,fz)
end
function AH6LTERRAIN_RANGE(x,y,z,dx,dy,dz)
    if not ok or type(terrain.GetHeight)~='function' then return -1 end
    local stamp=type(get_model_time)=='function' and get_model_time() or nil
    return cast_range(stamp,terrain.GetHeight,x,y,z,dx,dy,dz,20000)
end

local inventory=dofile(LockOn_Options.script_path..'TGP/loadout.lua')
function AH6LTGP_INSTALLED() return inventory.sample(GetDevice) end

-- Read-only authoritative supply gate. Battery, generator and external power
-- are already resolved by the EFM into this bus; never operate their switches.
local mfd_dc
local modern=dofile(LockOn_Options.script_path..'Modern/installation.lua')
function AH6LMFD_FOLD_AVAILABLE()return modern.enabled()end
function AH6LMFD_DC_AVAILABLE()
    if not modern.enabled()then return false end
    local ok,value=pcall(function()
        if not mfd_dc then mfd_dc=get_param_handle('DC_Bus_Voltage')end
        return mfd_dc:get()
    end)
    return ok and type(value)=='number'and value==value and value<math.huge and value>18
end

-- Called ONLY by the native sensor's simulation update, never its render thread.
local slaveHandles={}
function AH6LNAV_SLAVE_REQUEST()
    local function read(key)
        if not slaveHandles[key]then slaveHandles[key]=get_param_handle('AH6LNAV_SLAVE_'..key)end
        return slaveHandles[key]:get()
    end
    local seq=read('SEQ');local stamp=read('TIME')
    local x,y,z=read('X'),read('Y'),read('Z');local protocol=read('PROTOCOL')
    if read('SEQ')~=seq then return 0,0,0,0,0,0 end
    return seq,stamp,x,y,z,protocol
end

dofile(LockOn_Options.script_path..'MFDL/clipboard_device.lua')
