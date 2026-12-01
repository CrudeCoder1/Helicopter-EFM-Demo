-- Read-only 30 Hz flight/engine page publisher. No input listeners, navigation
-- writes, actuator/engine commands, logging recorder, weapon or laser interface.
local Model=dofile(LockOn_Options.script_path..'TGP/flight_data.lua')
local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
local sensors=get_base_data()
local handles,values={},{}
local function handle(name)
    if not handles[name]then handles[name]=get_param_handle(name)end
    return handles[name]
end
local function get(name)
    local ok,value=pcall(function()return handle(name):get()end)
    if ok then return value end
end
local function sensor(name)
    local ok,value=pcall(function()return sensors[name]()end)
    if ok then return value end
end
local function publish(frame)
    for key,value in pairs(frame)do
        local name='AH6LFLT_'..key
        if values[name]~=value then
            handle(name):set(value);values[name]=value
            Fonts.publish(name,value,function(key,v)
                if values[key]~=v then handle(key):set(v);values[key]=v end
            end)
        end
    end
end
publish(Model.frame({})) -- initialize every %s source before page visibility
local sources={dc='DC_Bus_Voltage',revision='FM_PHYSICS_REVISION',alt='ALT_10000',
    trq='ENGINE_TRQ',tot='ENGINE_TOT',n1='DBG_N1',n2='EFM_N2_RPM',nr='EFM_NR_RPM',
    main='MainFuelTank_lb',aft='AftFuelTank_lb',engOut='ENG_OUT_WARN',nrLow='LIM_NR_LOW',
    nrHigh='LIM_NR_HIGH',totMax='LIM_TOT_MAX',trqMax='LIM_TORQUE_MAX',n1High='LIM_N1_HIGH',
    vidsTrq='VIDS_TRQ',vidsTot='VIDS_TOT',vidsN2='VIDS_N2',vidsNr='VIDS_NR',vidsMode='VIDS_MODE'}
local sensorNames={pitch='getPitch',roll='getRoll',ias='getIndicatedAirSpeed',heading='getMagneticHeading',
    vs='getVerticalVelocity',ralt='getRadarAltitude',baro='getBarometricAltitude'}
local logTicks=0
make_default_activity(1/30)
function update()
    local v={}
    for key,name in pairs(sources)do v[key]=get(name)end
    for key,name in pairs(sensorNames)do v[key]=sensor(name)end
    local ok,x,y,z=pcall(function()return sensors.getSelfVelocity()end)
    if ok then v.vx=x;v.vz=z end
    local f=Model.frame(v);publish(f)
    -- Bounded, read-only qualification samples, no debug-mode dependency.
    logTicks=logTicks+1
    if logTicks==30 and type(log)=='table'then
        log.write('AH6LMFD_FLT',log.INFO,string.format('live IAS=%s ALT=%s HDG=%s TRQ=%s TOT=%s N1=%s %s %s FUEL=%s ATT=%d EFM=%s',
            f.IAS,f.ALT,f.HDG,f.TRQ,f.TOT,f.N1,f.N2,f.NR,f.FUEL,f.ATT_VALID,tostring(v.revision)))
    end
end
need_to_be_closed=false
