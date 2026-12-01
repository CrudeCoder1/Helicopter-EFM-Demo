-- Original DCS-adapted Trimble Navigator family profile, NOT 3100 firmware.
-- Hosted beside ARGUS navigation: one committed route and one sequencer.
-- No DCS globals, disk I/O, external dependencies or radio tuning.
local M={MAX_USERS=100,MAX_PLANS=20,MAX_POINTS=64,COLUMNS=20}
local alphabet=' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
local function copy(p)local q={};for k,v in pairs(p or {})do q[k]=v end;return q end
local function routeCopy(route)local r={};for i,p in ipairs(route or {})do r[i]=copy(p)end;return r end
local function wrap(i,n)return n>0 and ((i-1)%n+1) or 1 end
local function trim(s)return s:match('^%s*(.-)%s*$')end
function M.new(N,nav,adapter)
    local s={nav=nav,mode='NAV',page=1,index=1,category=4,planIndex=1,operation=1,leg=1,clipboardRevision=0,
        users={},plans={},now=0,powered=false,pressed={},revision=0}
    local categories={'APT','VOR','NDB','USER','ROUTE'}
    local operations={'REVIEW','EDIT','REVERSE','ERASE'}
    function s:message(text)self.notice=text;self.noticeUntil=self.now+3 end
    function s:cancel()
        self.clipboardRevision=self.clipboardRevision+1
        self.edit=nil;self.preview=nil;self.confirm=nil;self.draft=nil
    end
    function s:power(on)
        if on~=self.powered then self:cancel();self.pressed={};self.notice=nil;self.mode='NAV';self.page=1;self.powered=on end
    end
    function s:importMission(route)
        -- One-time editable USER snapshots, not a link back into the flown route.
        -- Keep mission order and full source names; never duplicate on power-up.
        if self.missionImported~=nil then return end
        self.missionImported=0;self.missionOmitted=0
        local used,reserved={},{}
        for _,p in ipairs(self.users)do used[p.label]=true end
        for i,p in ipairs(route or {})do
            if i<=M.MAX_USERS and type(p.label)=='string' and #p.label<=5 and p.label:match('^[A-Z0-9]+$')then reserved[p.label]=true end
        end
        for i,p in ipairs(route or {})do
            if #self.users>=M.MAX_USERS or not N.finite(p.x) or not N.finite(p.z) then self.missionOmitted=self.missionOmitted+1
            else
                local id=type(p.label)=='string' and p.label or ''
                if #id>5 or not id:match('^[A-Z0-9]+$') or used[id] then
                    for number=1,M.MAX_USERS*2+1 do
                        local candidate='M'..string.format('%04d',number)
                        if not used[candidate] and not reserved[candidate]then id=candidate;break end
                    end
                end
                local user=copy(p);user.id='user:'..id;user.label=id;user.kind='U';user.breakBefore=nil
                user.name=type(p.name)=='string' and p.name or p.label or ('MISSION '..i)
                user.mission_id=p.id;user.mission_index=i;user.mission_label=p.label
                self.users[#self.users+1]=user;used[id]=true;self.missionImported=self.missionImported+1
            end
        end
    end
    function s:chooseUser(id)
        self.category=4;self.page=1;self.index=1
        if id==false then self.index=#self.users+1
        else for i,p in ipairs(self.users)do if p.id==id then self.index=i;break end end end
        self.userSelection=self.users[self.index] and self.users[self.index].id or false
    end
    function s:list()
        local out={};local cat=categories[self.category]
        if cat=='USER' then for _,p in ipairs(self.users)do out[#out+1]=p end
        elseif cat=='ROUTE' then for _,p in ipairs(self.nav.route)do out[#out+1]=p end
        else
            for _,p in ipairs(self.nav.facilities)do
                if (cat=='APT' and p.kind=='A') or (cat=='VOR' and (p.kind=='V' or p.kind=='T')) or (cat=='NDB' and p.kind=='N') then out[#out+1]=p end
            end
        end
        if self.mode=='APT' then
            if not self.own or not self.own.valid then return {} end
            table.sort(out,function(a,b)local da=N.vector(self.own,a);local db=N.vector(self.own,b);if da~=db then return da<db end;return tostring(a.id)<tostring(b.id)end)
        elseif cat~='USER' then table.sort(out,function(a,b)if a.label~=b.label then return a.label<b.label end;return tostring(a.id)<tostring(b.id)end) end
        return out
    end
    function s:point()
        local list=self:list();return list[self.index]
    end
    function s:plan()return self.planIndex==0 and self.nav.route or self.plans[self.planIndex]end
    function s:commit(route,active)
        if #route>M.MAX_POINTS then self:message('ROUTE FULL');return false end
        for _,p in ipairs(route)do if not N.finite(p.x) or not N.finite(p.z) then self:message('POSITION INVALID');return false end end
        self.nav.route=routeCopy(route);self.nav.active=math.max(1,math.min(#route,active or 1))
        self.nav.arrCenter=nil;self.nav:resetSequence('MANUAL HOLD');self.nav.sequenceHoldUntil=self.nav.now+5
        self.revision=self.revision+1;return true
    end
    function s:activate(plan,leg)
        if not plan or #plan==0 then self:message('EMPTY PLAN');return end
        if self:commit(plan,leg or (#plan>1 and 2 or 1)) then self.mode='NAV';self.preview=nil;self:message('PLAN ACTIVE')end
    end
    function s:direct(point)
        if not point or not self.own or not self.own.valid then self:message('POSITION INVALID');return end
        local from=copy(self.own);from.label='FROM';from.id='direct:from'
        local dest=copy(point);dest.breakBefore=nil
        if self:commit({from,dest},2)then self.mode='NAV';self.preview=nil;self:message('DIRECT ACTIVE')end
    end
    function s:startUser(existing)
        self.clipboardRevision=self.clipboardRevision+1
        local p=existing or (self.own and self.own.valid and self.own) or {}
        local id
        for candidate=1,M.MAX_USERS+1 do
            local name='U'..string.format('%04d',candidate);local found=false
            for _,u in ipairs(self.users)do if u.label==name then found=true;break end end
            if not found then id=name;break end
        end
        self.edit={kind='USER',id=(existing and existing.label or id):sub(1,5),
            cursor=1,stage='NAME',method=existing and N.geo(p) and 2 or 1,lat=p.lat or 0,lon=p.lon or 0,existing=existing}
        self.edit.id=(self.edit.id..'     '):sub(1,5)
        self.edit.latSign=self.edit.lat<0 and -1 or 1;self.edit.lonSign=self.edit.lon<0 and -1 or 1
    end
    function s:saveUser(e)
        local id=trim(e.id)
        if id=='' then self:message('IDENT REQUIRED');return end
        if not id:match('^[A-Z0-9]+$')then self:message('USE LETTERS / DIGITS');return end
        for _,p in ipairs(self.users)do if p~=e.existing and p.label==id then self:message('DUPLICATE IDENT');return end end
        if not e.existing and #self.users>=M.MAX_USERS then self:message('USER MEMORY FULL');return end
        if not N.finite(e.lat) or not N.finite(e.lon) or math.abs(e.lat)>90 or math.abs(e.lon)>180 then self:message('COORDINATE INVALID');return end
        local p=adapter.point(e.lat,e.lon)
        if not p or not N.finite(p.x) or not N.finite(p.z) then self:message('MAP COORD INVALID');return end
        p.id='user:'..id;p.label=id;p.name=id;p.kind='U';p.lat=e.lat;p.lon=e.lon
        -- Plans/active legs are snapshots. Editing a user point never silently retasks them.
        if e.existing then for i,v in ipairs(self.users)do if v==e.existing then self.users[i]=p end end
        else self.users[#self.users+1]=p end
        self.edit=nil;self:chooseUser(p.id);self:message('USER POINT SAVED')
    end
    function s:editEnter()
        self.clipboardRevision=self.clipboardRevision+1
        local e=self.edit
        if e.kind=='IDENT' then
            local query=trim(e.id);local list=self:list();local matches={};local exact={}
            for i,p in ipairs(list)do
                if p.label:sub(1,#query)==query then matches[#matches+1]=i end
                if p.label==query then exact[#exact+1]=i end
            end
            if #exact>0 then matches=exact end
            if #matches==1 then
                self.index=matches[1];self.edit=nil
                if self.category==4 then self.userSelection=list[self.index].id end
            else self:message(#matches==0 and 'IDENT NOT FOUND' or 'IDENT AMBIGUOUS')end
        elseif e.kind=='USER' then
            if e.stage=='NAME' then e.stage='METHOD';e.cursor=1
            elseif e.stage=='METHOD' then
                if e.method==1 then
                    if not self.own or not self.own.valid or not N.geo(self.own) then self:message('POSITION INVALID');return end
                    e.lat,e.lon=self.own.lat,self.own.lon;self:saveUser(e)
                else e.stage='COORD';e.cursor=1 end
            else self:saveUser(e)end
        end
    end
    function s:clipboardToken()
        local e=self.edit
        if not self.powered or not e or not(e.kind=='IDENT'or e.kind=='USER'and(e.stage=='NAME'or e.stage=='COORD'))then return end
        return'TNL:'..self.clipboardRevision
    end
    function s:paste(text,Text)
        local e=self.edit
        if not self:clipboardToken()or not Text then return false end
        local cleaned,err=Text.clean(text)
        if not cleaned then self:message(err);return false end
        if e.kind=='IDENT'or e.stage=='NAME'then
            if not cleaned:match('^[A-Z0-9 ]+$')or #cleaned>6-e.cursor then self:message('IDENT PASTE INVALID');return false end
            -- The same fixed-cell letter selection used by the two front knobs,
            -- advancing one character at a time without pressing ENT.
            for char in cleaned:gmatch('.')do
                e.id=e.id:sub(1,e.cursor-1)..char..e.id:sub(e.cursor+1)
                e.cursor=math.min(5,e.cursor+1)
            end
        else
            local lat,_,hasLat=Text.coordinate(cleaned,'lat');local lon,_,hasLon=Text.coordinate(cleaned,'lon')
            if hasLat and hasLon then
                if lat==nil or lon==nil then self:message('COORD PASTE INVALID');return false end
                e.lat,e.lon=lat,lon
            else
                local axis=e.cursor<=4 and'lat'or'lon';local value,message=Text.coordinate(cleaned,axis)
                if value==nil then self:message(message);return false end
                e[axis]=value
            end
            e.latSign=e.lat<0 and-1 or 1;e.lonSign=e.lon<0 and-1 or 1
        end
        self.clipboardRevision=self.clipboardRevision+1;self:message('PASTED / ENT TO ACCEPT');return true
    end
    function s:turn(which,delta)
        if not self.powered or (delta~=1 and delta~=-1) then return end
        self.clipboardRevision=self.clipboardRevision+1
        self.notice=nil
        if self.preview then self.preview=nil end
        if self.confirm then self.confirm=nil end
        local e=self.edit
        if e then
            if e.kind=='IDENT' or e.stage=='NAME' then
                if which=='OUTER' then e.cursor=wrap(e.cursor+delta,5)
                else local ch=e.id:sub(e.cursor,e.cursor);local at=alphabet:find(ch,1,true) or 1
                    e.id=e.id:sub(1,e.cursor-1)..alphabet:sub(wrap(at+delta,#alphabet),wrap(at+delta,#alphabet))..e.id:sub(e.cursor+1) end
            elseif e.stage=='METHOD' then e.method=wrap(e.method+delta,2)
            elseif e.stage=='COORD' then
                -- Hemisphere, degrees, whole minutes, hundredths. No out-of-range clamp/wrap into a plausible coordinate.
                if which=='OUTER' then e.cursor=wrap(e.cursor+delta,8)
                else
                    local key=e.cursor<=4 and 'lat' or 'lon';local field=(e.cursor-1)%4+1
                    local sign=e[key..'Sign'];local hundredths=math.floor(math.abs(e[key])*6000+.5)
                    local deg=math.floor(hundredths/6000);local minutes=math.floor(hundredths/100)%60;local fraction=hundredths%100
                    if field==1 then sign=-sign;e[key..'Sign']=sign
                    elseif field==2 then deg=(deg+delta)%(key=='lat' and 91 or 181)
                    elseif field==3 then minutes=(minutes+delta)%60
                    else fraction=(fraction+delta)%100 end
                    e[key]=sign*(deg+minutes/60+fraction/6000)
                end
            end
            return
        end
        if self.draft then
            if self.draft.selecting then
                if which=='OUTER' then self.category=wrap(self.category+delta,#categories);self.index=1
                else self.index=wrap(self.index+delta,#self:list())end
            elseif which=='OUTER' then self.leg=math.max(1,math.min(#self.draft.route+1,self.leg+delta))
            else self.operation=wrap(self.operation+delta,3)end
        elseif self.mode=='WPT' or self.mode=='APT' then
            if which=='INNER' then
                self.index=wrap(self.index+delta,#self:list()+(self.mode=='WPT' and self.category==4 and 1 or 0))
                if self.mode=='WPT' and self.category==4 then
                    local selected=self.users[self.index]
                    if selected then self.userSelection=selected.id elseif #self.users==0 then self.userSelection=false end
                end
            else self.page=wrap(self.page+delta,self.category==4 and 5 or 4)end
        elseif self.mode=='FPL' then
            if which=='INNER' then self.planIndex=(self.planIndex+delta)%(#self.plans+2);self.leg=1
            else self.leg=wrap(self.leg+delta,math.max(1,#(self:plan() or {})));self.operation=1 end
        elseif self.mode=='NAV' or self.mode=='AUX' or self.mode=='CALC' then self.page=wrap(self.page+delta,self.mode=='NAV' and 2 or self.mode=='AUX' and 3 or 2) end
    end
    function s:enter()
        if self.edit then self:editEnter();return end
        if self.draft then
            local d=self.draft
            if d.selecting then
                local p=self:point();if not p then self:message('SELECT A WAYPOINT');return end
                if self.operation==1 and #d.route>=M.MAX_POINTS then self:message('PLAN FULL');return end
                if self.operation==1 then table.insert(d.route,self.leg,copy(p))else d.route[self.leg]=copy(p)end
                d.selecting=false;self.leg=math.min(#d.route+1,self.leg+1);self:message('POINT ACCEPTED')
            elseif self.operation==3 then
                if d.route[self.leg]then self.confirm={kind='DELETE LEG'}else self:message('NO LEG HERE')end
            else
                if self.operation==2 and not d.route[self.leg]then self:message('NO LEG HERE');return end
                d.selecting=true;self.category=5;self.index=1
            end
            return
        end
        if self.mode=='WPT' or self.mode=='APT' then
            local p=self:point()
            if self.category==4 and (not p or self.page==4) then self:startUser(p)
            elseif self.category==4 and self.page==5 then if p then self.confirm={kind='ERASE USER',point=p}end
            else self.edit={kind='IDENT',id='     ',cursor=1}end
        elseif self.mode=='FPL' then
            local plan=self:plan()
            if not plan then
                if #self.plans>=M.MAX_PLANS then self:message('PLAN MEMORY FULL');return end
                self.draft={route={},index=#self.plans+1};self.leg=1;self.operation=1
            else self.confirm={kind='PLAN ACTION'};self.operation=2 end
        elseif self.mode=='CALC' and self.page==1 then self:startUser()
        end
    end
    function s:tap(key)
        if not self.powered then return end
        self.clipboardRevision=self.clipboardRevision+1
        self.notice=nil
        if key=='NAV' then local wasNav=self.mode=='NAV';self:cancel();self.mode='NAV';self.page=wasNav and wrap(self.page+1,2) or 1;return end
        if self.preview and key~='DCT' then self.preview=nil end
        if self.confirm then
            local c=self.confirm
            if c.kind=='DELETE LEG' and key=='FPL' then table.remove(self.draft.route,self.leg);self.leg=math.min(self.leg,#self.draft.route+1)
            elseif c.kind=='ERASE USER' and key=='WPT' then
                for i,p in ipairs(self.users)do if p==c.point then
                    table.remove(self.users,i);local nextPoint=self.users[math.min(i,#self.users)]
                    self:chooseUser(nextPoint and nextPoint.id or false);break
                end end
            elseif c.kind=='PLAN ACTION' then
                if key=='FPL' then self.operation=wrap(self.operation+1,4);return
                elseif key=='ENT' then
                    local plan=self:plan()
                    if self.operation==2 then
                        if #plan>M.MAX_POINTS then self:message('ROUTE TOO LONG TO EDIT');return end
                        if self.planIndex==0 and #self.plans>=M.MAX_PLANS then self:message('PLAN MEMORY FULL');return end
                        self.draft={route=routeCopy(plan),index=self.planIndex==0 and #self.plans+1 or self.planIndex};self.operation=1;self.leg=1
                        if self.planIndex==0 then self:message('COPY ACTIVE TO STORE')end
                    elseif self.operation==3 then
                        local reversed={};for i=#plan,1,-1 do local p=copy(plan[i]);p.breakBefore=i<#plan and plan[i+1].breakBefore or nil;reversed[#reversed+1]=p end
                        if self.planIndex==0 then self:message('EDIT STORED COPY');return end
                        self.plans[self.planIndex]=reversed;self:message('STORED PLAN REVERSED')
                    elseif self.operation==4 then
                        if self.planIndex==0 then self:message('ACTIVE PLAN PROTECTED');return end
                        self.confirm={kind='ERASE PLAN'};return end
                else return end
            elseif c.kind=='ERASE PLAN' and key=='FPL' then table.remove(self.plans,self.planIndex);self.planIndex=1
            else return end
            self.confirm=nil;return
        end
        if key=='ENT' then self:enter();return end
        if self.edit then self:message('ENT ACCEPT NAV ABORT');return end
        if self.draft then
            if key=='FPL' then
                if self.draft.selecting then self:message('ENT ACCEPT NAV ABORT');return end
                if #self.draft.route>M.MAX_POINTS then self:message('PLAN FULL');return end
                self.plans[self.draft.index]=routeCopy(self.draft.route);self.planIndex=self.draft.index
                self.leg=math.max(1,math.min(self.leg,#self.draft.route));self.draft=nil;self.operation=1;self:message('STORED PLAN SAVED')
            elseif key=='WPT' and self.draft.selecting then self.category=wrap(self.category+1,#categories);self.index=1 end
            return
        end
        if key=='DCT' then
            if self.preview then
                local p=self.preview;self.preview=nil
                if p.route then self:activate(p.route,p.leg)else self:direct(p.point)end
            elseif self.mode=='FPL' then
                local plan=self:plan();if plan and #plan>0 then
                    self.preview={route=routeCopy(plan),leg=math.min(#plan,math.max(#plan>1 and 2 or 1,self.leg))}
                else self:message('EMPTY PLAN')end
            else local p=(self.mode=='WPT' or self.mode=='APT') and self:point() or self.nav.route[self.nav.active]
                if p then self.preview={point=copy(p)}else self:message('NO WAYPOINT')end end
            return
        end
        self.preview=nil
        if key=='WPT' then
            if self.mode=='WPT' then self.category=wrap(self.category+1,#categories)else self.category=4 end
            self.mode='WPT'
            if self.category==4 then self:chooseUser(self.userSelection)else self.index=1;self.page=1 end
        elseif key=='APT' then
            self.category=self.mode=='APT' and (self.category==1 and 2 or 1) or 1;self.mode='APT';self.index=1;self.page=1
        elseif key=='FPL' then
            if self.mode=='FPL' then self.planIndex=(self.planIndex+1)%(#self.plans+2)else self.planIndex=0 end
            self.mode='FPL';self.page=1;self.operation=1;self.leg=1
        elseif key=='CALC' or key=='AUX' or key=='MSG' then
            self.page=self.mode==key and wrap(self.page+1,key=='AUX' and 3 or key=='CALC' and 2 or 1) or 1;self.mode=key
        end
    end
    function s:button(key,value)
        if not self.powered then return end
        if value==1 then
            if self.pressed[key]then return end
            self.pressed[key]={time=self.now};self:tap(key)
        else self.pressed[key]=nil end
    end
    function s:tick(dt,own)
        self.now=self.now+dt;self.own=own
        for key,p in pairs(self.pressed)do
            if not p.used and self.now-p.time>=1 and key==self.mode and not self.edit and not self.draft and not self.confirm and not self.preview then
                p.used=true;self.page=1 -- view restore only: never erase data or activate a route
            end
        end
    end
    local function coord(value,lat,sign)
        if not N.finite(value)then return lat and 'LAT UNKNOWN' or 'LON UNKNOWN' end
        local units=math.floor(math.abs(value)*6000+.5);local deg=math.floor(units/6000);local minutes=units%6000/100
        local negative=sign and sign<0 or value<0
        return string.format(lat and '%s%02d %05.2f' or '%s%03d %05.2f',lat and (negative and 'S' or 'N') or (negative and 'W' or 'E'),deg,minutes)
    end
    function s:rows()
        local a,b='TRIMBLE DCS PROFILE',''
        local cursorRow,cursorStart,cursorWidth=nil,nil,nil
        local e=self.edit
        if self.preview then
            local p=self.preview;local dest=p.point or p.route[p.leg]
            a='DIRECT '..(dest and dest.label or '?');b='DCT GO  NAV ABORT'
        elseif self.confirm then
            local k=self.confirm.kind
            a=k=='PLAN ACTION' and 'PLAN '..operations[self.operation] or k
            b=k=='PLAN ACTION' and 'FPL NEXT  ENT OK' or k=='ERASE USER' and 'WPT YES  NAV ABORT' or 'FPL YES  NAV ABORT'
        elseif e then
            if e.kind=='IDENT' or e.stage=='NAME' then
                a=e.kind=='IDENT' and 'FIND IDENT  ENT OK' or 'USER NAME   ENT OK';b='ID '..e.id
                cursorRow,cursorStart,cursorWidth=2,3+e.cursor,1
            elseif e.stage=='METHOD' then a='USER POSITION METHOD';b=e.method==1 and 'PRESENT POS   ENT OK' or 'LAT / LON     ENT OK'
            else a=coord(e.lat,true,e.latSign);b=coord(e.lon,false,e.lonSign)
                cursorRow=e.cursor<=4 and 1 or 2
                local positions=cursorRow==1 and {1,2,5,8} or {1,2,6,9}
                cursorStart=positions[(e.cursor-1)%4+1];cursorWidth=({1,cursorRow==1 and 2 or 3,2,2})[(e.cursor-1)%4+1]
            end
        elseif self.draft then
            if self.draft.selecting then local p=self:point();a='ADD '..categories[self.category]..' '..(p and p.label or 'EMPTY');b='INNER SEL ENT ACCEPT'
            else a=string.format('EDIT P%02d LEG %02d/%02d',self.draft.index,self.leg,#self.draft.route)
                b=({'INSERT','REPLACE','DELETE'})[self.operation]..' ENT  FPL SAVE' end
        elseif self.mode=='NAV' then
            local dest=self.nav.route[self.nav.active];local g={valid=false}
            if dest and self.own and self.own.valid then
                local distance,bearing=N.vector(self.own,dest);g.valid=true;g.distance=distance/N.NM
                if N.finite(self.own.magOffset) then g.bearing=math.deg(N.wrap(bearing+self.own.magOffset))end
            end
            a=dest and ('NAV '..dest.label..' '..self.nav.active..'/'..#self.nav.route) or 'NAV NO ACTIVE POINT'
            if not self.own or not self.own.valid then b='GPS POSITION INVALID'
            elseif self.page==1 then b=g.valid and string.format('%s / %.1fNM',g.bearing and string.format('%03d',math.floor(g.bearing+.5)%360) or '---',g.distance) or 'NO GUIDANCE'
            else b=string.format('GS %03dKT %s',math.floor((self.own.speed or 0)*1.94384449+.5),self.nav.autoSequence and 'AUTO' or 'MAN')end
        elseif self.mode=='WPT' or self.mode=='APT' then
            local p=self:point();a=self.mode..' '..categories[self.category]..' '..(p and p.label or (self.category==4 and 'ADD NEW' or 'EMPTY'))
            if self.page==1 then
                if self.mode=='APT' and p then
                    local d,brg=N.vector(self.own,p);local mag=N.finite(self.own.magOffset)
                    b=string.format('%03d%s / %.1fNM',math.floor(math.deg(N.wrap(brg+(mag and self.own.magOffset or 0)))+.5)%360,mag and 'M' or 'T',d/N.NM)
                else b=p and p.name or (self.category==4 and 'ENT CREATE USER' or 'NO WAYPOINT DATA')end
            elseif self.page==2 then b=p and coord(p.lat,true) or 'NO POSITION'
            elseif self.page==3 then b=p and coord(p.lon,false) or 'NO POSITION'
            elseif self.page==4 then b=self.category==4 and 'ENT EDIT USER' or p and p.frequency and string.format('FREQ %.3f MHZ',p.frequency/1e6) or 'FREQ UNAVAILABLE'
            else b='ENT ERASE USER'end
        elseif self.mode=='FPL' then
            local p=self:plan();a=p and string.format(self.planIndex==0 and 'ACTIVE LEG %02d/%02d' or 'FPL '..string.format('%02d',self.planIndex)..' LEG %02d/%02d',self.leg,#p) or 'FPL ADD NEW PLAN'
            b=p and ((p[self.leg] and p[self.leg].label or 'EMPTY')..' ENT EDIT DCT GO') or 'ENT TO CREATE'
        elseif self.mode=='CALC' then a=self.page==1 and 'SAVE PRESENT POS' or 'OTHER CALCULATIONS';b=self.page==1 and 'ENT NAME / POSITION' or 'NOT IMPLEMENTED'
        elseif self.mode=='AUX' then
            a=({'DCS FAMILY PROFILE','DATABASE DCS TERRAIN','GPS POSITION'})[self.page]
            b=self.page==1 and 'NOT 3100 FIRMWARE' or self.page==2 and string.format('%d FAC %d USER',#self.nav.facilities,#self.users) or (self.own and self.own.valid and 'VALID / SIMULATED' or 'INVALID')
        elseif self.mode=='MSG' then
            if (self.missionOmitted or 0)>0 then a='MISSION USER IMPORT';b=string.format('%d IN %d OMITTED',self.missionImported,self.missionOmitted)
            else a='DCS PROFILE LIMITS';b='NO APPR LORAN RAIM' end
        end
        if self.notice and self.now<(self.noticeUntil or 0)then b=self.notice;cursorRow=nil end
        a,b=a:sub(1,M.COLUMNS),b:sub(1,M.COLUMNS)
        if cursorRow and math.floor(self.now*2)%2==1 then
            local line=cursorRow==1 and a or b
            line=line:sub(1,cursorStart-1)..string.rep(' ',cursorWidth)..line:sub(cursorStart+cursorWidth)
            if cursorRow==1 then a=line else b=line end
        end
        return a,b
    end
    return s
end
return M
