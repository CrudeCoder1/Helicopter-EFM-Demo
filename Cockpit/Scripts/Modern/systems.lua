-- Shared aircraft data/reserve/laser settings; independent view on each head.
-- No fuel, engine or weapon controls. The only native write is explicit LSR ENT.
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
    local s={heads={{menu='MAIN'},{menu='MAIN'}},reserveMode='LB',reserve=80,focus=nil,lastTime=nil,flow=nil,clipboardRevision=0}
    local get,set=env.get,env.set
    function s:cancel(side,message)
        if self.focus and(not side or self.focus.side==side)then
            self.clipboardRevision=self.clipboardRevision+1
            local h=self.heads[self.focus.side];h.notice=message or'ENTRY CANCELLED';self.focus=nil
        end
    end
    function s:visible(side,menu,available)
        local h=self.heads[side]
        if not available or h.menu~=menu then self:cancel(side)end
        if h.menu~=menu then h.notice=''end
        h.menu=menu;h.available=available
        set('AH6LSYS_'..(side==1 and'PILOT'or'COPILOT')..'_PAGE',M.pages[menu]or 0)
    end
    function s:edit(side,kind)
        self:cancel(nil,'OTHER MFD HAS KEYBOARD')
        if env.begin then env.begin()end
        self.clipboardRevision=self.clipboardRevision+1
        self.focus={side=side,kind=kind,text='',cursor=0};self.heads[side].notice='MFK: ENT ACCEPT / CLR CLEAR'
    end
    function s:button(side,key)
        local h=self.heads[side]
        if not h.available then return end
        if h.menu=='FUEL'and(key=='L1'or key=='L2')then self:edit(side,key=='L1'and'LB'or'MIN')
        elseif h.menu=='FUEL'and key=='L3'then self:cancel();self.reserveMode='LB';self.reserve=M.LOW_FUEL_LB;h.notice='RESERVE RESET / 80 LB'
        elseif h.menu=='LSR'and key=='L1'then
            if get('AH6LTGP_INSTALLED')==1 and M.validCode(get('AH6LCAMERA_LASER_CODE'))then self:edit(side,'CODE')
            else h.notice='LASER UNAVAILABLE'end
        end
    end
    function s:paste(text)
        local f=self.focus;if not f then return false end
        self.clipboardRevision=self.clipboardRevision+1
        local h=self.heads[f.side];if not h.available then self:cancel();return false end
        -- Insert a bounded numeric draft atomically at the normal MFK cursor.
        -- Never turn clipboard content into commands or implicitly press ENT.
        local maximum=f.kind=='CODE'and 4 or 7
        if type(text)~='string'or #text==0 or #text>maximum then h.notice='CLIPBOARD TOO LONG / EMPTY';return false end
        local draft=f.text:sub(1,f.cursor)..text..f.text:sub(f.cursor+1)
        local valid=f.kind=='CODE'and draft:match('^%d+$')or f.kind~='CODE'and draft:match('^%d*%.?%d*$')
        if not valid then h.notice='NUMERIC FIELD';return false end
        if #draft>maximum then h.notice='MAX '..maximum..' CHARACTERS';return false end
        f.text=draft;f.cursor=f.cursor+#text;h.notice='MFK: ENT ACCEPT / CLR CLEAR';return true
    end
    function s:key(key)
        local f=self.focus;if not f then return end
        self.clipboardRevision=self.clipboardRevision+1
        local h=self.heads[f.side];if not h.available then self:cancel();return end
        if key=='CLR'then f.text='';f.cursor=0;h.notice='FIELD CLEARED / ENT TO ACCEPT'
        elseif key=='DEL'then
            if f.cursor>0 then f.text=f.text:sub(1,f.cursor-1)..f.text:sub(f.cursor+1);f.cursor=f.cursor-1 end
        elseif key=='LEFT'then f.cursor=math.max(0,f.cursor-1)
        elseif key=='RIGHT'then f.cursor=math.min(#f.text,f.cursor+1)
        elseif key=='RTN'or key=='ENT'then
            local v=tonumber(f.text)
            if f.kind=='CODE'then
                if #f.text~=4 or not M.validCode(v)then h.notice='INVALID LASER CODE';return end
                if get('AH6LTGP_INSTALLED')~=1 or not env.laser then h.notice='LASER UNAVAILABLE';return end
                local ok=env.laser(v)
                if not ok then h.notice='LASER CODE NOT SENT';return end
                self.pendingCode=v;self.pendingTime=self.lastTime;h.notice='SETTING CODE'
            else
                if not bound(v,0,f.kind=='LB'and 813 or 599)then h.notice='INVALID RESERVE';return end
                self.reserveMode=f.kind;self.reserve=v;h.notice='RESERVE ACCEPTED'
            end
            self.focus=nil
        elseif type(key)=='string'and(key:match('^%d$')or(key=='DOT'and f.kind~='CODE'and not f.text:find('.',1,true)))then
            local ch=key=='DOT'and'.'or key;local maximum=f.kind=='CODE'and 4 or 7
            if #f.text<maximum then f.text=f.text:sub(1,f.cursor)..ch..f.text:sub(f.cursor+1);f.cursor=f.cursor+1 end
        end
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
        local aux=env.draw and env.draw(152);local auxOpen=bound(aux,.001,1)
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
        local oilP=live and env.draw and env.draw(319);local oilT=live and env.draw and env.draw(318)
        set('AH6LSYS_OIL_PRESS',reading(bound(oilP,0,1)and oilP*200 or nil,'OIL %.1f PSI'))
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
            local f=self.focus and self.focus.side==i and self.focus
            set(p..'ENTRY',f and((f.kind=='CODE'and'CODE 'or'RSV ')..f.text:sub(1,f.cursor)..'_'..f.text:sub(f.cursor+1))or'')
            set(p..'EDIT',f and 1 or 0)
            set(p..'EDIT_TITLE',f and(f.kind=='CODE'and'LASER CODE'or('RESERVE '..f.kind))or'')
            set(p..'NOTICE',h.notice or'')
        end
    end
    return s
end
return M
