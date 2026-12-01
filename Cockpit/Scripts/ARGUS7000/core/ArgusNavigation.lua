-- DCS-adapted first slice, not undocumented Trimble firmware. No DCS calls here.
local M = {WAYPOINT_SLOTS=64,FACILITY_SLOTS=48,LINE_SLOTS=128,
    CAPTURE_SECONDS=5,CAPTURE_MIN=50,CAPTURE_MAX=300,MIN_SEQUENCE_LEG=20}
function M.new(N,route,facilities)
    local s={mode=1,range=2,source='GPS',route=route or {},facilities=facilities or {},active=route and #route>1 and 2 or 1,
        menu=false,info=false,infoPage=1,selected=nil,arrCenter=nil,autoSequence=true,timeMode='ETA',timeScope='NEXT',radioOverlay=true,
        sequenceStatus='SAMPLING',sequenceHoldUntil=0,
        autoRange=false,pressed={},auxTaps=0,now=0,lastSelect=-100,selectionIndex=0}
    local scales={2,5,10,15,20,30,40,60,120,240}
    function s:resetInputs() self.pressed={};self.auxTaps=0 end
    function s:resetSequence(status) self.sequenceSample=nil;self.sequenceStatus=status or 'SAMPLING' end
    function s:waypoint(delta)
        if #self.route>0 then self.active=math.max(1,math.min(#self.route,self.active+delta)) end
        self.arrCenter=nil
        -- Give deliberate manual selection time to take effect even in AUTO.
        self.sequenceHoldUntil=self.now+5;self:resetSequence('MANUAL HOLD')
    end
    function s:selection(direction)
        local list=self.visibleFacilities or {}
        if #list==0 then self.selected=nil;self.message='NO FACILITIES ON SCREEN';self.messageUntil=self.now+3;return end
        if self.now-self.lastSelect>10 then self.selectionIndex=0 end
        local slots=#list+math.floor((#list-1)/5)+1
        self.selectionIndex=(self.selectionIndex+direction)%slots
        local index=self.selectionIndex-math.floor(self.selectionIndex/6)
        self.selected=self.selectionIndex%6~=0 and list[index] and list[index].facility or nil
        self.lastSelect=self.now;self.infoPage=1
    end
    function s:scale(direction,held)
        if self.mode==3 then self.mode=0;self.range=40;return end
        local max=self.mode==1 and 240 or 40
        if self.autoRange then self.autoRange=false;self.range=direction>0 and 2 or max;return end
        local index=1;for i,v in ipairs(scales) do if v<=self.range then index=i end end
        index=index+direction
        if direction>0 and (not scales[index] or scales[index]>max) then
            if self.mode==0 and not held then self.mode=3
            elseif self.mode==1 and not held then self.autoRange=true
            else self.range=2 end
        elseif index<1 then
            if self.mode==2 and not held then self.autoRange=true else self.range=max end
        else self.range=math.min(max,scales[index]) end
    end
    function s:tap(button)
        if self.menu then
            if button=='DEP' then self:waypoint(-1)
            elseif button=='ENR' then self:waypoint(1)
            elseif button=='ARR' then self.source=self.source=='GPS' and 'TACAN' or 'GPS'
            elseif button=='AUX' then self.menu=false end
            return
        end
        if self.info then
            if button=='ENR' or button=='INFO' then self.infoPage=self.infoPage%3+1;return end
            if button=='ARR' and self.selected and self.infoPage==3 then
                self.arrCenter=self.selected;self.mode=2;self.info=false;self.autoRange=false;self.range=5;return
            end
            if button=='SEL' then self:selection(1);return end
            self.info=false
        end
        if button=='SEL' then self:selection(1)
        elseif button=='INFO' then self.info=true;self.infoPage=1
        elseif button=='EMER' then self.message='EMER NOT IMPLEMENTED';self.messageUntil=self.now+3
        elseif button=='AUX' then
            self.auxTaps=self.now-(self.lastAux or -100)<1 and self.auxTaps+1 or 1
            self.lastAux=self.now
            if self.auxTaps>=3 then self.menu=true;self.auxTaps=0 end
        else
            self.auxTaps=0
            local target=({DEP=0,ENR=1,ARR=2})[button]
            if target then
                if self.mode~=target then self.mode=target;self.autoRange=false;self.range=math.min(self.range,target==1 and 240 or 40)
                else self:scale(target==2 and -1 or 1) end
                if target~=2 then self.arrCenter=nil end
            end
        end
    end
    function s:button(button,value)
        if value>0.5 then
            if self.pressed[button] then return end
            local p={time=self.now,nextRepeat=self.now+.5};self.pressed[button]=p
            local aux=self.pressed.AUX
            if aux and button~='AUX' then
                aux.used=true;p.used=true;self.auxTaps=0
                if self.menu then
                    if button=='DEP' then self.timeMode=self.timeMode=='ETA' and 'ETE' or 'ETA'
                    elseif button=='ENR' then self.radioOverlay=not self.radioOverlay
                    elseif button=='ARR' then self.timeScope=self.timeScope=='NEXT' and 'ROUTE' or 'NEXT' end
                elseif button=='DEP' then self:selection(1)
                elseif button=='ENR' then
                    if self.info then self.infoPage=self.infoPage%3+1 else self.info=true;self.infoPage=1 end
                end
            end
        else
            local p=self.pressed[button];self.pressed[button]=nil
            if p and not p.used then self:tap(button) end
        end
    end
    function s:tick(dt,powered)
        self.now=self.now+dt
        if not powered then self:resetInputs();self:resetSequence('POWER OFF');self.menu=false;self.info=false;return end
        local aux=self.pressed.AUX
        if aux and not aux.used and self.now-aux.time>=3 then aux.used=true;self.menu=not self.menu;self.info=false end
        if aux then
            local arr=self.pressed.ARR
            if arr and arr.used and not arr.held and not self.menu and self.now-arr.time>=1 then
                arr.held=true;self:tap('EMER')
            end
            local enr=self.pressed.ENR
            if enr and enr.used and self.now-enr.time>=1 then self.info=false end
            return
        end
        if self.menu then
            local arr=self.pressed.ARR
            if arr and not arr.used and self.now-arr.time>=1 then
                arr.used=true;self.autoSequence=not self.autoSequence;self:resetSequence()
            end
            return
        end
        if self.info then return end
        for button,p in pairs(self.pressed) do
            local mode=({DEP=0,ENR=1,ARR=2})[button]
            if mode==self.mode and self.now>=p.nextRepeat then
                self:scale(mode==2 and 1 or -1,true);p.used=true;p.nextRepeat=self.now+.25
            end
        end
    end
    function s:routeGuidance(own)
        local g={valid=false,source='GPS ROUTE',reason='NO ROUTE'}
        local dest=self.route[self.active]
        if not own.valid then g.reason='GPS OFF';return g end
        if not dest then return g end
        if not N.finite(own.x) or not N.finite(own.z) then g.reason='POSITION INVALID';return g end
        local previous=own;local metres=0
        for i=self.active,#self.route do
            local p=self.route[i]
            if not N.finite(p.x) or not N.finite(p.z) or (i>self.active and p.breakBefore) then
                g.reason='ROUTE DATA GAP';return g
            end
            local length=N.vector(previous,p)
            if not N.finite(length) then g.reason='ROUTE DATA GAP';return g end
            metres=metres+length;previous=p
        end
        g.valid=true;g.distance=metres/N.NM;g.label=previous.label;g.reason=nil
        return g
    end
    function s:updateSequence(own,clock)
        -- Run once BEFORE guidance/frame/time publication, never from guidance().
        -- GPS and TACAN selections remain independent; radio navigation pauses
        -- automatic GPS retasking. Menus/INFO and invalid/stale samples also pause.
        local function pause(why)self:resetSequence(why);self.sequenceRadius=nil;return false end
        if not self.autoSequence then return pause('MANUAL') end
        if self.source~='GPS' then return pause('TCAN PAUSE') end
        if self.menu or self.info then return pause('MENU PAUSE') end
        if not own.valid or not N.finite(own.x) or not N.finite(own.z) then return pause('GPS INVALID') end
        if not N.finite(own.speed) or own.speed<2.5 or not N.finite(own.track) then return pause('NO MOTION') end
        if clock~=nil and (not N.finite(clock) or clock<0) then return pause('CLOCK INVALID') end
        local dest,nextPoint=self.route[self.active],self.route[self.active+1]
        if not dest then return pause('NO ROUTE') end
        if not nextPoint then return pause('FINAL WPT') end
        if dest.breakBefore or nextPoint.breakBefore then return pause('ROUTE GAP') end
        if self.now<self.sequenceHoldUntil then return pause('MANUAL HOLD') end
        local radius=N.clamp(own.speed*M.CAPTURE_SECONDS,M.CAPTURE_MIN,M.CAPTURE_MAX)
        for _,p in ipairs({nextPoint,self.route[self.active-1]}) do
            local length=N.vector(dest,p)
            if length<M.MIN_SEQUENCE_LEG then return pause('SHORT LEG') end
            radius=math.min(radius,length*.25)
        end
        self.sequenceRadius=radius
        local distance=N.vector(own,dest)
        local time=N.finite(clock) and clock or self.now
        local last=self.sequenceSample
        self.sequenceSample={active=self.active,time=time,distance=distance,speed=own.speed,track=own.track,
            point={x=own.x,z=own.z,lat=own.lat,lon=own.lon}}
        if not last or last.active~=self.active then self.sequenceStatus='SAMPLING';return false end
        local dt=time-last.time;local step=N.vector(last.point,own)
        if dt<=0 or dt>2 or step>math.max(50,math.max(last.speed,own.speed)*dt*3) then
            self.sequenceStatus='RESYNC';return false
        end
        self.sequenceStatus='TRACKING'
        local _,bearing=N.vector(last.point,dest)
        local approached=math.cos(N.signed(last.track-bearing))>.1 and step>.05
        local captured=approached and distance<=radius and distance<last.distance-.01
        if approached and not captured then
            -- Closest point on the observed flight segment catches a fly-by or
            -- overshoot between updates, but not a distant abeam/leg-plane crossing.
            local cross,along,length=N.leg(last.point,own,dest)
            captured=cross and along>=0 and along<=length and math.abs(cross)<=radius
        end
        if not captured then return false end
        self.active=self.active+1;self:resetSequence('ADVANCED')
        self.message='AUTO WPT '..self.active..'/'..#self.route;self.messageUntil=self.now+3
        return true -- exactly one advance; final waypoint never wraps to departure
    end
    function s:guidance(own,tacan)
        local result={source=self.source,valid=false}
        if self.source=='TACAN' then
            if tacan and N.finite(tacan.range) and tacan.range>=0 and N.finite(tacan.bearing) and tacan.bearing>=0 then
                result.valid=true;result.distance=tacan.range;result.bearing=tacan.bearing%360;result.label=tacan.ident or 'TCN'
                result.ete=tacan.ttg -- legacy receiver TTG, not GPS ETE
            end
            return result
        end
        local dest=self.route[self.active]
        if not own.valid or not dest then return result end
        local distance,bearing=N.vector(own,dest)
        result.valid=true;result.distance=distance/N.NM;result.label=dest.label
        if N.finite(own.magOffset) then result.bearing=math.deg(N.wrap(bearing+own.magOffset)) end
        if own.speed and own.speed>=2.5 then result.ete=distance/own.speed end
        local previous=self.route[self.active-1]
        if previous and not dest.breakBefore then
            local cross,along,length,course=N.leg(previous,dest,own)
            if cross then
                result.cross=cross/N.NM;result.course=course;result.along=along;result.length=length
                if own.track then result.error=math.deg(N.signed(course-own.track)) end
            end
        end
        return result
    end
    function s:frame(own,tacan,aspect)
        self.visibleFacilities={}
        local f={waypoints={},facilities={},lines={},map=false,ownX=0,ownY=0,ownAngle=0,range=self.range,limited=false}
        local h=aspect or 2;local box={-.96,.96,-.72*h,.72*h};f.box=box
        if not own.valid then return f end
        local center=own;local orientation=own.heading or own.track
        local originY=self.mode==1 and -.42*h or 0
        local dest=self.source=='GPS' and self.route[self.active] or nil
        if self.source=='TACAN' then
            for _,v in ipairs(self.facilities) do if (v.kind=='T' or v.kind=='V') and tacan and v.label==tacan.ident then dest=v;break end end
        end
        local planView=self.info and self.infoPage==3 and self.selected
        if planView then center=self.selected;orientation=0;originY=0
        elseif self.mode==2 then center=self.arrCenter or dest;if not center or not own.magOffset then return f end;orientation=-own.magOffset end
        if not orientation then return f end
        local range=self.range
        if planView then
            range=.25
            for _,rw in ipairs(self.selected.runways or {}) do
                for _,edge in ipairs({rw.a,rw.b}) do local d=N.vector(center,edge);range=math.max(range,d/N.NM/.70) end
            end
        elseif self.mode==3 then
            orientation=own.magOffset and -own.magOffset or 0;originY=0;range=2
            for _,p in ipairs(self.route) do local d=N.vector(own,p);range=math.max(range,d/N.NM/.65) end
            if range>720 then f.outOfRange=true end;range=math.min(range,720)
        elseif self.autoRange and dest then
            local d=N.vector(own,dest);range=N.clamp(d/N.NM/.65,2,self.mode==1 and 240 or 40)
        end
        f.range=range;f.map=true;f.orientation=orientation
        local scale=range*N.NM*(self.mode==1 and not planView and .74 or 1)
        local function project(p)return N.project(center,p,orientation,scale,originY) end
        local function line(a,b,kind)
            if #f.lines>=M.LINE_SLOTS then f.limited=true;return end
            local ax,ay=project(a);local bx,by=project(b)
            local x1,y1,x2,y2=N.clip(ax,ay,bx,by,box)
            if x1 then f.lines[#f.lines+1]={x1=x1,y1=y1,x2=x2,y2=y2,kind=kind} end
        end
        f.ownX,f.ownY=project(own)
        if own.heading then f.ownAngle=-N.signed(own.heading-orientation) end
        f.ownVisible=N.inside(f.ownX,f.ownY,box)
        if not f.ownVisible then
            f.ownArrow=true
            local x,y=f.ownX,f.ownY;local factor=math.min(.90/math.max(math.abs(x),1e-9),(.66*h)/math.max(math.abs(y),1e-9))
            f.ownX,f.ownY=x*factor,y*factor;f.ownAngle=-math.atan2(x,y)
        end
        if planView then
            f.ownVisible=false;f.ownArrow=false
            for _,rw in ipairs(self.selected.runways or {}) do line(rw.a,rw.b,'runway') end
            return f
        end
        local occupied={}
        local function label(x,y,value,forced)
            -- Presentation footprint for the enlarged, taller CRT map lettering.
            local r={x+.035,x+.035+math.min(#value,48)*.065,y-.035,y+.105}
            if not forced then
                for _,b in ipairs(occupied) do if r[1]<b[2] and r[2]>b[1] and r[3]<b[4] and r[4]>b[3] then return false end end
            end
            occupied[#occupied+1]=r;return true
        end
        if #self.route>0 then
            -- Active waypoint gets first claim on the fixed symbol pool.
            local order={self.active};for i=1,#self.route do if i~=self.active then order[#order+1]=i end end
            for _,i in ipairs(order) do
                local p=self.route[i];local x,y=project(p)
                if N.inside(x,y,box) then
                    if #f.waypoints<M.WAYPOINT_SLOTS then f.waypoints[#f.waypoints+1]={x=x,y=y,label=p.label,active=i==self.active,showLabel=label(x,y,p.label,i==self.active)}
                    else f.limited=true end
                end
            end
            if self.active>1 and self.route[self.active] and not self.route[self.active].breakBefore then line(self.route[self.active-1],self.route[self.active],'route') end
            for i=2,#self.route do if i~=self.active and not self.route[i].breakBefore then line(self.route[i-1],self.route[i],'route') end end
        end
        local candidates={}
        if self.mode~=3 then
            for _,p in ipairs(self.facilities) do
                local x,y=project(p)
                if N.inside(x,y,box) then local d=N.vector(own,p);candidates[#candidates+1]={facility=p,x=x,y=y,distance=d} end
            end
        end
        table.sort(candidates,function(a,b)
            local av,bv=a.facility.kind=='V',b.facility.kind=='V'
            if av~=bv then return av end
            if a.distance~=b.distance then return a.distance<b.distance end
            return a.facility.id<b.facility.id
        end)
        self.visibleFacilities=candidates
        -- Draw selected facility first, then nearest candidates, while SEL order
        -- retains VOR-first ordering. Data catalogue is never truncated to pool size.
        local draw={};for _,c in ipairs(candidates) do draw[#draw+1]=c end
        table.sort(draw,function(a,b)
            if (a.facility==self.selected)~=(b.facility==self.selected) then return a.facility==self.selected end
            if a.distance~=b.distance then return a.distance<b.distance end
            return a.facility.id<b.facility.id
        end)
        for _,c in ipairs(draw) do
            if #f.facilities>=M.FACILITY_SLOTS then f.limited=true;break end
            local p=c.facility;f.facilities[#f.facilities+1]={x=c.x,y=c.y,label=p.label..'-'..p.kind,kind=p.kind,selected=p==self.selected,
                tuned=tacan and tacan.range and tacan.range>=0 and (p.kind=='T' or p.kind=='V') and p.label==tacan.ident,
                showLabel=label(c.x,c.y,p.label..'-'..p.kind,p==self.selected)}
            for _,rw in ipairs(p.runways or {}) do line(rw.a,rw.b,'runway') end
        end
        return f
    end
    return s
end
return M
