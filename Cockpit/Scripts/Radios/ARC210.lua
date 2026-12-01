-- SPDX-License-Identifier: GPL-3.0-only
dofile(LockOn_Options.common_script_path..'Radio.lua')
dofile(LockOn_Options.script_path..'devices.lua')
dofile(LockOn_Options.script_path..'command_defs.lua')
GUI={range={min=30e6,max=399.975e6,step=25e3},displayName='V/UHF Radio AN/ARC-210',AM=true,FM=true}
local Core=dofile(LockOn_Options.script_path..'Radios/ARC210Core.lua')
local mission=get_aircraft_mission_data('Radio')or{}
local state=Core.new(mission[3]and mission[3].channels)
local dev=GetSelf();local bus=get_param_handle('Radio_Bus_Voltage')
local handles={}
for _,name in ipairs({'ON','DISPLAY_ON','TUNED_HZ','MODULATION','TUNING_REVISION','DF_SELECTED','LINE1','LINE2'})do
    handles[name]=get_param_handle('ARC210_'..name)
    handles[name]:set(name=='LINE1'and'ARC-210 OFF'or name=='LINE2'and''or 0)
end
local commands={}
for _,key in ipairs({'volume','function','freqMode','tune','cursor','page','load','modulation','squelch'})do commands[device_commands['ARC210_'..key]]=key end
make_default_activity(.1)
local lastHz,lastMod,lastVolume,lastSquelch,lastOn
local function publish()
    local hz,mod=state:tuning();local on=bus:get()>20 and state:available()
    -- Invalid selections disable the receiver rather than leave a hidden old tune.
    if Core.accepts(hz,mod)then
        if hz~=lastHz then dev:set_frequency(hz);lastHz=hz end
        if mod~=lastMod then dev:set_modulation(mod);lastMod=mod end
    end
    if state.volume~=lastVolume then dev:set_volume(state.volume);lastVolume=state.volume end
    if state.squelch~=lastSquelch then dev:set_squelch(state.squelch);lastSquelch=state.squelch end
    if on~=lastOn then dev:set_on(on);lastOn=on end
    local first,second=state:rows()
    handles.ON:set(on and 1 or 0);handles.TUNED_HZ:set(hz);handles.MODULATION:set(mod)
    handles.DISPLAY_ON:set(bus:get()>20 and state.mode~=0 and 1 or 0)
    handles.TUNING_REVISION:set(state.revision);handles.DF_SELECTED:set(state.mode==3 and 1 or 0)
    handles.LINE1:set(first);handles.LINE2:set(second)
end
function post_initialize()
    dev:performClickableAction(device_commands.ARC210_volume,1)
    dev:performClickableAction(device_commands.ARC210_freqMode,4/6)
    local birth=LockOn_Options.init_conditions.birth_place
    dev:performClickableAction(device_commands.ARC210_function,(birth=='GROUND_HOT'or birth=='AIR_HOT')and 4/6 or 1/6)
    dev:listen_command(device_commands.ARC210_modulation);dev:listen_command(device_commands.ARC210_squelch)
    publish()
end
function SetCommand(command,value)
    local key=commands[command];if key then state:command(key,value);publish()end
end
function update()publish()end
need_to_be_closed=false
