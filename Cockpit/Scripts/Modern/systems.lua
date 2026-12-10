-- Shared aircraft data/reserve/laser settings; independent view on each head.
-- No fuel, engine or weapon controls. Native code write requires an explicit CODE field transfer.
local M={pages={MAIN=0,SYSTEMS=1,ENG=2,FUEL=3,WPN=4,LSR=5,SETTINGS=6},LOW_FUEL_LB=80}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function bound(v,a,b)return finite(v)and v>=a and v<=b end
local function reading(v,fmt)return finite(v)and string.format(fmt,v)or'---'end
local function hm(hours)
    if not bound(hours,0,99.99)then return'--:--'end
    local m=math.floor(hours*60+1e-7);return string.format('%02d:%02d',math.floor(m/60),m%60)
end
function M.validCode(v)
    if not finite(v)or v%1~=0 then return false end
    local s=tostring(v);return s:match('^1[1-7][1-8][1-8]$')~=nil
end
-- Constant-current-flow estimate of the EXISTING main/aux model, including
-- its overboard vent when transfer fills MAIN. This does not change the FM.
function M.fuelTimes(main,aft,flow,aux,reserve)
    if not bound(main,0,401.1)or not bound(aft,0,412.1)or not bound(flow,.01,2000)then return end
    if not aux then return main/flow,math.max(0,main-(reserve or 0))/flow,false end
    local transfer=197*2.20462262185
    local drain=aft/transfer
    if flow>transfer and main/(flow-transfer)<drain then return end -- insufficient feed: do not predict through starvation
    local fill=flow<transfer and math.max(0,401-main)/(transfer-flow)or math.huge
    local segments={{math.min(fill,drain),flow}}
    if fill<drain then segments[#segments+1]={drain-fill,transfer}end
    local remaining=math.min(401,main+(transfer-flow)*drain)
    segments[#segments+1]={remaining/flow,flow}
    local elapsed,quantity,untilReserve=0,main+aft,nil
    if quantity<=(reserve or 0)then untilReserve=0 end
    for _,segment in ipairs(segments)do
        local duration,rate=unpack(segment)
        if not untilReserve and quantity-rate*duration<=(reserve or 0)then untilReserve=elapsed+(quantity-(reserve or 0))/rate end
        quantity=quantity-rate*duration;elapsed=elapsed+duration
    end
    return elapsed,untilReserve or elapsed,fill<drain
end
function M.new(env)
    local s={heads={{menu='MAIN'},{menu='MAIN'}},reserveMode='LB',reserve=80,lastTime=nil,flow=nil}
    local get,set=env.get,env.set
    local scratch=assert(env.scratch)
    function s:visible(side,menu,available)
        local h=self.heads[side]
        if h.menu~=menu then h.notice=''end
        h.menu=menu;h.available=available
        set('AH6LSYS_'..(side==1 and'PILOT'or'COPILOT')..'_PAGE',M.pages[menu]or 0)
    end
    function s:edit(side,kind)
        local h=self.heads[side];if not h.available then return false end
        return scratch:apply(function(text,deleting)
            if kind=='CODE'then
                if deleting then return false,'LASER CODE CANNOT BE CLEARED'end
                local code=tonumber(text)
                if not text:match('^%d%d%d%d$')or not M.validCode(code)then return false,'INVALID LASER CODE'end
                if get('AH6LTGP_INSTALLED')~=1 or not M.validCode(get('AH6LCAMERA_LASER_CODE'))or not env.laser then
                    return false,'LASER UNAVAILABLE'
                end
                if not env.laser(code)then return false,'LASER CODE NOT SENT'end
                self.pendingCode=code;self.pendingTime=self.lastTime;h.notice='SETTING CODE'
            else
                local value=deleting and 0 or tonumber(text)
                if not deleting and(#text>7 or not(text:match('^%d+%.?%d*$')or text:match('^%.%d+$')))then return false,'INVALID RESERVE'end
                if not bound(value,0,kind=='LB'and 813 or 599)then return false,'INVALID RESERVE'end
                self.reserveMode=kind;self.reserve=value;h.notice=deleting and'RESERVE CLEARED / ZERO'or'RESERVE ACCEPTED'
            end
            return true
        end)
    end
    function s:button(side,key)
        local h=self.heads[side]
        if not h.available then return end
        if not(h.menu=='FUEL'and(key=='L1'or key=='L2')or h.menu=='LSR'and key=='L1')then scratch:cancelDelete()end
        if h.menu=='FUEL'and(key=='L1'or key=='L2')then self:edit(side,key=='L1'and'LB'or'MIN')
        elseif h.menu=='FUEL'and key=='L3'then self.reserveMode='LB';self.reserve=M.LOW_FUEL_LB;h.notice='RESERVE RESET / 80 LB'
        elseif h.menu=='LSR'and key=='L1'then
            self:edit(side,'CODE')
        end
    end
    function s:paste(text)
        return scratch:paste(text)
    end
    function s:key(key)
        return scratch:key(key)
    end
    function s:update(now)
        local live=bound(get('FM_PHYSICS_REVISION'),1,1000000)
        local function value(name,a,b)local v=get(name);if live and bound(v,a,b)then return v end end
        local main=value('MainFuelTank_lb',0,401.1);local aft=value('AftFuelTank_lb',0,412.1)
        local flow=value('DBG_FUEL_FLOW',0,2000)
        local dt=finite(now)and self.lastTime and now-self.lastTime or nil
        if not flow or not dt or dt<0 or dt>1 then self.flow=flow
        elseif dt>0 then self.flow=(self.flow or flow)+(flow-(self.flow or flow))*(1-math.exp(-dt/5))end
        self.lastTime=finite(now)and now or nil
        if not flow or flow<=.01 then self.flow=nil end
        local aux=env.draw and env.draw(152);local auxOpen=bound(aux,.999,1)
        -- A handle animation is not proof of native transfer. Observe a full
        -- second of AFT depletion near the modeled rate before counting it as
        -- usable fuel. Reset on missing data, time discontinuities or closure.
        if not(main and aft and finite(now)and auxOpen and aft>.001)
            or not dt or dt<0 or dt>1 then
            self.fuelSample=nil;self.transferObserved=false;self.ventObserved=false
        end
        if main and aft and finite(now)and auxOpen and aft>.001 then
            local sample=self.fuelSample
            if not sample then
                sample={time=now,main=main,aft=aft,burn=0,burnValid=true};self.fuelSample=sample
            elseif dt and dt>0 then
                if flow then sample.burn=sample.burn+flow*dt/3600 else sample.burnValid=false end
            end
            local elapsed=now-sample.time
            if elapsed>=1 then
                local loss=sample.aft-aft;local expected=197*2.20462262185*elapsed/3600
                self.transferObserved=loss>=expected*.5 and loss<=expected*1.5
                -- Only call it venting when MAIN is full and measured total
                -- loss exceeds engine burn. Future overflow remains solely
                -- part of the endurance calculation, not a current caution.
                local totalLoss=sample.main+sample.aft-main-aft
                self.ventObserved=self.transferObserved and main>=400.9 and sample.burnValid
                    and totalLoss>sample.burn+.01
                self.fuelSample={time=now,main=main,aft=aft,burn=0,burnValid=true}
            end
        end
        local transferring=auxOpen and self.transferObserved==true
        local total=main and aft and main+aft
        -- The aft tank is not directly engine-fed. Do not count it as usable
        -- endurance with AUX closed; overflow venting is not engine consumption.
        local usable=main and(transferring and total or main)
        local average=self.flow
        local reserveLB=self.reserveMode=='LB'and self.reserve or nil
        local endurance,toReserve
        if usable and average then endurance,toReserve=M.fuelTimes(main,aft,average,transferring,reserveLB)end
        if self.reserveMode=='MIN'then toReserve=endurance and math.max(0,endurance-self.reserve/60)end
        set('AH6LSYS_MAIN',reading(main,'MAIN %.1f LB'));set('AH6LSYS_AFT',reading(aft,'AFT %.1f LB'))
        set('AH6LSYS_TOTAL',reading(total,'TOTAL %.1f LB'));set('AH6LSYS_FLOW',reading(flow,'FLOW %.1f LB/H'))
        set('AH6LSYS_ENDUR','ENDUR EST '..hm(endurance));set('AH6LSYS_TO_RESERVE','TO RSV EST '..hm(toReserve))
        set('AH6LSYS_RESERVE',string.format('RSV %.1f %s',self.reserve,self.reserveMode=='LB'and'LB'or'MIN'))
        set('AH6LSYS_FUEL_BASIS',self.ventObserved and'AUX OPEN / FUEL VENT'
            or transferring and'MAIN + AFT / AUX OPEN'
            or auxOpen and(aft and aft<=.001 and'AUX OPEN / AFT EMPTY'or'MAIN ONLY / CHECK XFER')
            or bound(aux,-1,1)and'MAIN ONLY / AUX CLOSED'or'MAIN ONLY / AUX ----')
        local atReserve=reserveLB and usable and usable<=reserveLB or self.reserveMode=='MIN'and endurance and endurance<=self.reserve/60
        local lowFuel=main and main<=80
        set('AH6LSYS_FUEL_WARN',lowFuel and'LOW FUEL'or atReserve and'FUEL RESERVE'or'')
        -- One aircraft-wide annunciator drives both heads on EVERY page. Keep
        -- its dwell timer when the active set changes, unless the current
        -- message clears, so a chattering flag cannot starve other warnings.
        local alerts={}
        local oilP=value('ENG_OIL_PRESSURE_PSI',0,1000)
        local oilQualified=value('ENG_OIL_QUALIFIED',0,1)
        local oilLow=value('ENG_OIL_LOW',0,1)
        local oilOK=value('ENG_OIL_SCHEMA',1,1)==1 and value('ENG_OIL_VALID',1,1)==1 and oilP~=nil
            and(oilQualified==0 or oilQualified==1)and(oilLow==0 or oilLow==1)
            and(oilLow==0 or oilQualified==1)
        if live then
            -- Display-only thresholds: 98..105% is acceptable, including endpoints.
            -- Do not change the EFM's LIM_NR_* publications or the VIDS indications.
            local nr=value('EFM_NR_RPM',0,200)
            local rotorAlerts={LIM_NR_LOW=nr~=nil and nr<98,LIM_NR_HIGH=nr~=nil and nr>105}
            for _,row in ipairs({{'ENG_OUT_WARN','ENGINE OUT'},{'LIM_NR_LOW','LOW ROTOR RPM'},
                {'LIM_NR_HIGH','ROTOR RPM HIGH'},{'LIM_TOT_MAX','TOT LIMIT'},
                {'LIM_TORQUE_MAX','TORQUE LIMIT'},{'LIM_N1_HIGH','N1 LIMIT'}})do
                local active=rotorAlerts[row[1]]
                if active==nil then active=bound(get(row[1]),.5,math.huge)end
                if active then alerts[#alerts+1]=row[2]end
            end
            if not oilOK then alerts[#alerts+1]='OIL DATA'
            elseif oilQualified==1 and oilLow==1 then alerts[#alerts+1]='ENG OIL PRESS'end
            if lowFuel then alerts[#alerts+1]='LOW FUEL'end
            if atReserve then alerts[#alerts+1]='FUEL RESERVE'end
        else alerts[1]='ENG DATA'end
        local index
        for i,message in ipairs(alerts)do if message==self.alertCurrent then index=i;break end end
        if not index then index=1;self.alertAt=finite(now)and now or nil end
        if finite(now)then
            if not self.alertAt or(self.alertTime and now<self.alertTime)then self.alertAt=now end
            local steps=math.floor(math.max(0,now-self.alertAt)+1e-7)
            if #alerts>0 and steps>0 then index=(index-1+steps)%#alerts+1;self.alertAt=self.alertAt+steps end
            self.alertTime=now
        end
        self.alertCurrent=alerts[index]
        set('AH6LSYS_ALERT',self.alertCurrent or'');set('AH6LSYS_ALERT_COUNT',#alerts)
        for _,row in ipairs({{'N1','DBG_N1','N1 %.1f %%',0,110},{'N2','EFM_N2_RPM','N2 %.1f %%',0,130},
            {'NR','EFM_NR_RPM','NR %.1f %%',0,130},{'TRQ','ENGINE_TRQ','Q %.1f PSI',0,200},
            {'TOT','ENGINE_TOT','TOT %.0f C',-100,1500}})do set('AH6LSYS_'..row[1],reading(value(row[2],row[4],row[5]),row[3]))end
        local oilT=live and env.draw and env.draw(318)
        set('AH6LSYS_OIL_PRESS',reading(oilOK and oilP or nil,'OIL %.1f PSI'))
        set('AH6LSYS_OIL_TEMP',reading(bound(oilT,0,1)and(15+oilT*110)or nil,'OIL %.1f C'))
        local code=get('AH6LCAMERA_LASER_CODE');local codeOK=get('AH6LTGP_INSTALLED')==1 and M.validCode(code)
        set('AH6LSYS_LASER_CODE',codeOK and string.format('CODE %04d',code)or'CODE UNAVAILABLE')
        if self.pendingCode and codeOK and code==self.pendingCode and get('AH6LCAMERA_LASER_STATE')~=1 then
            for _,h in ipairs(self.heads)do if h.menu=='LSR'then h.notice='CODE SET / LASER OFF'end end
            self.pendingCode=nil
        elseif self.pendingCode and finite(now)and self.pendingTime and now-self.pendingTime>1 then
            for _,h in ipairs(self.heads)do if h.menu=='LSR'then h.notice='CODE NOT SET'end end
            self.pendingCode=nil
        end
        set('AH6LSYS_LASER_STATE',get('AH6LCAMERA_LASER_STATE')==1 and'LASER ON'or'LASER OFF / INHIBITED')
        local stamp=get('AH6LWPN_TIME')
        local fresh=get('AH6LWPN_READY')==1 and finite(now)and finite(stamp)and stamp>=0 and now-stamp>=0 and now-stamp<.5
        set('AH6LSYS_WPN_VALID',fresh and 1 or 0)
        set('AH6LSYS_WPN_COMMON',fresh and((get('AH6LWPN_POWER')==1 and'AMS PWR ON'or'AMS PWR OFF')..' / '..(get('AH6LWPN_MASTER')==1 and'MASTER ARM'or'MASTER SAFE'))or'WEAPON DATA UNAVAILABLE')
        set('AH6LSYS_WPN_SELECT',fresh and('SELECT '..(({[-1]='LEFT',[0]='BOTH',[1]='RIGHT'})[get('AH6LWPN_SELECTOR')]or'N/A'))or'SELECT N/A')
        for i,h in ipairs(self.heads)do
            local p='AH6LSYS_'..(i==1 and'PILOT'or'COPILOT')..'_'
            set(p..'ENTRY','');set(p..'EDIT',0);set(p..'EDIT_TITLE','')
            set(p..'NOTICE',h.notice or'')
        end
    end
    return s
end
return M
