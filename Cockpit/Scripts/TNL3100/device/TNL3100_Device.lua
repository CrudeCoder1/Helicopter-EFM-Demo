-- Front panel/power adapter. Receiver and navigation share one owner in ARGUS.
dofile(LockOn_Options.script_path..'devices.lua')
dofile(LockOn_Options.script_path..'command_defs.lua')
local Link=dofile(LockOn_Options.script_path..'TNL3100/core/ControlLink.lua')
local link=Link.new(get_param_handle)
local dev=GetSelf()
local power=get_param_handle('TNL3100_Power')
local ready=get_param_handle('TNL3100_Ready')
local alive=get_param_handle('TNL3100_ReceiverTime')
local dc=get_param_handle('DC_Bus_Voltage')
local ac=get_param_handle('AC_26_Bus_Voltage')
local pwrKnob=0
local powered=false
local knobs={[device_commands.TNL_OutKnob]=0,[device_commands.TNL_InnKnob]=0}
local keys={device_commands.TNL_ENT,device_commands.TNL_NAV,device_commands.TNL_WPT,
    device_commands.TNL_APT,device_commands.TNL_DCT,device_commands.TNL_FPL,
    device_commands.TNL_CALC,device_commands.TNL_AUX,device_commands.TNL_MSG}
local codes={};for i,key in ipairs(keys)do codes[key]=i+2 end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function time()local t=get_model_time();return finite(t) and t or 0 end
local function refreshPower()
    local on=dc:get()>16 and ac:get()>16 and pwrKnob==1
    if on~=powered then powered=on;link:reset()end
    power:set(on and 1 or 0)
end
update_time_step=.1
make_default_activity(update_time_step)
power:set(0);ready:set(0)
get_param_handle('TNL3100_Line1'):set('RECEIVER STARTING')
get_param_handle('TNL3100_Line2'):set('DCS FAMILY PROFILE')
link:reset();link:heartbeat(time())
function post_initialize()
    if type(get_cockpit_draw_argument_value)=='function' then
        for command,argument in pairs({[device_commands.TNL_OutKnob]=74,[device_commands.TNL_InnKnob]=75})do
            local v=get_cockpit_draw_argument_value(argument)
            if finite(v) and v>=0 and v<=1 then knobs[command]=math.floor(v*20+.5)%20 end
        end
    end
    local birth=LockOn_Options.init_conditions.birth_place
    if birth=='GROUND_HOT' or birth=='AIR_HOT' then dev:performClickableAction(device_commands.TNL_PWR,1)end
end
function SetCommand(command,value)
    if not finite(value)then return end
    if command==device_commands.TNL_PWR then pwrKnob=value;refreshPower();return end
    refreshPower()
    if knobs[command]~=nil then
        if value<0 or value>1 then return end
        -- Both mouse and HOTAS deliver absolute 20-detent animation values.
        local index=math.floor(value*20+.5)%20
        local previous=knobs[command];knobs[command]=index
        local delta=(index-previous+10)%20-10
        if powered then
            for _=1,math.abs(delta)do
                if not link:send(command==device_commands.TNL_OutKnob and 1 or 2,delta>0 and 1 or -1,time())then break end
            end
        end
    elseif codes[command] and powered and (value==0 or value==1)then link:send(codes[command],value,time())end
end
function update()
    refreshPower();link:heartbeat(time())
    local stamp=alive:get();local now=time()
    ready:set(powered and finite(stamp) and stamp>=0 and now>=stamp-.01 and now-stamp<=1 and 1 or 0)
end
need_to_be_closed=false
