-- SPDX-License-Identifier: GPL-3.0-only
dofile(LockOn_Options.common_script_path..'Radio.lua')
dofile(LockOn_Options.common_script_path..'mission_prepare.lua')
local gettext=require('i_18n');_=gettext.translate
GUI={range={min=30e6,max=151.975e6,step=25e3},displayName=_('VHF Radio AN/ARC-186'),AM=true,FM=true}
dofile(LockOn_Options.script_path..'devices.lua')
dofile(LockOn_Options.script_path..'command_defs.lua')
dofile(LockOn_Options.script_path..'utilityFunctions.lua')
local Band=dofile(LockOn_Options.script_path..'Radios/ARC186Band.lua')
dev=GetSelf()
make_default_activity(.5)
RadioBusVoltage=get_param_handle('Radio_Bus_Voltage')
local mission=get_aircraft_mission_data('Radio')or{}
local radio=type(mission)=='table'and mission[1]or nil
local channels=type(radio)=='table'and radio.channels or{}
if type(channels)~='table'then channels={}end
local tens,ones,tenths,quarters=13,3,0,0
local modeSelected,channelSelected=1,1 -- PRE/MAN/EMER AM/EMER FM; channels 1..20
local switchOn,tuningValid,transmit=false,false,false
local lastHz,lastMod,lastOn
local handles={}
for _,name in ipairs({'ON','TUNED_HZ','MODULATION','RECEIVE_ONLY','TX_READY'})do
    handles[name]=get_param_handle('ARC186_'..name);handles[name]:set(0)
end
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function detent(value,scale,maximum)return math.max(0,math.min(maximum,math.floor(value*scale+.5)))end
local function power()
    local on=RadioBusVoltage:get()>20 and switchOn and tuningValid
    if on~=lastOn then dev:set_on(on);lastOn=on end
    handles.ON:set(on and 1 or 0);handles.TX_READY:set(on and transmit and 1 or 0)
end
local function tune()
    local requested
    if modeSelected==0 then
        local mhz=channels[channelSelected]
        if finite(mhz)then requested=mhz*1e6 end
    elseif modeSelected==1 then requested=tens*10e6+ones*1e6+tenths*100e3+quarters*25e3
    elseif modeSelected==2 then requested=121.5e6
    elseif modeSelected==3 then requested=40.5e6 end
    local hz,mod,canTransmit=Band.channel(requested)
    tuningValid=hz~=nil;transmit=canTransmit==true
    if tuningValid then
        if mod~=lastMod then dev:set_modulation(mod);lastMod=mod end
        if hz~=lastHz then dev:set_frequency(hz);lastHz=hz end
    end
    -- An invalid tune disables reception instead of leaving an old channel active.
    handles.TUNED_HZ:set(hz or 0);handles.MODULATION:set(mod or-1)
    handles.RECEIVE_ONLY:set(tuningValid and not transmit and 1 or 0)
    power()
end
function post_initialize()
    dev:performClickableAction(device_commands.ARC186_vol,1)
    dev:performClickableAction(device_commands.ARC186_FreqMode,1/3)
    dev:performClickableAction(device_commands.ARC186_SquelchToneSw,0)
    dev:performClickableAction(device_commands.ARC186_10MHz,10/13)
    dev:performClickableAction(device_commands.ARC186_1MHz,.3)
    local birth=LockOn_Options.init_conditions.birth_place
    if birth=='GROUND_HOT'or birth=='AIR_HOT'then dev:performClickableAction(device_commands.ARC186_mode,1)end
    tune()
end
function SetCommand(command,value)
    if not finite(value)then return end
    if command==device_commands.ARC186_10MHz then tens=3+detent(value,13,12)
    elseif command==device_commands.ARC186_1MHz then ones=detent(value,10,9)
    elseif command==device_commands.ARC186_tenthMHz then tenths=detent(value,10,9)
    elseif command==device_commands.ARC186_quartMHz then quarters=detent(value,4,3)
    elseif command==device_commands.ARC186_mode then switchOn=value>0
    elseif command==device_commands.ARC186_FreqMode then modeSelected=detent(value,3,3)
    elseif command==device_commands.ARC186_chan then channelSelected=detent(value,20,19)+1
    elseif command==device_commands.ARC186_SquelchToneSw then dev:set_squelch(value> -1)
    elseif command==device_commands.ARC186_vol then dev:set_volume(math.max(0,math.min(1,value)))
    else return end
    tune()
end
function update()power()end
need_to_be_closed=false
