-- Independent NAV / per-head UI / shared MFK authority. No ARGUS or actuators.
local base=LockOn_Options.script_path..'Modern/'
local N=dofile(base..'navigation.lua')
local Entry=dofile(base..'entry.lua')
local Coordinates=dofile(base..'coordinates.lua')
local Target=dofile(base..'target_data.lua')
local Readability=dofile(base..'readability.lua')
local Clipboard=dofile(base..'clipboard.lua')
local ClipboardText=dofile(base..'clipboard_text.lua')
local clipboardEnabled=Clipboard.enabled(get_plugin_option_value)
local Plan=dofile(base..'flight_plan.lua')
local Guidance=dofile(base..'hsi_guidance.lua')
local headingRepeat=dofile(base..'heading_repeat.lua').new()
local headingTime
local Catalogue=dofile(base..'nav_catalogue.lua')
local FacilityData=dofile(LockOn_Options.script_path..'ARGUS7000/core/NavigationData.lua')
local state=Plan.attach(N.new())
local scratch=dofile(base..'scratchpad.lua').new()
local ui=dofile(base..'nav_workflow.lua')(Entry,Coordinates,ClipboardText).new(state,scratch)
local hover=dofile(base..'hover.lua').new()
local bezel=dofile(base..'bezel_commands.lua')
local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
local handles,previous={},{}
local function h(name)
    if not handles[name]then handles[name]=get_param_handle(name)end
    return handles[name]
end
local function get(name)return h(name):get()end
local function set(name,value)
    -- Native param:set may coerce numeric-looking strings through lua_isnumber.
    -- A numeric vararg with a ceStringPoly %s format is an access violation.
    -- Keep display text unambiguously textual; '=' marks a numeric-only readout
    -- (including waypoint labels and accepted coordinate/elevation fields).
    if type(value)=='string'and tonumber(value)~=nil then value='='..value end
    if previous[name]~=value then
        h(name):set(value);previous[name]=value
        Fonts.publish(name,value,function(key,v)
            if previous[key]~=v then h(key):set(v);previous[key]=v end
        end)
    end
end
local function call(fn,...)
    if type(fn)~='function'then return end
    local ok,a,b,c=pcall(fn,...);if ok then return a,b,c end
end
local sensors=get_base_data()
local function sensor(name)return call(sensors and sensors[name])end
local terrain
local own,spi,candidate={},nil,nil
local catalogue
local attempts,ticks,settled,seen=0,0,false,0
local lastPower=false
local keyIds={}
for _,row in ipairs(dofile(base..'mfk_keys.lua'))do keyIds[row.id]=true end
local systems=dofile(base..'systems.lua').new({get=get,set=set,
    scratch=scratch,
    draw=function(argument)return call(get_cockpit_draw_argument_value,argument)end,
    laser=function(code)
        local ok=pcall(function()GetDevice(20):performClickableAction(3991,code)end)
        return ok
    end})
local function convert(lat,lon)
    if not terrain then local ok,t=pcall(require,'terrain');if ok then terrain=t end end
    if terrain then return call(terrain.convertLatLonToMeters,lat,lon)end
end
local function describe(point)
    if not terrain then local ok,t=pcall(require,'terrain');if ok then terrain=t end end
    if terrain then
        local lat,lon=call(terrain.convertMetersToLatLon,point.x,point.z)
        if type(lat)=='number'and type(lon)=='number'and lat==lat and lon==lon and
            math.abs(lat)<=89.9 and math.abs(lon)<=180 then return{lat=lat,lon=lon}end
    end
end
local targetClient=Target.new(get,set,function()return call(get_model_time)end)
local services={
    own=function()return own end,
    catalogue=function()return catalogue end,
    store=function()
        local snapshot,err=Target.snapshot(get,call(get_model_time))
        if not snapshot then return nil,err end
        return Target.store(state,snapshot,describe)
    end,
    slave=function(point,side)
        if not point then return nil,'SET TGT BEFORE SLAVE'end
        return targetClient:request(point,side)
    end,
}
ui=dofile(base..'nav_plan_workflow.lua').attach(ui,state,Guidance,Catalogue,services)
local function import()
    attempts=attempts+1
    if not catalogue then
        if not terrain then local ok,t=pcall(require,'terrain');if ok then terrain=t end end
        catalogue=Catalogue.new(FacilityData,terrain,get_terrain_related_data)
    end
    local raw=call(get_mission_route)
    state:load(raw,type(get_mission_route)=='function'and'NO MISSION ROUTE'or'FLIGHT PLAN UNAVAILABLE')
    settled=#state.route>0 or attempts>=12
end
local function sample()
    local x,y,z=call(sensors and sensors.getSelfCoordinates)
    local vx,vy,vz=call(sensors and sensors.getSelfVelocity)
    return{x=x,y=y,z=z,vx=vx,vz=vz,yaw=sensor('getHeading'),magnetic=sensor('getMagneticHeading'),
        speed=type(vx)=='number'and type(vz)=='number'and math.sqrt(vx*vx+vz*vz)or nil}
end
local names={'PILOT','COPILOT'}
local headPower={false,false}
local function power()
    local dc=get('DC_Bus_Voltage')
    return type(dc)=='number'and dc==dc and dc>18 and dc<math.huge
end
local function availability()
    for i,name in ipairs(names)do
        local available=power()and get('AH6LMFD_'..name..'_POWER')>.5 and get('AH6LMFD_'..name..'_UNFOLDED')==1
        if headPower[i]and not available then hover:clear(i)end
        headPower[i]=available
        ui:availability(i,available,get('AH6LMFD_'..name..'_PAGE'))
    end
end
local function headingEnabled(side)
    return settled and power()and headPower[side]and ui.flt[side]and not ui.heads[side].hover
        and get('AH6LMFD_'..names[side]..'_UNFOLDED')==1
        and get('AH6LSYS_'..names[side]..'_PAGE')==0
end
local function headingInput(source,side,key,pressed)
    availability()
    if pressed then scratch:cancelDelete()end
    local delta=key=='HDG_UP'and 1 or-1
    if headingRepeat:input(source,side,delta,pressed,headingEnabled(side))then
        ui:flightButton(side,key,own)
    end
end
local function currentSequence()
    local current=get('AH6LMFK_KEY_SEQ')
    return type(current)=='number'and current>=0 and current%1==0 and current<math.huge and current or nil
end
local function scratchEnabled()return power()and(headPower[1]or headPower[2])end
local clipboard=Clipboard.consumer(get,set,'MFK',function()
    if clipboardEnabled and lastPower and scratchEnabled()then return'MFK:SP:'..scratch.revision end
end,function(text)
    local value,err=ClipboardText.clean(text)
    if value then scratch:paste(value)else scratch.error=err end
end)
local inputEnabled=false
local function consume(enabled)
    local current=currentSequence()
    if not current then scratch:invalidate('MFK SEQUENCE INVALID');return end
    if not enabled or current<seen then
        if current<seen or scratch:visible()or scratch.fault then scratch:invalidate('INPUT CANCELLED / RETYPE')
        elseif inputEnabled then scratch:clear()end -- Invalidate paste token silently when already idle.
        seen=current;inputEnabled=enabled;return
    end
    inputEnabled=true
    if current-seen>16 then
        seen=current;scratch:invalidate('MFK OVERFLOW / RETYPE');return
    end
    while seen<current do
        local next=seen+1;local slot='AH6LMFK_Q'..((next-1)%16+1)..'_'
        if get(slot..'SEQ')~=next then
            scratch:invalidate('MFK INPUT LOST / RETYPE');seen=current;return
        end
        local key=get(slot..'KEY');if get(slot..'SEQ')~=next then scratch:invalidate('MFK INPUT CHANGED / RETRY');seen=current;return end
        if type(key)~='string'or key:sub(1,4)~='KEY_'or not keyIds[key:sub(5)]then
            scratch:invalidate('MFK PACKET INVALID / RETYPE');seen=current;return
        end
        key=key:sub(5)
        scratch:key(key);seen=next
    end
end
local function publishHead(i,name,v)
    local p='AH6LNAV_'..name..'_'
    set(p..'READY',0)
    local f=N.frame(state,v,ui.heads[i],spi,candidate);local u=ui:frame(i)
    f.GUIDANCE=f.BRG..'  '..f.DIST
    f.ORIENTATION_DISPLAY=f.ORIENTATION:find('INVALID',1,true)and'GRID !HDG'or f.ORIENTATION
    for k,value in pairs(f)do if type(value)~='table'then set(p..k,value)end end
    u.INIT_POSITION=f.VALID==1 and'LIVE'or'UNAVAILABLE'
    u.INIT_HEADING=f.OWN_VALID==1 and'LIVE'or'UNAVAILABLE'
    u.INIT_POWER=power()and'LIVE'or'OFF'
    u.INIT_DATABASE=#state.route..' POINTS'
    if u.PAGE=='INIT'then
        u.DETAIL=string.format('POSITION: %s\nHEADING: %s\nDC: %s\nDATABASE: %d POINTS',
            f.VALID==1 and'LIVE'or'UNAVAILABLE',f.OWN_VALID==1 and'LIVE'or'UNAVAILABLE',
            power()and'LIVE'or'OFF',#state.route)
    end
    if not settled then u.NOTICE='LOADING MISSION ROUTE'end
    for k,value in pairs(u)do set(p..k,value)end
    for k,value in pairs(Readability.frame(u))do set(p..k,value)end
    local message=scratch.error -- Entry text/DEL are sufficient; usage belongs in the manual.
    if message==''then
        if systems.heads[i].available then message=systems.heads[i].notice or''
        elseif ui.active[i]then message=u.ERROR~=''and u.ERROR or u.NOTICE end
    end
    message=message or'' -- No idle scratchpad/tutorial. Keep real NAV/system notices independent.
    set('AH6LMFK_'..name..'_STATUS',Readability.wrap(message,44,1))
    set('AH6LMFK_'..name..'_STATUS_VISIBLE',message~=''and 1 or 0)
    for n=1,N.POINTS do
        local point=f.points[n];local key=p..'W'..n..'_'
        set(key..'VISIBLE',point and 1 or 0);set(key..'X',point and point.x or 0);set(key..'Y',point and point.y or 0)
        set(key..'SELECTED',point and point.selected and 1 or 0);set(key..'LABEL',point and point.label or'')
        -- Plain map indexes use a numeric format, not a qualified %s string.
        -- Keep LABEL's native text safeguard for all existing consumers; only
        -- the map's visible number omits the otherwise-visible '=' marker.
        local number=point and point.label:match('^(%d%d%d)$')
        set(key..'LABEL_IS_NUMBER',number and 1 or 0)
        set(key..'LABEL_NUMBER',number and tonumber(number)or 0)
        set(key..'TARGET',point and point.target and 1 or 0)
        set(key..'SPI',point and point.spi and 1 or 0)
        set(key..'CANDIDATE',point and point.candidate and 1 or 0)
        set(key..'LABEL_VISIBLE',point and point.showLabel and 1 or 0)
        set(key..'LABEL_DX',point and point.labelDx or 0);set(key..'LABEL_DY',point and point.labelDy or 0)
    end
    for n=1,N.LINES do
        local l=f.lines[n];local key=p..'L'..n..'_'
        set(key..'VISIBLE',l and 1 or 0);set(key..'KIND',l and l.kind or 0)
        for _,axis in ipairs({'x1','y1','x2','y2'})do set(key..axis:upper(),l and l[axis]or 0)end
    end
    for k,value in pairs(hover:frame(i,v))do set('AH6LHVR_'..name..'_'..k,value)end
    set(p..'READY',1)
end
local function publish()
    systems:update(call(get_model_time))
    set('AH6LMFK_SCRATCH',scratch:display());set('AH6LMFK_DELETE',scratch.delete and 1 or 0)
    -- The keypad producer owns AVAILABLE (bus power); NAV owns this UI gate.
    set('AH6LMFK_SCRATCH_AVAILABLE',lastPower and scratchEnabled()and 1 or 0)
    set('AH6LMFK_SCRATCH_ACTIVE',scratch:visible()and 1 or 0)
    -- One coherent snapshot for BOTH views. Never infer SPI from STORE, DIRECT,
    -- a pending request or even a slave ACK without a fresh terrain-LOS report.
    spi=power()and Target.snapshot(get,call(get_model_time))or nil
    candidate=ui:target() -- One validated shared selection for both head views.
    local f=N.frame(state,own)
    for _,k in ipairs({'VALID','DEST','BRG','DIST','TIME','XTK','STATUS'})do set('AH6LNAV_'..k,f[k])end
    for k,value in pairs(Guidance.frame(state,own))do set('AH6LNAV_HSI_'..k,value)end
    for i,name in ipairs(names)do publishHead(i,name,own)end
end
local mfdl=dofile(LockOn_Options.script_path..'MFDL/nav_integration.lua')(
 dofile(LockOn_Options.script_path..'MFDL/layout.lua'),
 dofile(LockOn_Options.script_path..'MFDL/controller.lua'),state,ui,services,{
   get=get,set=set,settled=function()return settled end,wrap=Readability.wrap,systems=systems,
    home=function(side,page)ui:home(side,page)end,
    input=function(side,key,view,menu)
        local field=view.page=='HSD'and ui.heads[side].page=='FORM'and key:match('^L[1-4]$')
            or view.page=='FLT'and(menu=='FUEL'and(key=='L1'or key=='L2')or menu=='LSR'and key=='L1')
        if not field then scratch:cancelDelete()end
    end,
  heading=function(side,key,pressed)headingInput('MFDL:'..side..':'..key,side,key,pressed)end,
  cancelHeading=function(side)headingRepeat:cancel(side)end,
 root=function(command,value)GetDevice(20):performClickableAction(command,value)end,
  nav=function(side,key)
   if key=='HSI_MODE'or key=='HDG_DOWN'or key=='HDG_UP'then
    local p='AH6LMFD_'..({'PILOT','COPILOT'})[side]..'_'
    local dc=get('DC_Bus_Voltage')
    local enabled=type(dc)=='number'and dc>18 and dc<math.huge and get(p..'POWER')==1 and get(p..'UNFOLDED')==1
    ui:availability(side,enabled,get(p..'PAGE'))
    if enabled and settled then ui:flightButton(side,key)end
    return
   end
  for command,control in pairs(bezel)do
   if control.side==side and control.key==key then SetCommand(command,1);return end
  end
 end})
function SetCommand(command,value)
    -- Drain already committed MFK/clipboard input BEFORE a destination click.
    -- Page/field selection no longer discards characters queued in this frame.
    availability();consume(lastPower and scratchEnabled())
    if clipboardEnabled then clipboard:update()end
    if mfdl:receive(command,value)then publish();return end
    local control=bezel[command]
    if control and(control.key=='L2'or control.key=='L3')then
        local source='BEZEL:'..command
        if value==0 then headingInput(source,control.side,'HDG_UP',false);return end
        if get('AH6LMFD_'..names[control.side]..'_PAGE')==2 and not ui.heads[control.side].hover then
            if value==1 then
                headingInput(source,control.side,control.key=='L3'and'HDG_UP'or'HDG_DOWN',true);publish()
            end
            return
        end
    end
    if not control or value~=1 then return end
    availability()
    if not power()then return end
    if not settled then ui.heads[control.side].notice='WAIT FOR ROUTE IMPORT';publish();return end
    local side,key=control.side,control.key
    if ui.flt[side]and ui.heads[side].hover and(key=='L3'or key=='L4')then
        scratch:cancelDelete()
        if key=='L3'then hover:mark(side,own)else hover:clear(side)end
    else ui:button(side,key,convert,describe,services)end
    publish()
end
local dev=GetSelf()
for command in pairs(bezel)do dev:listen_command(command)end
for id=54001,54042 do dev:listen_command(id)end
for _,id in ipairs({54081,54082})do dev:listen_command(id)end
for _,id in ipairs({54083,54084,3979,3980})do dev:listen_command(id)end
for id=3871,3922 do dev:listen_command(id)end
publish();make_default_activity(.05)
function update()
    ticks=ticks+1
    if not settled and ticks%10==1 then import()end
    availability()
    mfdl:update()
    local powered=power()
    if lastPower and not powered then hover:clear(1);hover:clear(2)end
    consume(powered and lastPower and scratchEnabled())
    if clipboardEnabled then clipboard:update()end
    lastPower=powered;own=powered and sample()or{}
    local now=call(get_model_time)
    if type(now)~='number'or now~=now or math.abs(now)==math.huge then now=nil end
    local side,delta=headingRepeat:advance(headingTime and now and now-headingTime or nil,headingEnabled)
    headingTime=now
    if side then ui:flightButton(side,delta>0 and'HDG_UP'or'HDG_DOWN',own)end
    state:update(own,call(get_model_time))
    local side,message=targetClient:acknowledge()
    if side then ui.heads[side].notice=message end
    hover:update(own,call(get_model_time))
    publish()
end
need_to_be_closed=false
