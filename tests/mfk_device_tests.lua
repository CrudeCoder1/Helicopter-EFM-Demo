-- Executes the actual physical producer, NAV controller and clipboard bridge.
-- Only DCS/native/environment calls are mocked. No simulator/profile/file writes.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local params,owners,rootCalls={},{},{}
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function contains(s,part)assert(type(s)=='string'and s:find(part,1,true),tostring(s)..' lacks '..part)end
local clock=0
local function context(path,owner,clipboardOn)
    local e=setmetatable({},{__index=_G});e._G=e
    e.LockOn_Options={script_path=path}
    e.dofile=function(name)return assert(setfenv(assert(loadfile(name)),e))()end
    e.get_param_handle=function(name)
        return{get=function()local v=params[name];if v==nil then return 0 end;return v end,
            set=function(_,v)
                -- Match the native binding's numeric-looking-string coercion.
                params[name]=type(v)=='string'and tonumber(v)or v;owners[name]=owner
            end}
    end
    e.GetSelf=function()return{listen_command=function()end}end
    e.make_default_activity=function()end
    e.get_aircraft_type=function()return'AH-6L'end
    e.get_aircraft_property_or_nil=function()return true end
    e.get_plugin_option_value=function()return clipboardOn end
    e.get_model_time=function()return clock end
    e.get_base_data=function()return{
        getSelfCoordinates=function()return 0,100,0 end,getSelfVelocity=function()return 0,0,0 end,
        getHeading=function()return 0 end,getMagneticHeading=function()return 0 end}end
    e.get_mission_route=function()return{{x=10000,y=10000,name='MISSION',alt=100,alt_type='BARO'}}end
    e.get_terrain_related_data=function(kind)
        if kind=='Airdromes'then return{
            [1]={display_name='ALPHA FIELD',code='AAAA',reference_point={x=1300,y=14400}},
            [2]={display_name='BRAVO PAD',code='BBBB',isHeliport=true,reference_point={x=1350,y=14450}}}end
    end
    e.require=function(name)
        eq(name,'terrain')
        return{convertLatLonToMeters=function(lat,lon)return lat*100,lon*100 end,
            convertMetersToLatLon=function(x,z)return x/100,z/100 end}
    end
    e.GetDevice=function(id)
        eq(id,20)
        return{performClickableAction=function(_,cmd,value)
            rootCalls[#rootCalls+1]={cmd,value}
            if value~=1 then return end
            local spec=e.dofile(scripts..'MFDL/layout.lua')
            for page,commands in pairs(spec.page_commands)do
                for side,c in ipairs(commands)do if cmd==c then params['AH6LMFD_'..(side==1 and'PILOT'or'COPILOT')..'_PAGE']=({FLT=2,TGP=0,HSD=1})[page]end end
            end
        end}
    end
    return e
end
params.DC_Bus_Voltage=28
for _,side in ipairs({'PILOT','COPILOT'})do
    params['AH6LMFD_'..side..'_POWER']=1;params['AH6LMFD_'..side..'_UNFOLDED']=1
    params['AH6LMFD_'..side..'_PAGE']=1
end
local producer=context(root..'Cockpit/MFK/','KEYPAD',true)
producer.dofile(root..'Cockpit/MFK/device.lua')
local nav=context(scripts,'NAV',true)
nav.dofile(scripts..'Modern/nav_device.lua')
local bridge=context(scripts,'CLIPBOARD',true)
bridge.dofile(scripts..'MFDL/clipboard_device.lua')
local function tick()
    clock=clock+.05;producer.update();nav.update()
end
tick();tick()
eq(owners.AH6LMFK_AVAILABLE,'KEYPAD');eq(owners.AH6LMFK_SCRATCH_AVAILABLE,'NAV')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
for _,side in ipairs({'PILOT','COPILOT'})do
    eq(params['AH6LMFK_'..side..'_STATUS'],'');eq(params['AH6LMFK_'..side..'_STATUS_VISIBLE'],0)
end
local keys={};for _,row in ipairs(dofile(scripts..'Modern/mfk_keys.lua'))do keys[row.id]=row end
local function key(id)
    local k=assert(keys[id]);producer.SetCommand(k.press,1);producer.SetCommand(k.release,0)
end
local function typeText(text)for char in text:gmatch('.')do key(char==' 'and'SPC'or char=='.'and'DOT'or char=='-'and'MINUS'or char)end end
local layout=dofile(scripts..'MFDL/layout.lua')
local function click(side,keyName)
    for i,row in ipairs(layout.controls)do
        if row.key==keyName then
            local cmd=layout.semantic_base+(side-1)*#layout.controls+i
            nav.SetCommand(cmd,1);nav.SetCommand(cmd,0);return
        end
    end
    error('No key '..keyName)
end
local function frame(side,field)return params['AH6LNAV_'..(side==1 and'PILOT'or'COPILOT')..'_'..field]end
local function newPoint(side)click(side,'B3');click(side,'R1');click(side,'L1');eq(frame(side,'PAGE_ID'),3)end

-- Idle stays unobstructed on every main page; input/clipboard readiness is NOT
-- gated by visibility, so the first character/paste still works while hidden.
for _,page in ipairs({'B1','B2','B3'})do
    click(1,page);tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
    eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
end
typeText('A');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('CLR');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
params.DC_Bus_Voltage=0;tick();params.DC_Bus_Voltage=28;tick();tick()
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0) -- Idle power cycle is silent.

-- Characters are accepted before any field/page is selected; click drains queue.
typeText('ALPHA');newPoint(1);click(1,'L1');eq(frame(1,'FIELD1'),'ALPHA');eq(params.AH6LMFK_SCRATCH,'SP _')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
click(1,'L1');eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
typeText('13.5');click(1,'L2');eq(frame(1,'FIELD2'),'=13.5')
typeText('144.75');click(1,'L3');eq(frame(1,'FIELD3'),'=144.75')
typeText('120');key('RTN');tick();eq(frame(1,'FIELD4'),'---');contains(params.AH6LMFK_SCRATCH,'120')
click(1,'L4');eq(frame(1,'FIELD4'),'=120');eq(params.AH6LMFK_SCRATCH,'SP _')
eq(frame(1,'INIT_DATABASE'),'1 POINTS');click(1,'R5');eq(frame(1,'INIT_DATABASE'),'2 POINTS')

-- The other head can receive the same buffer, without exclusive focus.
typeText('BRAVO');newPoint(2);click(2,'L1');eq(frame(2,'FIELD1'),'BRAVO');eq(params.AH6LMFK_SCRATCH,'SP _')
typeText('999');click(2,'L2');eq(frame(2,'FIELD2'),'---');contains(params.AH6LMFK_SCRATCH,'999')
contains(params.AH6LMFK_COPILOT_STATUS,'-89.9 TO 89.9')
eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
key('CLR');typeText('12');tick();eq(params.AH6LMFK_COPILOT_STATUS,'');eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,0)
click(2,'L2');eq(frame(2,'FIELD2'),'=12')
key('DEL');tick();eq(params.AH6LMFK_DELETE,1);eq(params.AH6LMFK_SCRATCH,'DEL');eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,0)
click(2,'L2');eq(frame(2,'FIELD2'),'---');eq(params.AH6LMFK_DELETE,0)
typeText('PERSIST');click(2,'B1');tick();contains(params.AH6LMFK_SCRATCH,'PERSIST')
click(2,'B2');tick();contains(params.AH6LMFK_SCRATCH,'PERSIST');eq(params.AH6LMFK_SCRATCH_AVAILABLE,1)
key('DEL');click(2,'B3');eq(params.AH6LMFK_DELETE,0)
key('DEL');tick();nav.SetCommand(layout.cancel_commands[2],1);eq(params.AH6LMFK_DELETE,0)

-- Actual FLT menu routing uses the same pad; no former ENT-submit/modal focus.
click(1,'B1');key('CLR');typeText('FLT');tick()
eq(params.AH6LMFK_SCRATCH,'SP FLT_');eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH,'DEL');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('CLR');tick()
click(1,'B1');click(1,'B4');click(1,'L2')
key('CLR');typeText('123');click(1,'L1');eq(params.AH6LSYS_RESERVE,'RSV 123.0 LB');eq(params.AH6LMFK_SCRATCH,'SP _')
key('DEL');click(1,'L1');eq(params.AH6LSYS_RESERVE,'RSV 0.0 LB');eq(params.AH6LMFK_DELETE,0)
typeText('30');key('RTN');tick();eq(params.AH6LSYS_RESERVE,'RSV 0.0 LB')
click(1,'L2');eq(params.AH6LSYS_RESERVE,'RSV 30.0 MIN');eq(params.AH6LMFK_SCRATCH,'SP _')
click(1,'B4');click(1,'L4');params.AH6LTGP_INSTALLED=1;params.AH6LCAMERA_LASER_CODE=1688
typeText('1687');local before=#rootCalls;click(1,'L1')
eq(#rootCalls,before+1);eq(rootCalls[#rootCalls][1],3991);eq(rootCalls[#rootCalls][2],1687)
key('DEL');click(1,'L1');eq(#rootCalls,before+1);eq(params.AH6LMFK_DELETE,0)

-- Physical duplicate/packed press and independent release semantics stay intact.
key('CLR');tick();local k=keys.A;local seq=params.AH6LMFK_KEY_SEQ
producer.SetCommand(k.press,1);producer.SetCommand(k.press,1);eq(params.AH6LMFK_KEY_SEQ,seq+1)
producer.SetCommand(k.release,0);producer.SetCommand(k.press,100.375);eq(params.AH6LMFK_KEY_SEQ,seq+2)
producer.SetCommand(k.release,0);tick();eq(params.AH6LMFK_SCRATCH,'SP AA_')

-- Paste is opt-in, scratchpad scoped, atomic and never an implicit transfer.
key('CLR');tick();tick()
local token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK');contains(token,'MFK:SP:')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'Charlie'));tick();contains(params.AH6LMFK_SCRATCH,'CHARLIE')
eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
newPoint(2);eq(frame(2,'FIELD1'),'---');click(2,'L1');eq(frame(2,'FIELD1'),'CHARLIE')
assert(not bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'STALE'))
key('CLR');tick();tick();token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'LATE'));key('A');tick();eq(params.AH6LMFK_SCRATCH,'SP A_')
key('CLR');tick();tick();token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,string.rep('B',257)));tick();eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'MAX 256')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,1) -- Error survives without blank pad.
local disabled=context(scripts,'DISABLED',false)
disabled.dofile(scripts..'MFDL/clipboard_device.lua');eq(disabled.AH6L_CLIPBOARD_CONTEXT('MFK'),'')
assert(not disabled.AH6L_CLIPBOARD_DELIVER('MFK',token,'NO'))

-- One visible head keeps the shared buffer. With neither available, discard it
-- and invalidate captured clipboard requests (including after power returns).
key('CLR');typeText('KEEP');tick();params.AH6LMFD_PILOT_UNFOLDED=0;tick();contains(params.AH6LMFK_SCRATCH,'KEEP')
token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK');params.AH6LMFD_COPILOT_UNFOLDED=0
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'OLD'));tick()
eq(params.AH6LMFK_SCRATCH,'SP _');eq(params.AH6LMFK_SCRATCH_AVAILABLE,0);eq(params.AH6LMFK_AVAILABLE,1)
eq(bridge.AH6L_CLIPBOARD_CONTEXT('MFK'),'')
typeText('OFF');tick();params.AH6LMFD_COPILOT_UNFOLDED=1;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
assert(not bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'OLD'))
key('CLR');typeText('POWER');tick();params.DC_Bus_Voltage=0;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
eq(params.AH6LMFK_AVAILABLE,0);params.DC_Bus_Voltage=28;tick();tick()
newPoint(2)

-- Overflow, missing/torn/invalid packets and sequence rollback fail closed.
key('CLR');tick();typeText(string.rep('A',16));tick();contains(params.AH6LMFK_SCRATCH,string.rep('A',16))
key('CLR');tick();typeText(string.rep('B',17));click(2,'L1');eq(frame(2,'FIELD1'),'---');eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'INPUT LOST')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,1)
key('CLR');typeText('RECOVER');click(2,'L1');eq(frame(2,'FIELD1'),'RECOVER')
key('A');local slot='AH6LMFK_Q'..((params.AH6LMFK_KEY_SEQ-1)%16+1)..'_'
params[slot..'SEQ']=-1;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'INPUT LOST')
key('CLR');tick();key('B');slot='AH6LMFK_Q'..((params.AH6LMFK_KEY_SEQ-1)%16+1)..'_'
params[slot..'KEY']='BOGUS';tick();contains(params.AH6LMFK_COPILOT_STATUS,'PACKET INVALID')
key('CLR');tick()

-- Real bezel routing drains search characters before SEARCH; no filter subpage.
params.AH6LMFD_PILOT_UNFOLDED=1;tick()
click(2,'B3');click(2,'R1');click(2,'L5');eq(frame(2,'PAGE_ID'),7)
contains(frame(2,'TARGET_NAME'),'2 FOUND')
typeText('ALPHA');click(2,'L5');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'FIND ALPHA')
contains(frame(2,'TARGET_NAME'),'1 FOUND');eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
click(2,'R1');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'FILTER AIRPORT');contains(frame(2,'TARGET_NAME'),'FIND ALPHA')
click(2,'R1');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'0 FOUND')
click(2,'L5');contains(frame(2,'TARGET_NAME'),'FILTER HELIPORT');contains(frame(2,'TARGET_NAME'),'1 FOUND')
assert(not frame(2,'TARGET_NAME'):find('FIND',1,true))
typeText('BBBB');click(2,'L5');contains(frame(2,'TARGET_NAME'),'FIND BBBB');contains(frame(2,'ROW1'),'BBBB')
click(1,'B3');click(1,'R1');click(1,'L5');contains(frame(1,'TARGET_NAME'),'FILTER ALL');contains(frame(1,'TARGET_NAME'),'2 FOUND')
assert(not frame(1,'TARGET_NAME'):find('FIND',1,true))
local current=params.AH6LMFK_KEY_SEQ;params.AH6LMFK_KEY_SEQ=current-1;tick();contains(params.AH6LMFK_COPILOT_STATUS,'INPUT CANCELLED')
params.AH6LMFK_KEY_SEQ=current;tick();params.AH6LMFK_KEY_SEQ=0/0;tick();contains(params.AH6LMFK_COPILOT_STATUS,'SEQUENCE INVALID')
eq(owners.AH6LMFK_AVAILABLE,'KEYPAD');eq(owners.AH6LMFK_SCRATCH_AVAILABLE,'NAV')
print('Actual MFK/NAV/clipboard Lua: queue ordering, two heads/all pages, paste tokens, power/fold and input faults passed')
