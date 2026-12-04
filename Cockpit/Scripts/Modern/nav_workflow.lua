-- Kiowa-inspired page/field workflows adapted to our existing bezel layout.
-- Shared database/scratchpad; per-head pages and uncommitted forms.
return function(Entry,Coordinates,Text)
    local M={}
    local fields={'label','lat','lon','elevationFt'}
    local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
    function M.new(state,scratch)
        local ui={state=state,scratch=assert(scratch),heads={},active={false,false},flt={false,false}}
        for i=1,2 do ui.heads[i]={page='HSD',range=3,headUp=false,declutter=false,browse=1,notice='',hover=false,coordinateMode='LL'}end
        -- Shared candidate, pinned by object identity, never by a shifting row.
        -- A candidate is NOT the live sensor SPI or an outstanding slave request.
        local targetFields={'label','x','z','elevationFt'}
        function ui:target()
            local point=self.targetPoint
            if not point then return end
            local index
            for i,p in ipairs(state.route)do if p==point then index=i;break end end
            local unchanged=index~=nil
            for _,k in ipairs(targetFields)do
                if point[k]~=self.targetValues[k]then unchanged=false end
            end
            if unchanged then return point,index end
            self.targetPoint=nil;self.targetValues=nil
            for _,h in ipairs(self.heads)do h.notice='TARGET CHANGED / SET TGT AGAIN'end
        end
        function ui:setTarget(side,index)
            local h=self.heads[side];index=index or h.browse;local point=state.route[index]
            if not point then h.notice='NO POINT TO SELECT';return end
            self.targetPoint=point;self.targetValues={}
            for _,k in ipairs(targetFields)do self.targetValues[k]=point[k]end
            h.notice=string.format('TGT %03d SET / TGP NOT MOVED',index)
        end
        function ui:slaveTarget(side,services)
            local h=self.heads[side];local point=self:target()
            if not point then h.page='LIST';h.notice='SET TGT BEFORE SLAVE';return end
            if services and services.slave then
                local ok,message=services.slave(point,side);h.notice=message
            else h.notice='TARGET UNAVAILABLE'end
        end
        function ui:availability(side,power,page)
            local active=power and page==1
            if not power then self.heads[side].hover=false end
            self.flt[side]=power and page==2
            if self.active[side]and not active then
                local h=self.heads[side]
                if h.form or h.confirm then h.form=nil;h.confirm=nil;h.page='HSD';h.notice='UNSTORED ENTRY CANCELLED'end
            end
            self.active[side]=active
        end
        -- A bottom page key is a HOME action even when the page is already
        -- selected. Only local, uncommitted UI state is abandoned; never reset
        -- the shared route/target/guidance or the head's display preferences.
        function ui:home(side,page)
            local h=self.heads[side]
            h.form=nil;h.confirm=nil;h.page='HSD';h.notice=''
            if page=='FLT'then h.hover=false end
        end
        function ui:field(side,index)
            local h=self.heads[side];local form=h.form
            if not self.active[side]or not form then return end
            local grid=form.mode~='LL'and index==2
            local accepted=scratch:apply(function(raw,deleting)
                if form.mode~='LL'and index==3 then return false,'SELECT THE GRID FIELD / L2'end
                local field=grid and 5 or index
                local value,err,point
                if not deleting then
                    local converted;converted,err=Text.field(field,raw,form.mode,Coordinates)
                    if not converted then return false,err end
                    value,err=Entry.validate(field,converted)
                    if value==nil then return false,err end
                    if grid then
                        local parse=Coordinates and(form.mode=='UTM'and Coordinates.parseUTM or Coordinates.parseMGRS)
                        if parse then point,err=parse(value)end
                        if not point then return false,err or'GRID CONVERSION UNAVAILABLE'end
                    end
                end
                if grid then
                    form.values[2]=point and point.lat;form.values[3]=point and point.lon
                    form.gridText=deleting and''or value;form.gridResolution=point and point.resolution
                    form.positionResolution=point and point.resolution;form.positionReference=deleting and nil or value
                    form.positionMode=form.mode;if deleting then form.positionMode=nil end
                else
                    form.values[index]=value
                    if index==2 or index==3 then
                        form.positionResolution=nil;form.positionReference=nil;form.positionMode='LL'
                    end
                end
                form.dirty=true;form.error='';return true
            end)
            if accepted then h.notice=''end -- Field value is the acknowledgement; leave no idle entry hint.
            return accepted
        end
        function ui:formatGrid(side)
            local h=self.heads[side];local form=h.form;if not form then return end
            form.gridText='';form.gridResolution=nil
            if form.mode=='MGRS'and form.positionReference and form.positionMode=='MGRS'then
                form.gridText=form.positionReference;form.gridResolution=form.positionResolution;return
            end
            if form.mode~='LL'and Coordinates and form.values[2]~=nil and form.values[3]~=nil then
                local fn=form.mode=='UTM'and Coordinates.formatUTM or Coordinates.formatMGRS
                local text,err=fn(form.values[2],form.values[3]);form.gridText=text or''
                form.error=err or''
                if form.mode=='MGRS'and text then form.gridResolution=1 end
            end
        end
        function ui:newPoint(side,point)
            local h=self.heads[side]
            h.form={values=point and{point.label,point.lat,point.lon,point.elevationFt}or{},
                original=point,target=point and point.target==true or false,dirty=false,error='',mode=h.coordinateMode,
                positionResolution=point and point.coordinateResolution,positionReference=point and point.coordinateReference,
                positionMode=point and point.coordinateMode}
            self:formatGrid(side)
            h.page='FORM';h.notice=''
        end
        function ui:key(key)
            return scratch:key(key)
        end
        function ui:discardOrBack(side,destination)
            local h=self.heads[side]
            if h.form and h.form.dirty then
                h.confirm={kind='DISCARD',destination=destination,previous='FORM'};h.page='CONFIRM'
            else h.form=nil;h.page=destination end
        end
        function ui:store(side,convert)
            local h=self.heads[side];local form=h.form;if not form then return end
            if scratch.text~=''or scratch.fault then
                form.error='TRANSFER OR CLR SCRATCHPAD FIRST';return
            end
            local validated={}
            for i=1,4 do
                local value,err=Entry.validate(i,form.values[i]==nil and''or form.values[i])
                if value==nil then form.error=Entry.fields[i].name..': '..err;return end
                validated[i]=value
            end
            local index
            if form.original then
                for i,p in ipairs(state.route)do if p==form.original then index=i;break end end
                if not index then form.error='POINT CHANGED / REOPEN';return end
            elseif #state.route>=128 then form.error='WAYPOINT DATABASE FULL';return end
            local ok,x,z=pcall(convert,validated[2],validated[3])
            if not ok or not(finite(x)and finite(z))or math.abs(x)>1e8 or math.abs(z)>1e8 then
                form.error='COORD CONVERSION UNAVAILABLE';return
            end
            local point={label=validated[1],lat=validated[2],lon=validated[3],elevationFt=validated[4],
                x=x,z=z,user=true,breakBefore=true,id=form.original and form.original.id or state:allocateId()}
            point.coordinateResolution=form.positionResolution;point.coordinateReference=form.positionReference;point.coordinateMode=form.positionMode
            if form.original then
                point.breakBefore=form.original.breakBefore;point.routePoint=form.original.routePoint
                point.kind=form.original.kind=='MISSION'and'MISSION'or nil
            end
            if form.target then point.target=true;point.source=form.original and'USER EDITED TARGET'or'USER TARGET'end
            -- Store is explicit and atomic. NEW does NOT silently change active guidance.
            index=index or #state.route+1;state.route[index]=point
            self:target() -- Editing a selected candidate requires explicit re-selection.
            if form.original then state.previous=nil end
            if state.selected==0 then state.status='SELECT DIRECT DESTINATION'end
            h.form=nil;h.page='LIST';h.browse=index;h.notice=string.format('WPT %03d STORED',index)
        end
        function ui:button(side,key,convert,describe,services)
            local h=self.heads[side]
            if key=='VSD'then if self.flt[side]then h.hover=not h.hover end;return end
            if not self.active[side]then return end
            if key=='R6'and h.page~='HSD'then key='BACK'end
            local recipient=h.page=='FORM'and key:match('^L[1-4]$')
            if not recipient then scratch:cancelDelete()end
            if h.page=='FORM'then
                if key=='L5'then
                    h.form.target=not h.form.target;h.form.dirty=true
                    h.notice=h.form.target and'TGP LIST: ON / NOT STORED'or'TGP LIST: OFF / NOT STORED'
                    return
                end
                if key=='R4'then
                    h.coordinateMode=h.form.mode=='LL'and'UTM'or h.form.mode=='UTM'and'MGRS'or'LL'
                    h.form.mode=h.coordinateMode;self:formatGrid(side);return
                end
                local field=tonumber(key:match('^L([1-4])$'))
                if field then self:field(side,field);return end
                if key=='R5'then self:store(side,convert);return end
                if key=='BACK'or key=='R2'or key=='SETUP'then self:discardOrBack(side,key=='SETUP'and'SETUP'or'LIST');return end
                return
            end
            if h.page=='CONFIRM'then
                local c=h.confirm
                if key=='R5'and c then
                    if c.kind=='DISCARD'then h.form=nil;h.page=c.destination
                    elseif c.kind=='DELETE'then
                        local index
                        for i,p in ipairs(state.route)do if p==c.point then index=i;break end end
                        if index then
                            if state.deletePoint then
                                state:deletePoint(c.point)
                            else
                            table.remove(state.route,index)
                            state.previous=nil
                            if state.route[index]then state.route[index].breakBefore=true end
                            if state.selected==index then state.selected=0;state.status='SELECT DIRECT DESTINATION'
                             elseif state.selected>index then state.selected=state.selected-1 end
                            end
                            self:target()
                            h.browse=math.max(1,math.min(index,#state.route));h.notice='WAYPOINT DELETED'
                        else h.notice='POINT CHANGED / DELETE CANCELLED'end
                        h.page='LIST'
                    end
                    h.confirm=nil
                elseif key=='BACK'or key=='L5'then h.page=c and c.previous or'HSD';h.confirm=nil end
                return
            end
            if key=='SETUP'then h.page='SETUP';return
            elseif key=='INIT'then h.page='INIT';return
            elseif key=='BACK'then h.page='HSD';return end
            if h.page=='HSD'then
                if key=='L1'then h.page='LIST';h.browse=math.max(1,state.selected)
                elseif key=='L2'then state:manualSelect(state.selected-1)
                elseif key=='L3'then state:manualSelect(state.selected+1)
                elseif key=='L4'then h.range=math.max(1,h.range-1)
                elseif key=='L5'then h.range=math.min(6,h.range+1)
                elseif key=='R1'then h.page='SETUP'
                elseif key=='R2'then h.declutter=not h.declutter
                elseif key=='R3'then h.headUp=not h.headUp
                elseif key=='R4'then state:toggleAuto()
                elseif key=='R5'then state:resume()
                elseif key=='R6'then
                    self:slaveTarget(side,services)
                end
            elseif h.page=='SETUP'then
                if key=='L1'then self:newPoint(side)
                elseif key=='L2'then h.page='LIST';h.browse=math.max(1,state.selected)
                elseif key=='L3'then
                    if services and services.store then
                        local index,message=services.store();h.notice=message
                        if index then h.page='LIST';h.browse=index end
                    else h.notice='TARGET UNAVAILABLE'end
                elseif key=='R5'then h.page='HSD'end
            elseif h.page=='LIST'then
                local count=#state.route
                h.browse=math.max(1,math.min(count,h.browse))
                if key=='L1'then h.browse=math.max(1,h.browse-8)
                elseif key=='L2'then h.browse=math.max(1,h.browse-1)
                elseif key=='L3'then h.browse=math.max(1,math.min(count,h.browse+1))
                elseif key=='L4'then h.browse=math.max(1,math.min(count,h.browse+8))
                elseif key=='L5'then self:setTarget(side)
                elseif key=='R1'then self:newPoint(side)
                elseif key=='R2'and state.route[h.browse]then
                    state:directTo(h.browse);h.page='HSD';h.notice='DIRECT TO SELECTED POINT'
                elseif key=='R3'and state.route[h.browse]then
                    local p=state.route[h.browse];local info=describe and describe(p)or{}
                    if info then p.lat=p.lat or info.lat;p.lon=p.lon or info.lon end
                    self:newPoint(side,p)
                elseif key=='R4'and state.route[h.browse]then
                    h.confirm={kind='DELETE',point=state.route[h.browse],previous='LIST'};h.page='CONFIRM'
                elseif key=='R5'then self:slaveTarget(side,services)end
            end
        end
        function ui:frame(side)
            local target,targetIndex=self:target()
            local h=self.heads[side]
            local f={PAGE=h.page,TITLE=({HSD='HSD / NAVIGATION',SETUP='NAV SETUP',LIST='WAYPOINT LIST',
                FORM=h.form and h.form.original and'EDIT WAYPOINT'or'NEW WAYPOINT',CONFIRM='CONFIRM',INIT='INITIAL / STATUS'})[h.page],
                ENTRY='',PROMPT='',ERROR='',ENTRY_ACTIVE=0,NOTICE=h.notice,
                BUSY=0,CONFIRM='',DETAIL='',HOVER=h.hover and 1 or 0,
                TARGET_INDEX=targetIndex or 0,TARGET_NAME=target and string.format('TGT %03d %s',targetIndex,target.label)or'TGT --- / NONE SELECTED'}
            f.PAGE_ID=({HSD=0,SETUP=1,LIST=2,FORM=3,CONFIRM=4,INIT=5})[h.page]
            for _,k in ipairs({'L1','L2','L3','L4','L5','R1','R2','R3','R4','R5','R6'})do f[k]=''end
            if h.page=='HSD'then
                f.L1='WPT LIST';f.L2='PREV WPT';f.L3='NEXT WPT';f.L4='RNG -';f.L5='RNG +'
                f.R1='NAV SETUP';f.R2=h.declutter and'ALL LEGS'or'DCLTR';f.R3=h.headUp and'GRID UP'or'HDG UP'
                f.R4=state.auto and'MAN SEQ'or'AUTO SEQ';f.R5=state.direct and'RESUME FPL'or''
                f.R6=target and string.format('TGT %03d\nSLAVE TGP',targetIndex)or'TGT LIST'
            elseif h.page=='SETUP'then
                f.L1='NEW WPT';f.L2='WPT LIST';f.L3='STORE TGT';f.R5='HSD'
                f.DETAIL='TYPE IN SCRATCHPAD / THEN SELECT FIELD\nAUTO SEQUENCE IS NAVIGATION ONLY\nNO AUTOFLIGHT OR AUTO FIRING'
            elseif h.page=='LIST'then
                f.L1='PREV PAGE';f.L2='PREV';f.L3='NEXT';f.L4='NEXT PAGE';f.L5='SET TGT'
                f.R1='NEW WPT';f.R2='DIRECT';f.R3='EDIT';f.R4='DELETE';f.R5='SLAVE TGP'
                local start=math.floor((h.browse-1)/8)*8+1
                f.DETAIL=#state.route>0 and string.format('POINTS %03d-%03d / %03d',start,math.min(start+7,#state.route),#state.route)or'NO WAYPOINTS'
                for row=1,8 do
                    local i=start+row-1;local p=state.route[i]
                    f['ROW'..row]=p and string.format('%s%03d %-16s%s%s%s',i==h.browse and'>'or' ',i,p.label,
                        p.target and' T'or'',i==state.selected and' *'or'',p==target and' S'or'')or''
                    f['ROW'..row..'_SELECTED']=p and i==h.browse and 1 or 0
                end
            elseif h.page=='FORM'and h.form then
                for i=1,4 do
                    f['L'..i]=({'NAME','LAT DEG','LON DEG','ELEV FT MSL'})[i]
                    f['FIELD'..i]=h.form.values[i]==nil and'---'or Entry.format(i,h.form.values[i])
                end
                f.L5=h.form.target and'UNSET TGT'or'SET TGT'
                f.R2='WPT LIST';f.R5='STORE';f.ERROR=h.form.error
                f.DETAIL='TYPE / SELECT FIELD / R5 STORES POINT'
                f.R4=h.form.mode=='LL'and'UTM'or h.form.mode=='UTM'and'MGRS'or'LAT/LON'
                if h.form.mode~='LL'then
                    f.L2=h.form.mode..' GRID';f.L3='';f.FIELD2=h.form.gridText~=''and h.form.gridText or'---'
                    f.FIELD3=h.form.mode=='MGRS'and('WGS84 / '..tostring(h.form.gridResolution or'?')..' M CELL CENTRE')or'WGS84 / ZONE N/S E N'
                end
            elseif h.page=='CONFIRM'then
                local c=h.confirm
                f.CONFIRM=c and(c.kind=='DELETE'and'DELETE '..c.point.label..'?'or'DISCARD UNSTORED CHANGES?')or''
                f.R5='CONFIRM';f.L5='CANCEL'
            end
            for i=1,8 do f['ROW'..i]=f['ROW'..i]or'';f['ROW'..i..'_SELECTED']=f['ROW'..i..'_SELECTED']or 0 end
            for i=1,4 do f['FIELD'..i]=f['FIELD'..i]or''end
            f.L6='VSD';if h.page~='HSD'then f.R6='HSD'end
            return f
        end
        return ui
    end
    return M
end
