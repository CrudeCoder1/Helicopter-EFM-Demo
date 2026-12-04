-- Exercise the documented pilot workflows against real pure Lua modules.
-- No simulator globals, native DLLs, firmware claims or disk persistence.
local root = AH6L_TEST_ROOT or "./"
local scripts = root.."Cockpit/Scripts/"
local N = dofile(scripts.."ARGUS7000/core/NavigationMath.lua")
local Navigation = dofile(scripts.."ARGUS7000/core/ArgusNavigation.lua")
local Presentation = dofile(scripts.."ARGUS7000/core/NavigationPresentation.lua")
local Receiver = dofile(scripts.."TNL3100/core/TrimbleReceiver.lua")
local chooseADF = dofile(scripts.."Radios/ADFSource.lua")
local checks = 0
local function check(value, message) checks=checks+1; assert(value, message) end
local function route()
    return {{x=0,z=0,label="HOME",id="r1"}, {x=1000,z=0,label="WPT2",id="r2"},
        {x=2000,z=0,label="WPT3",id="r3"}}
end
local function tap(nav, key) nav:button(key,1); nav:button(key,0) end
local function chord(nav, key)
    nav:button("AUX",1); tap(nav,key); nav:button("AUX",0)
end
local nav = Navigation.new(N,route(),{})
check(nav.mode==1 and nav.range==2 and nav.source=="GPS" and nav.autoSequence and nav.active==2,"ARGUS defaults")
check(Navigation.new(N,{route()[1]},{}).active==1,"Single-point route")
nav:button("AUX",1);nav:tick(3,true);nav:button("AUX",0)
check(nav.menu,"Hold AUX 3s opens menu")
chord(nav,"DEP");check(nav.timeMode=="ETE","Menu AUX+DEP time mode")
chord(nav,"ARR");check(nav.timeScope=="ROUTE","Menu AUX+ARR route scope")
chord(nav,"ENR");check(not nav.radioOverlay,"Menu AUX+ENR radio overlay off")
chord(nav,"ENR");check(nav.radioOverlay,"Menu AUX+ENR radio overlay on")
tap(nav,"ARR");check(nav.source=="TACAN","Menu ARR source")
nav:button("ARR",1);nav:tick(1,true);nav:button("ARR",0)
check(not nav.autoSequence and nav.source=="TACAN","ARR hold toggles AUTO without changing source")
tap(nav,"AUX");check(not nav.menu,"AUX returns to map")
for i=1,3 do tap(nav,"AUX");nav:tick(.1,true) end
check(nav.menu,"Triple AUX opens menu")
tap(nav,"DEP");check(nav.active==1 and nav.sequenceHoldUntil>nav.now,"Manual previous / grace period")
tap(nav,"ENR");check(nav.active==2,"Manual next")
tap(nav,"AUX")
nav.mode,nav.range,nav.autoRange=1,2,false
tap(nav,"ENR");check(nav.range==5,"Active ENR tap zooms out")
nav:button("ENR",1);nav:tick(.5,true);nav:button("ENR",0)
check(nav.range==2,"Active ENR hold zooms in")
nav.mode,nav.range=0,40;tap(nav,"DEP");check(nav.mode==3,"DEP beyond 40 enters PLAN")
nav.mode,nav.range=1,240;tap(nav,"ENR");check(nav.autoRange,"ENR beyond 240 AUTO range")
nav.mode,nav.range,nav.autoRange=2,2,false;tap(nav,"ARR")
check(nav.autoRange,"ARR below 2 AUTO range")

-- Facility inspection changes center/INFO only, never active route/source.
nav = Navigation.new(N,route(),{})
local field={x=500,z=500,label="FIELD",id="a1",runways={}}
nav.visibleFacilities={{facility=field}}
local original=nav.route
chord(nav,"DEP");check(nav.selected==field,"Select visible facility")
chord(nav,"ENR");check(nav.info and nav.infoPage==1,"Open INFO")
chord(nav,"ENR");chord(nav,"ENR");check(nav.infoPage==3,"Cycle INFO plan view")
tap(nav,"ARR");check(nav.arrCenter==field and nav.mode==2 and not nav.info,"ARR centers inspected field")
check(nav.route==original and nav.active==2 and nav.source=="GPS","Inspection does not retask GPS")
tap(nav,"DEP");check(nav.arrCenter==nil,"DEP leaves field-centered ARR")
chord(nav,"ENR");nav:button("AUX",1);nav:button("ENR",1);nav:tick(1,true)
nav:button("ENR",0);nav:button("AUX",0);check(not nav.info,"Long AUX+ENR closes INFO")
nav:tap("EMER");check(nav.message=="EMER NOT IMPLEMENTED","No implemented emergency page")

-- One approached capture, then final-point hold; menus/TCN prevent advancement.
nav=Navigation.new(N,route(),{})
local own={x=700,z=0,valid=true,speed=50,track=0,heading=0,magOffset=0}
check(not nav:updateSequence(own,0),"Capture first sample")
own.x=800;check(nav:updateSequence(own,1) and nav.active==3,"Approaching capture advances one")
check(not nav:updateSequence(own,2) and nav.active==3 and nav.sequenceStatus=="FINAL WPT","Final never wraps")
nav=Navigation.new(N,route(),{});nav.menu=true;nav:updateSequence(own,0)
check(nav.sequenceStatus=="MENU PAUSE","ARGUS menu pauses AUTO")
nav.menu=false;nav.source="TACAN";nav:updateSequence(own,0)
check(nav.sequenceStatus=="TCAN PAUSE","TACAN main guidance pauses AUTO")
local timing=Presentation.time({valid=true,speed=185.2},{valid=true,distance=10},86350,"ETA")
check(timing.ete==100 and timing.day==1 and timing.eta==50,"ETA rollover / distance over groundspeed")
check(Presentation.time({valid=true,speed=0},{valid=true,distance=10},0,"ETE").text=="--:--:--","Low-speed time invalid")

-- Metadata selection, never an available-signal competition.
local metadata={ARC182_DF_SELECTED=0,ARC210_DF_SELECTED=1,AH6L_ICS_SELECTED_DEVICE=18}
local function get(name)return metadata[name] or 0 end
local id,selected,prefix=chooseADF(get)
check(id==24 and selected and prefix=="ARC210_","Sole ARC-210 ADF")
metadata.ARC182_DF_SELECTED=1
id=chooseADF(get);check(id==18,"Both DF: non-210 ICS chooses ARC-182")
metadata.AH6L_ICS_SELECTED_DEVICE=24
id=chooseADF(get);check(id==24,"Both DF: ARC-210 ICS chooses ARC-210")
metadata.ARC182_DF_SELECTED=0;metadata.ARC210_DF_SELECTED=0
id,selected=chooseADF(get);check(not selected,"No DF gives TACAN pointer selection")

local function receiver()
    local state=Navigation.new(N,route(),{})
    local r=Receiver.new(N,state,{point=function(lat,lon)return {x=lat*1000,z=lon*1000,lat=lat,lon=lon}end})
    r:power(true);r:importMission(state.route)
    r:tick(.1,{x=700,z=0,lat=41.5,lon=44.25,valid=true,speed=50,track=0,heading=0,magOffset=0})
    return r,state
end
local r,state=receiver()
check(#r.users==3 and r.users[1].label=="HOME","Mission USER snapshots")
local old=state.route
r:tap("WPT");check(r.category==4,"WPT starts USER")
for _,category in ipairs({5,1,2,3,4})do r:tap("WPT");check(r.category==category,"WPT category order")end
r:tap("DCT");check(r.preview and state.route==old,"DCT first is preview only")
r:turn("INNER",1);check(not r.preview and state.route==old,"Knob cancels preview without retasking")
r:tap("DCT");r:tap("NAV");check(state.route==old,"NAV aborts preview")
r:tap("WPT");r:tap("DCT");r:tap("DCT")
check(#state.route==2 and state.route[1].label=="FROM" and state.active==2,"Second DCT direct route")

-- Present-position and coordinate entry, accepting both coordinates together.
r,state=receiver();r:tap("CALC");r:tap("ENT")
check(r.edit.id=="U0001" and r.edit.stage=="NAME","Present-position suggested name")
r:tap("ENT");check(r.edit.stage=="METHOD" and r.edit.method==1,"Select PRESENT POS method")
r.own.lat=42;r:tap("ENT")
check(#r.users==4 and r.users[4].lat==42 and state.active==2,"Present position sampled on confirmation")
r:tap("WPT");r:chooseUser(false);r:tap("ENT");r:tap("ENT");r:turn("INNER",1);r:tap("ENT")
check(r.edit.stage=="COORD","New LAT/LON point")
for i=1,4 do r:turn("OUTER",1) end
r:turn("INNER",1);r:tap("ENT")
check(#r.users==5 and r.users[5].lat==42 and r.users[5].lon==-44.25,"Outer selects longitude / inner flips hemisphere / ENT saves both")
local users=r.users;local count=#users
r:power(false);r:power(true);check(r.users==users and #r.users==count,"Power cycle retains saved users")

-- Build a two-point stored plan, save without activation, then explicitly fly it.
r,state=receiver();old=state.route
r:tap("FPL");check(r.planIndex==0,"FPL opens ACTIVE")
r:turn("INNER",1);r:tap("ENT");check(r.draft and #r.draft.route==0,"ADD NEW draft")
r:tap("ENT");r:tap("ENT") -- Select first route point, accept.
r:tap("ENT");r:turn("INNER",1);r:tap("ENT") -- Select next point, accept.
check(#r.draft.route==2 and state.route==old,"Draft does not replace active route")
r:tap("FPL");check(#r.plans==1 and not r.draft and state.route==old,"FPL stores, not activates")
r:tap("DCT");check(r.preview and state.route==old,"FPL DCT previews")
r:tap("DCT");check(state.active==2 and #state.route==2 and state.route~=old,"Second DCT activates plan at point 2")
local flown=state.route
r:tap("FPL");r:tap("ENT");r:tap("ENT")
check(r.draft and r.draft.index==2 and state.route==flown,"ACTIVE edit makes stored-copy draft")
r:tap("FPL");check(#r.plans==2 and state.route==flown,"Save active copy without retasking")
r:tap("NAV");r:tap("FPL");r:tap("ENT");r:tap("FPL");r:tap("ENT")
check(r.notice=="EDIT STORED COPY" and state.route==flown,"Cannot reverse ACTIVE")
r:tap("NAV");r:tap("FPL");r:turn("INNER",1);r:tap("ENT");r:tap("FPL");r:tap("ENT")
check(r.plans[1][1].label=="WPT2" and state.route==flown,"Reverse stored plan without changing active snapshot")
local plans=r.plans;r:power(false);r:power(true)
check(r.plans==plans and #plans==2,"Power cycle retains stored plans")
local fresh=Receiver.new(N,Navigation.new(N,route(),{}),{})
check(#fresh.users==0 and #fresh.plans==0,"New receiver has no persistent user/plan memory")
check(Receiver.MAX_USERS==100 and Receiver.MAX_PLANS==20 and Receiver.MAX_POINTS==64,"Documented DCS limits")
print("Navigation kneeboard workflows: "..checks.." pure-Lua assertions passed")
