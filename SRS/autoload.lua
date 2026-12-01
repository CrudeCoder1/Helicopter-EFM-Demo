-- SPDX-License-Identifier: GPL-3.0-only
-- Original AH-6L aircraft-mod SRS exporter; no installed SRS/export edits needed.
-- Reads scalars/native radio getters only. No sockets, files, tuning or VOIP API.
local M={}
local installed=setmetatable({},{__mode='k'}) -- SRS registry tables only; never native device objects.
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function unit(v)return finite(v)and v>=0 and v<=1 end
local function close(a,b)return finite(a)and math.abs(a-b)<.0001 end
function M.register(SR,options)
    assert(type(SR)=='table'and type(SR.exporters)=='table')
    assert(SR.exporters['AH-6L']==nil or SR.exporters['AH-6L']==installed[SR],'Refusing to overwrite another AH-6L SRS exporter')
    -- Standard autoload register(SR) is receive/selection metadata only. Forwarding
    -- cockpit PTT into a running voice client requires a separate explicit opt-in.
    local cockpitPTT=type(options)=='table'and options.cockpitPTT==true
    local lastUnit,lastTime,lastBeat,lastWall,lastAdvanceWall,advanced=nil,nil,nil,nil,nil,false
    SR.exporters['AH-6L']=function(data)
        data=type(data)=='table'and data or {};if type(data.radios)~='table'then data.radios={}end
        data.ptt=false;data.selected=-1;data.control=1;data.intercomHotMic=false
        data.capabilities={dcsPtt=cockpitPTT,dcsIFF=false,dcsRadioSwitch=true,intercomHotMic=false,
            desc='AH-6L cockpit tuning, power and volume; use SRS PTT bindings'}
        for slot=1,6 do
            local r=type(data.radios[slot])=='table'and data.radios[slot]or {};data.radios[slot]=r
            r.freq=1;r.modulation=3;r.volume=0;r.secFreq=0;r.freqMode=0;r.volMode=0
            r.enc=false;r.encKey=0;r.encMode=0;r.retransmit=false;r.rtMode=2;r.expansion=false
            r.rxOnly=false
        end
        data.radios[1].name='Intercom';data.radios[2].name='AN/ARC-186';data.radios[3].name='AN/ARC-182';data.radios[4].name='AN/ARC-210'
        local ok,state=pcall(function()
            if data.unit~='AH-6L'or not finite(data.unitId)or data.unitId<0 then return nil end
            local panel=GetDevice(0);local function arg(n)return panel:get_argument_value(n)end
            local now=LoGetModelTime();local beat=arg(901);local version=arg(900)
            if not finite(now)or now<0 or not unit(beat)or not(close(version,1)or close(version,2))or not close(arg(907),1)then return nil end
            local age=(now%60-beat*60)%60
            if age>1.5 and age<59.8 then return nil end
            local wall=type(os)=='table'and type(os.time)=='function'and os.time()or nil
            local s={version=version,time=now,wall=wall,beat=beat,selected=arg(902),ptt=arg(903),master=arg(904),
                monitor1=arg(905),monitor2=arg(906),owner=arg(908),guard=arg(909),knob1=arg(85),knob2=arg(95)}
            if close(version,2)then
                s.monitor3=arg(910);s.knob3=arg(106)
                if not unit(s.monitor3)or not unit(s.knob3)then return nil end
            end
            for _,name in ipairs({'master','monitor1','monitor2','knob1','knob2'})do if not unit(s[name])then return nil end end
            if not(close(s.ptt,0)or close(s.ptt,1))or not(close(s.guard,0)or close(s.guard,1))then return nil end
            if not close(arg(900),version)or not close(arg(901),beat)then return nil end
            return s
        end)
        if not ok or not state then lastBeat=nil;advanced=false;lastAdvanceWall=nil;return data end
        if lastUnit~=data.unitId or not lastTime or state.time<lastTime or
            (finite(state.wall)and finite(lastWall)and state.wall<lastWall)then
            advanced=false;lastBeat=nil;lastAdvanceWall=nil
        end
        if lastBeat and not close(lastBeat,state.beat)then advanced=true;lastAdvanceWall=state.wall end
        lastUnit=data.unitId;lastTime=state.time;lastBeat=state.beat;lastWall=state.wall
        local intercom=data.radios[1];intercom.freq=100;intercom.modulation=2;intercom.volume=state.master
        intercom.freqMin=100;intercom.freqMax=100
        local radioIds=close(state.version,2)and{17,18,24}or{17,18}
        for index,id in ipairs(radioIds)do
            local r=data.radios[index+1];r.freqMin=index~=2 and 30e6 or 108e6;r.freqMax=index==1 and 151.975e6 or 399.975e6
            local good,hz,mod=pcall(function()
                -- Use SRS's supported fresh native getter helpers (5 kHz rounding).
                -- Its modulation helper catches errors and returns AM; separately
                -- require a genuine getter so a fault cannot masquerade as AM.
                local device=GetDevice(id)
                if not device or type(device)=='number'or not device:is_on()then return 1,3 end
                local rawMod=device:get_modulation();local reported=SR.getRadioModulation(id)
                if rawMod~=reported then return 1,3 end
                return SR.getRadioFrequency(id),reported
            end)
            if good and finite(hz)and hz>=r.freqMin and hz<=r.freqMax and(mod==0 or mod==1)then
                r.freq=hz;r.modulation=mod
                r.volume=state.master*state['monitor'..index]*state['knob'..index]
                r.rxOnly=index==1 and hz>=108e6 and hz<116e6
            end
        end
        for selected=0,#radioIds do if close(state.selected,selected/4)then data.selected=selected end end
        if data.selected>=0 then
            local target=data.radios[data.selected+1]
            local wallFresh=finite(state.wall)and finite(lastAdvanceWall)and state.wall>=lastAdvanceWall and state.wall-lastAdvanceWall<=2
            data.ptt=cockpitPTT and advanced and wallFresh and close(state.ptt,1)and close(state.guard,0)and
                close(state.owner,data.selected/4)and target.freq>1 and not target.rxOnly
        end
        return data
    end
    installed[SR]=SR.exporters['AH-6L']
    if type(SR.log)=='function'then SR.log('AH-6L cockpit radio exporter registered (SRS PTT; no intercom hot mic)')end
end
return M
