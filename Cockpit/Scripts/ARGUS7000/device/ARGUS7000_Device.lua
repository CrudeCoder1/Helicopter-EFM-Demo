dofile(LockOn_Options.script_path..'devices.lua')
dofile(LockOn_Options.script_path..'command_defs.lua')
local root=LockOn_Options.script_path..'ARGUS7000/core/'
local N=dofile(root..'NavigationMath.lua')
local Data=dofile(root..'NavigationData.lua')
local Navigation=dofile(root..'ArgusNavigation.lua')
local DisplayText=dofile(root..'DisplayText.lua')
local Typography=dofile(root..'Typography.lua')
local Presentation=dofile(root..'NavigationPresentation.lua')
-- Read-only consumer: no second receiver, sequencing or navigation controls.
local Receiver=dofile(LockOn_Options.script_path..'TNL3100/core/TrimbleReceiver.lua')
local ControlLink=dofile(LockOn_Options.script_path..'TNL3100/core/ControlLink.lua')
local receiverLink=ControlLink.new(get_param_handle)
local ADF=dofile(LockOn_Options.script_path..'Radios/ADFReceiver.lua')
local ADFSource=dofile(LockOn_Options.script_path..'Radios/ADFSource.lua')
local adfReceiver=ADF.new(N,function()
    if type(package)~='table' or type(package.loadlib)~='function' then return nil end
    local loader=package.loadlib(LockOn_Options.script_path..'../../bin/AH6LStockADF.dll','luaopen_AH6LStockADF')
    local api=loader and loader() or nil
    if type(api)=='table' and api.version_gate==true and api.read_only==true and type(api.sample)=='function' then
        local sample,lastReason=api.sample,nil
        api.sample=function(...)
            local result=sample(...)
            if type(result)=='table' and result.reason~=lastReason then
                lastReason=result.reason
                if type(log)=='table' and type(log.write)=='function' then
                    log.write('AH6L_STOCK_ADF',log.INFO or 3,'phase=native_sample reason='..tostring(result.reason):gsub('%s','_')..
                        ' valid='..tostring(result.valid)..' gridBearing='..tostring(result.gridBearing)..
                        ' caller_id='..tostring(result.caller_id)..' radio_device_id='..tostring(result.radio_device_id)..
                        ' registry_matches='..tostring(result.registry_matches))
                end
            end
            return result
        end
        return api
    end
    return nil -- Unsupported host: leave the real ARGUS controller fail-closed.
end)
local dev=GetSelf()
local sensors=get_base_data()
local Terrain=Data.call(require,'terrain') or {}
local handles={}
local published={}
local function handle(name)
    if not handles[name] then handles[name]=get_param_handle(name) end
    return handles[name]
end
local function set(name,v)
    -- DCS converts numeric-only strings back to numeric params. %s controllers
    -- then dereference a number as text and can crash CockpitBase. Preserve raw
    -- IDs in the core; qualify numeric-only display labels before publication.
    if type(v)=='string' and tonumber(v)~=nil then v='ID '..v end
    -- This device owns these outputs. Keep moving geometry at the activity rate
    -- without repeatedly crossing the native boundary for unchanged pool slots,
    -- captions and readouts. Qualify numeric strings BEFORE comparing/caching.
    if published[name]~=v then handle(name):set(v);published[name]=v end
end
local function get(name)return handle(name):get()end
local function busPower()return get('DC_Bus_Voltage')>16 and get('AC_26_Bus_Voltage')>16 end
local state=Navigation.new(N,{}, {})
local receiver=Receiver.new(N,state,{point=function(lat,lon)
    local x,z=Data.call(Terrain.convertLatLonToMeters,lat,lon)
    return Data.point(Terrain,x,z)
end})
local receiverKeys={'ENT','NAV','WPT','APT','DCT','FPL','CALC','AUX','MSG'}
local Clipboard=dofile(LockOn_Options.script_path..'Modern/clipboard.lua')
local ClipboardText=dofile(LockOn_Options.script_path..'Modern/clipboard_text.lua')
local clipboardEnabled=Clipboard.enabled(get_plugin_option_value)
local clipboard=Clipboard.consumer(get,set,'TNL',function()
    if clipboardEnabled and busPower()and get('TNL3100_Power')>.5 then return receiver:clipboardToken()end
end,function(text)receiver:paste(text,ClipboardText)end)
set('TNL3100_ReceiverTime',-1)
set('TNL3100_Line1','RECEIVER STARTING');set('TNL3100_Line2','DCS FAMILY PROFILE')
local databaseStatus={}
local loaded=false
local frameAspect=2 -- actual indicator aspect is published by indicator initialization
local frameTypography=Typography.layout(1,frameAspect)
-- 30 Hz sensor/geometry publication (was 10 Hz). Input timers remain in seconds;
-- this is not a DCS render-FPS limit or a temporal-antialiasing setting.
update_time_step=1/30
make_default_activity(update_time_step)
set('ARGUS_Brightness',1)
set('ARGUS_Power',0)
set('ARGUS_Mode',1)
set('ARGUS_Scale',2)
-- Native %s controllers must NEVER see DCS's default numeric parameter value,
-- even for one render tick as power or a pooled symbol becomes visible.
for _,name in ipairs({'ARGUS_BRGTEXT','ARGUS_DISTTEXT','ARGUS_ETETEXT','ARGUS_IDENTTEXT',
    'ARGUS_SPEEDTEXT','ARGUS_HDGLabel','ARGUS_HDGTEXT','ARGUS_MODETEXT','ARGUS_ERRORTEXT',
    'ARGUS_TACTEXT','ARGUS_SELECTEDTEXT','ARGUS_STATUSTEXT','ARGUS_BRGREADOUT',
    'ARGUS_HEADERREF','ARGUS_IDREADOUT','ARGUS_SELREADOUT','ARGUS_DISTREADOUT',
    'ARGUS_TIMETEXT','ARGUS_TIMELABEL','ARGUS_ETATEXT','ARGUS_FOOTERRIGHT',
    'ARGUS_TIMESCOPE','ARGUS_SEQUENCESTATE','ARGUS_ADFSTATE',
    'ARGUS_TIME_MAIN','ARGUS_TIME_SECONDS','ARGUS_IDLARGE','ARGUS_SELLARGE',
    'ARGUS_MODE_MAIN','ARGUS_MODE_AUTO'}) do set(name,'') end
for _,name in ipairs({'ARGUS_BRGVALUE','ARGUS_DIST_FINE','ARGUS_DIST_WHOLE','ARGUS_SPEEDVALUE'}) do set(name,-1) end
set('ARGUS_DIST_DISPLAY_VALID',0)
set('ARGUS_DEP_VIEW',0);set('ARGUS_DEP_OFFSET',0);set('ARGUS_STATUS_ACTIVE',0)
for i=1,8 do set('ARGUS_PANEL'..i,'') end
for i=1,DisplayText.PANEL_ROWS do set('ARGUS_INFO'..i,'') end
for i=1,Navigation.WAYPOINT_SLOTS do set('ARGUS_W'..i..'_LABEL','') end
for i=1,Navigation.FACILITY_SLOTS do set('ARGUS_F'..i..'_LABEL','') end

local function loadNavigation()
    if loaded then return end
    local route=Data.call(get_mission_route)
    state.route=Data.route(route,Terrain)
    state.active=#state.route>1 and 2 or 1
    state:resetSequence()
    receiver:importMission(state.route)
    state.facilities,databaseStatus=Data.facilities(Terrain,get_terrain_related_data)
    loaded=true
end
function post_initialize()
    dev:performClickableAction(device_commands.ArgusBrightness,1)
    loadNavigation()
end
local buttons={
    [device_commands.ArgusDEPbutton]='DEP',[device_commands.ArgusENRbutton]='ENR',
    [device_commands.ArgusARRbutton]='ARR',[device_commands.ArgusAUXbutton]='AUX',
    [device_commands.ArgusSELbutton]='SEL',[device_commands.ArgusINFObutton]='INFO',
    [device_commands.ArgusEMERbutton]='EMER',
}
function SetCommand(command,value)
    if command==device_commands.ArgusBrightness then
        if N.finite(value) then set('ARGUS_Brightness',N.clamp(value,0,1)) end
    elseif buttons[command] and busPower() then
        state:button(buttons[command],value)
        set('ARGUS_Mode',state.mode);set('ARGUS_Scale',state.range)
    end
end

local function ownAircraft()
    local x,y,z=Data.call(sensors.getSelfCoordinates)
    local own=Data.point(Terrain,x,z) or {}
    own.valid=get('TNL3100_Power')>.5 and N.finite(own.x) and N.finite(own.z)
    local vx,vy,vz=Data.call(sensors.getSelfVelocity)
    local north=0
    if N.geo(own) then
        local nx,nz=Data.call(Terrain.convertLatLonToMeters,own.lat+.001,own.lon)
        if N.finite(nx) and N.finite(nz) then north=math.atan2(nz-z,nx-x) end
    end
    -- DCS yaw is CCW; navigation is CW. Correct local grid convergence before
    -- mixing grid velocity/yaw with geographical bearings. No EFM changes.
    local yaw=Data.call(sensors.getHeading)
    local magnetic=Data.call(sensors.getMagneticHeading)
    if N.finite(yaw) then own.gridHeading=N.wrap(-yaw);own.heading=N.wrap(-yaw-north) end
    if N.finite(magnetic) and own.heading then own.magOffset=N.signed(magnetic-own.heading);own.magnetic=magnetic end
    if N.finite(vx) and N.finite(vz) then
        own.speed=math.sqrt(vx*vx+vz*vz)
        if own.speed>=2.5 then own.track=N.wrap(math.atan2(vz,vx)-north) end
    end
    return own
end
local function tacanSample()
    local h,m,s=get('TACAN_TTG_Hour'),get('TACAN_TTG_Min'),get('TACAN_TTG_Sec')
    local t={bearing=get('TACAN_BEARING'),range=get('TACAN_RANGE'),ident=get('TACAN_IDENT')}
    if type(t.ident)~='string' or not t.ident:find('%S') then t.range=-1;t.ident='' end
    if N.finite(h) and N.finite(m) and N.finite(s) and h*3600+m*60+s>0 then t.ttg=h*3600+m*60+s end
    return t
end
local function duration(seconds)
    return Presentation.duration(seconds)
end
local function panel(own,adf)
    local rows={}
    if state.menu then
        rows={'DCS NAV MENU','SRC '..state.source..' WPT '..tostring(state.active)..'/'..#state.route,
            state.route[state.active] and state.route[state.active].label or 'NO ROUTE',
            'TIME '..state.timeMode..' '..state.timeScope,
            'SEQ '..(state.autoSequence and (state.source=='GPS' and 'AUTO / GPS' or 'AUTO / TCN PAUSED') or 'MAN'),
            'AUX+DEP ETA/ETE','AUX+ENR RADIO ON/OFF','AUX+ARR NEXT/ROUTE',
            'ARR HOLD 1S AUTO/MAN','PREV    NEXT    SRC    RTN'}
        if adf.selected then
            rows[#rows+1]=N.finite(adf.frequency) and string.format('ADF %.3f MHZ',adf.frequency/1e6) or 'ADF TUNING INVALID'
            rows[#rows+1]=adf.reason
        end
    elseif state.info and state.infoPage~=3 then
        local p=state.selected
        if not p then rows={'INFORMATION','FIRST SELECT AN OBJECT','','AUX + DEP TO SELECT'}
        elseif state.infoPage==1 then
            rows={p.name,p.label..'-'..p.kind,
                p.lat and string.format('LAT %.5f',p.lat) or 'LAT UNKNOWN',p.lon and string.format('LON %.5f',p.lon) or 'LON UNKNOWN',
                p.ground_height and string.format('SAMPLED GND %.0f FT',p.ground_height*3.28084) or 'FIELD ELEV UNKNOWN',
                'FUEL / LIGHTS / ACCESS UNKNOWN',p.abandoned and 'ABANDONED IN TERRAIN DATA' or '', 'ENR NEXT PAGE   AUX RETURN'}
        else
            rows={p.name,'RUNWAYS / RADIO'}
            for _,rw in ipairs(p.runways or {}) do
                if #rows<5 then local length=N.vector(rw.a,rw.b);rows[#rows+1]=string.format('%s %.0f FT ENDPOINTS',rw.label,length*3.28084) end
            end
            if p.frequency then rows[#rows+1]=string.format('NAV %.3f MHZ',p.frequency/1e6) end
            for _,r in ipairs(p.radios or {}) do if #rows<7 then rows[#rows+1]=string.format('COM %.3f MHZ',r.hz/1e6) end end
            rows[8]='ENR PLAN VIEW   AUX RETURN'
        end
    end
    for i=1,8 do set('ARGUS_PANEL'..i,rows[i] or '') end
    local wrapped=DisplayText.panel(rows)
    for i=1,DisplayText.PANEL_ROWS do set('ARGUS_INFO'..i,wrapped[i] or '') end
    set('ARGUS_PanelVisible',#rows>0 and 1 or 0)
end
local function publish(frame,own,tacan,guidance,adf)
    -- The radio's DF selector chooses the independent ADF needle. GPS/TACAN
    -- main guidance and its route/timing fields do not change. Never silently
    -- fall back to a TACAN needle while DF is selected but has no reception.
    local needle=adf.selected and adf or tacan
    local dep=frame.map and state.mode==0 and not state.menu and not state.info
    set('ARGUS_DEP_VIEW',dep and 1 or 0)
    set('ARGUS_DEP_OFFSET',dep and frameTypography.depCenterY or 0)
    set('ARGUS_MapVisible',frame.map and not state.menu and (not state.info or state.infoPage==3) and 1 or 0)
    set('ARGUS_OwnX',frame.ownX);set('ARGUS_OwnY',frame.ownY);set('ARGUS_OwnAngle',frame.ownAngle)
    set('ARGUS_OwnVisible',frame.map and (frame.ownVisible or frame.ownArrow) and 1 or 0)
    set('ARGUS_OwnArrow',frame.ownArrow and 1 or 0)
    set('ARGUS_CompassVisible',frame.map and own.magnetic and state.mode<2 and not (state.info and state.infoPage==3) and 1 or 0)
    set('ARGUS_RINGANGLE',own.magOffset and N.wrap((own.heading or own.track or 0)+own.magOffset) or 0)
    local radioAngle=0
    if N.finite(needle.bearing) and needle.bearing>=0 and own.magnetic then radioAngle=math.rad(needle.bearing)-own.magnetic end
    set('ARGUS_RADIOANGLE',-radioAngle)
    set('ARGUS_RadioOnly',not own.valid and own.magnetic and Presentation.receivedBearing(needle) and 1 or 0)
    local radio=Presentation.radio(N,state,frame,own,needle,frameAspect,frameTypography.depRadius)
    set('ARGUS_RadioVisible',radio.visible and 1 or 0)
    set('ARGUS_RadioCard',radio.visible and radio.card and 1 or 0)
    set('ARGUS_RadioAircraft',radio.visible and radio.only and 1 or 0)
    set('ARGUS_RadioX',radio.x);set('ARGUS_RadioY',radio.y);set('ARGUS_RadioCardAngle',radio.cardAngle)
    set('ARGUS_RadioVector',radio.visible and radio.kind=='vector' and 1 or 0)
    for i=1,Presentation.RADIO_LINES do
        local line=radio.lines[i];local prefix='ARGUS_R'..i..'_'
        set(prefix..'VISIBLE',line and 1 or 0)
        if line then set(prefix..'X1',line.x1);set(prefix..'Y1',line.y1);set(prefix..'X2',line.x2);set(prefix..'Y2',line.y2) end
        -- Make the received arrow more prominent than compass ticks. Explicit
        -- clipped edge strokes work even where native line width is ignored.
        for edge=1,2 do
            local stroke=Presentation.offsetStroke(N,line,frame.box,edge==1 and -.006 or .006)
            local p=prefix..'B'..edge..'_';set(p..'VISIBLE',stroke and 1 or 0)
            if stroke then set(p..'X1',stroke.x1);set(p..'Y1',stroke.y1);set(p..'X2',stroke.x2);set(p..'Y2',stroke.y2) end
        end
    end
    for i=1,Navigation.WAYPOINT_SLOTS do
        local p=frame.waypoints[i];local prefix='ARGUS_W'..i..'_'
        set(prefix..'VISIBLE',p and 1 or 0)
        if p then set(prefix..'X',p.x);set(prefix..'Y',p.y);set(prefix..'LABEL',p.showLabel==false and '' or (p.active and '*' or '')..p.label) end
    end
    for i=1,Navigation.FACILITY_SLOTS do
        local p=frame.facilities[i];local prefix='ARGUS_F'..i..'_'
        set(prefix..'VISIBLE',p and 1 or 0)
        if p then set(prefix..'X',p.x);set(prefix..'Y',p.y);set(prefix..'LABEL',p.showLabel==false and '' or (p.selected and '*' or p.tuned and '+' or '')..p.label);set(prefix..'AIRPORT',p.kind=='A' and 1 or 0) end
    end
    for i=1,Navigation.LINE_SLOTS do
        local line=frame.lines[i];local prefix='ARGUS_L'..i..'_'
        set(prefix..'VISIBLE',line and 1 or 0)
        set(prefix..'ROUTE',line and line.kind=='route' and 1 or 0)
        if line then set(prefix..'X1',line.x1);set(prefix..'Y1',line.y1);set(prefix..'X2',line.x2);set(prefix..'Y2',line.y2) end
        -- The native line-list path can ignore ceSimpleLineObject.width. Two
        -- clipped perpendicular edge strokes make the route visibly wider there
        -- as well, without changing runway widths or shifting the centre course.
        for edge=1,2 do
            local stroke=Presentation.routeStroke(N,line,frame.box,edge==1 and -.006 or .006)
            local p=prefix..'B'..edge..'_';set(p..'VISIBLE',stroke and 1 or 0)
            if stroke then set(p..'X1',stroke.x1);set(p..'Y1',stroke.y1);set(p..'X2',stroke.x2);set(p..'Y2',stroke.y2) end
        end
    end
    set('ARGUS_Source',state.source=='GPS' and 0 or 1)
    set('ARGUS_BRGTEXT',(state.source=='GPS' and 'GPS ' or 'TCN ')..(guidance.bearing and string.format('%03d BRG',math.floor(guidance.bearing+.5)%360) or '--- BRG'))
    -- A compact large readout keeps the source explicit in the centre heading
    -- caption, rather than spending the bearing column on an 11-character label.
    set('ARGUS_BRGREADOUT',guidance.bearing and string.format('%03d',math.floor(guidance.bearing+.5)%360)..'° BRG' or '--- BRG')
    set('ARGUS_HEADERREF',(state.source=='GPS' and 'GPS ' or 'TCN ')..(own.magnetic and 'MAG' or 'TK'))
    set('ARGUS_DISTTEXT',guidance.valid and string.format('%.1f NM',guidance.distance) or '---.- NM')
    set('ARGUS_DISTREADOUT',guidance.valid and string.format(guidance.distance>=1000 and '%.0f NM' or '%.1f NM',guidance.distance) or '---.- NM')
    set('ARGUS_ETETEXT',duration(guidance.ete))
    local route=state:routeGuidance(own)
    local time=Presentation.time(own,state.timeScope=='ROUTE' and route or guidance,Data.call(get_absolute_model_time),state.timeMode)
    set('ARGUS_TIMETEXT',time.text);set('ARGUS_TIMELABEL',time.label);set('ARGUS_ETATEXT',time.etaText)
    set('ARGUS_TIMESCOPE',state.timeScope=='ROUTE' and 'GPS END' or state.source=='GPS' and 'TO WPT' or 'TO TCN')
    set('ARGUS_TimeScope',state.timeScope=='ROUTE' and 1 or 0)
    set('ARGUS_RouteDistance',route.valid and route.distance or -1)
    set('ARGUS_AutoSequence',state.autoSequence and 1 or 0)
    set('ARGUS_SEQUENCESTATE',state.sequenceStatus);set('ARGUS_SequenceRadius',state.sequenceRadius or -1)
    set('ARGUS_ETESeconds',time.ete or -1);set('ARGUS_ETASeconds',time.eta or -1)
    set('ARGUS_ETADay',time.day or -1);set('ARGUS_TimeMode',state.timeMode=='ETA' and 0 or 1)
    set('ARGUS_IDENTTEXT',guidance.valid and guidance.label or (state.source=='GPS' and 'NO ACTIVE WPT' or 'NO TACAN SIGNAL'))
    set('ARGUS_IDREADOUT',DisplayText.short(guidance.valid and guidance.label or (state.source=='GPS' and 'NO ACTIVE WPT' or 'NO TACAN SIGNAL'),DisplayText.FOOTER_COLUMNS))
    set('ARGUS_SPEEDTEXT',own.valid and own.speed and string.format('%.0f KTS',own.speed*1.94384449) or '--- KTS')
    set('ARGUS_HDGLabel',own.magnetic and 'MAG' or 'TK')
    set('ARGUS_HDGTEXT',own.magnetic and string.format('%03d',math.floor(math.deg(own.magnetic)+.5)%360)..'°' or own.track and string.format('%03d',math.floor(math.deg(own.track)+.5)%360)..'°' or '---')
    set('ARGUS_MODETEXT',state.info and state.infoPage==3 and 'PLAN VIEW' or string.format('%s/%.0f%s',({'DEP','ENR','ARR','PLAN'})[state.mode+1],frame.range,state.autoRange and ' AUTO' or ''))
    set('ARGUS_CDIVALID',guidance.cross and 1 or 0)
    local sensitivity=state.mode==2 and 2.5 or 10
    set('ARGUS_CDIX',guidance.cross and N.clamp(-guidance.cross/sensitivity,-1,1)*.3 or 0)
    set('ARGUS_ERRORTEXT',guidance.error and string.format('%s%.0f TE',guidance.error<0 and 'L' or 'R',math.abs(guidance.error)) or '-- TE')
    local footer=guidance.error and string.format('%s%.0f TE',guidance.error<0 and 'L' or 'R',math.abs(guidance.error)) or '-- TE'
    if state.radioOverlay and own.magnetic then
        local source=adf.selected and 'ADF' or 'TCN'
        footer=Presentation.receivedBearing(needle) and string.format('%03d',math.floor(needle.bearing+.5)%360)..'°'..source or '--- '..source
    end
    set('ARGUS_FOOTERRIGHT',footer)
    local tvalid=tacan.range and tacan.range>=0 and tacan.bearing>=0
    set('ARGUS_TACTEXT',tvalid and string.format('TCN %s %03.0f / %.1f',Data.label(tacan.ident),tacan.bearing%360,tacan.range) or 'TCN NO SIGNAL')
    local selected=state.selected
    set('ARGUS_SELECTEDTEXT',selected and selected.label..'-'..selected.kind or '')
    set('ARGUS_SELREADOUT',DisplayText.short(selected and selected.label..'-'..selected.kind or '',DisplayText.FOOTER_COLUMNS))
    -- Large-value/small-unit display only. Keep all existing full readouts and
    -- navigation quantities intact. Numeric params use numeric formats, never
    -- numeric-only strings in native %s controllers (including on startup).
    set('ARGUS_BRGVALUE',guidance.bearing and math.floor(guidance.bearing+.5)%360 or -1)
    set('ARGUS_DIST_FINE',guidance.valid and guidance.distance<999.95 and guidance.distance or -1)
    set('ARGUS_DIST_WHOLE',guidance.valid and guidance.distance>=999.95 and guidance.distance or -1)
    set('ARGUS_DIST_DISPLAY_VALID',guidance.valid and 1 or 0)
    set('ARGUS_SPEEDVALUE',own.valid and own.speed and own.speed*1.94384449 or -1)
    set('ARGUS_TIME_MAIN',time.text:sub(1,5));set('ARGUS_TIME_SECONDS',time.text:sub(6))
    set('ARGUS_IDLARGE',DisplayText.short(published.ARGUS_IDENTTEXT,Typography.FOOTER_COLUMNS))
    set('ARGUS_SELLARGE',DisplayText.short(published.ARGUS_SELECTEDTEXT,Typography.FOOTER_COLUMNS))
    local plan=state.info and state.infoPage==3
    set('ARGUS_MODE_MAIN',plan and 'PLAN VIEW' or string.format('%s/%.0f',({'DEP','ENR','ARR','PLAN'})[state.mode+1],frame.range))
    set('ARGUS_MODE_AUTO',not plan and state.autoRange and 'AUTO' or '')
    local msg=''
    if not own.valid then msg='GPS OFF / RADIO ONLY'
    elseif not frame.map and state.mode==2 then msg='NO ARRIVAL CENTER'
    elseif not frame.map then msg='NO HEADING OR TRACK'
    elseif frame.outOfRange then msg='WAYPOINT OUT OF RANGE'
    elseif frame.limited then msg='DISPLAY CAPACITY LIMIT'
    elseif state.timeScope=='ROUTE' and route.reason=='ROUTE DATA GAP' then msg='ROUTE DATA GAP'
    elseif not databaseStatus.airfields then msg='AIRFIELD DATA UNAVAILABLE' end
    if adf.selected and not adf.valid and (adf.reason=='BACKEND UNAVAILABLE' or adf.reason=='BACKEND FAULT' or adf.reason=='RECEIVER MISMATCH') then
        msg='ADF '..adf.reason
    end
    if state.messageUntil and state.now<state.messageUntil then msg=state.message end
    set('ARGUS_STATUSTEXT',msg)
    set('ARGUS_STATUS_ACTIVE',msg~='' and 1 or 0)
    set('ARGUS_RouteCount',#state.route);set('ARGUS_ActiveWaypoint',state.active)
    set('ARGUS_FacilityCount',#state.facilities)
    -- Preserve public numeric handles used by the old indicator/integrations.
    set('ARGUS_GndSpd',own.valid and own.speed and own.speed*1.94384449 or -1)
    set('ARGUS_Distance',guidance.valid and guidance.distance or -1)
    set('ARGUS_Bearing',guidance.bearing or -1)
    local seconds=guidance.ete
    local timed=N.finite(seconds) and seconds>=0 and seconds<100*3600
    set('ARGUS_TTG_Hour',timed and math.floor(seconds/3600) or -1)
    set('ARGUS_TTG_Min',timed and math.floor(seconds/60)%60 or -1)
    set('ARGUS_TTG_Sec',timed and math.floor(seconds)%60 or -1)
    set('ARGUS_Mode',state.mode);set('ARGUS_Scale',frame.range)
    set('ARGUS_ADFSelected',adf.selected and 1 or 0);set('ARGUS_ADFValid',adf.valid and 1 or 0)
    set('ARGUS_ADFBearing',adf.valid and adf.bearing or -1)
    set('ARGUS_ADFSTATE',adf.reason)
end
function update()
    if not loaded then loadNavigation() end
    local powered=busPower()
    state:tick(update_time_step,powered)
    local aspect=get('ARGUS_Aspect')
    if N.finite(aspect) and aspect>.5 and aspect<4 and aspect~=frameAspect then
        frameAspect=aspect;frameTypography=Typography.layout(1,frameAspect)
    end
    local own=ownAircraft();own.valid=own.valid and powered
    local events,linkStatus=receiverLink:receive(Data.call(get_model_time))
    -- VERSION=0 is only the historical power-only frontend/offline fixture. The
    -- installed frontend always publishes VERSION=1, including while switched off.
    local hasFrontend=get('TNL_LINK_VERSION')~=0
    if hasFrontend and linkStatus and linkStatus~='RESET' then own.valid=false end
    receiver:power(powered and get('TNL3100_Power')>.5 and (not hasFrontend or not linkStatus or linkStatus=='RESET'))
    receiver:tick(update_time_step,own)
    if linkStatus then receiver:cancel();receiver.pressed={} end
    if receiver.powered and (not linkStatus or linkStatus=='RESET') then
        for _,event in ipairs(events)do
            if event.code<=2 then receiver:turn(event.code==1 and 'OUTER' or 'INNER',event.value)
            else receiver:button(receiverKeys[event.code-2],event.value)end
        end
    end
    if clipboardEnabled then clipboard:update()end
    state:updateSequence(own,Data.call(get_model_time))
    -- The receiver UI always reports its GPS route, not the independently selected
    -- TACAN/ADF overlay. No route transport or duplicated sequencing state exists.
    local row1,row2=receiver:rows()
    set('TNL3100_Line1',row1);set('TNL3100_Line2',row2)
    set('TNL3100_ReceiverTime',Data.call(get_model_time) or -1)
    set('TNL3100_RouteRevision',receiver.revision)
    set('TNL3100_UserCount',#receiver.users);set('TNL3100_PlanCount',#receiver.plans)
    local tacan=tacanSample()
    local guidance=state:guidance(own,tacan)
    local frame=state:frame(own,tacan,frameAspect)
    -- One active DF source: ICS chooses when both are in DF; otherwise the sole
    -- DF radio wins. Never fall back to another radio merely because it has a signal.
    local device,selected,prefix=ADFSource(get)
    local adf=adfReceiver:sample(Data.call(get_model_time),{
        device=device,selected=selected,frequency=get(prefix..'TUNED_HZ'),modulation=get(prefix..'MODULATION'),
        revision=get(prefix..'TUNING_REVISION'),powered=powered and get('Radio_Bus_Voltage')>20 and get(prefix..'ON')>.5},own)
    set('ARGUS_ADFSource',device)
    publish(frame,own,tacan,guidance,adf);panel(own,adf)
    set('ARGUS_Power',powered and 1 or 0)
end
need_to_be_closed=false
