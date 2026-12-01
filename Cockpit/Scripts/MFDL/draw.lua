-- SPDX-License-Identifier: GPL-3.0-only
local prefix='AH6LMFDL_'..(AH6LMFD_SIDE==1 and'COPILOT'or'PILOT')..'_'
local handles={};for _,n in ipairs({'MODE','SYM','PNL'})do handles[n]=get_param_handle(prefix..n)end
local brightness=get_param_handle('AH6LCAMERA_BRIGHTNESS')
local contrast=get_param_handle('AH6LCAMERA_CONTRAST')
local side=AH6LMFD_SIDE==1 and'COPILOT'or'PILOT'
local detents=dofile(LockOn_Options.script_path..'../Scripts/MFDL/rig.lua')[side].mode_detent_arguments
assert(detents,'Saved-model selector detent contract required')
function AH6LMFDL_DRAW()
    local mode=handles.MODE:get();local selector=mode<.25 and detents.OFF or mode<.75 and detents.NT or detents.DAY
    return selector,handles.SYM:get(),brightness:get()/100,handles.PNL:get(),contrast:get()/100,handles.PNL:get()
end
