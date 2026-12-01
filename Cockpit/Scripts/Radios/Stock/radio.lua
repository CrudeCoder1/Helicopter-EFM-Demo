-- SPDX-License-Identifier: GPL-3.0-only
-- Runtime promotion of the qualified proxy: no profile lock or test scenarios.
local loader=assert(package.loadlib(LockOn_Options.script_path..'../../bin/AH6LRadioOps.dll','luaopen_AH6LRadioOps'))
local ops=loader()
assert(type(ops)=='table'and ops.version_gate==true and ops.has_PTT_API==false,'Stock radio host gate refused')
local compat=dofile(LockOn_Options.script_path..'Radios/Stock/stock_compat.lua')
local raw_self,proxy=GetSelf,nil
GetSelf=function()
    if not proxy then proxy=compat.create(raw_self(),GUI.range)end
    return proxy
end
dofile(LockOn_Options.script_path..'Radios/'..AH6L_STOCK_RADIO_SCRIPT)
local original_post,original_update,original_command=post_initialize,update,SetCommand
local report=dofile(LockOn_Options.script_path..'Radios/Stock/report.lua')(ops)
local ticks=0
function post_initialize()
    local result=ops.configure_self_squelch()
    assert(result.dispatched and result.squelch_present,'Stock radio native squelch configuration refused')
    original_post();report('candidate_post_initialize',AH6L_STOCK_RADIO_SCRIPT)
end
function update()
    original_update();ticks=ticks+1
    if ticks==1 or ticks==10 or ticks==60 then report('candidate_update_'..ticks,AH6L_STOCK_RADIO_SCRIPT)end
end
function SetCommand(command,value)return original_command(command,value)end
need_to_be_closed=false
