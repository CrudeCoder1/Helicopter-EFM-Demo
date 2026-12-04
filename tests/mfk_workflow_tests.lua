-- Pure Lua only: actual validators, grid math, state, workflow and catalogue.
local root=AH6L_TEST_ROOT or'./'
local base=root..'Cockpit/Scripts/Modern/'
local Scratch=dofile(base..'scratchpad.lua')
local Entry=dofile(base..'entry.lua')
local Coord=dofile(base..'coordinates.lua')
local Text=dofile(base..'clipboard_text.lua')
local N=dofile(base..'navigation.lua')
local Plan=dofile(base..'flight_plan.lua')
local Catalogue=dofile(base..'nav_catalogue.lua')
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function near(a,b)assert(math.abs(a-b)<2e-5)end -- formatted UTM rounds to metres
local pad=Scratch.new()
assert(not pad:visible())
pad:key('A');pad:key('C');pad:key('LEFT');pad:key('B');eq(pad.text,'ABC')
assert(pad:visible())
pad:key('RTN');pad:key('ENT');eq(pad.text,'ABC');eq(pad.cursor,2)
pad:key('DEL');eq(pad.text,'');assert(pad.delete)
eq(pad:display(),'DEL') -- Mode indication, not a usage tutorial.
assert(pad:visible())
pad:key('DEL');assert(not pad.delete)
assert(not pad:visible())
pad:key('DEL');pad:key('CLR');eq(pad.text,'');assert(not pad.delete)
assert(not pad:visible());eq(pad.error,'')
assert(not pad:apply(function()error('empty pad must not write')end));eq(pad.error,'');assert(not pad:visible())
pad:paste(string.rep('A',Scratch.MAX));local revision=pad.revision
assert(not pad:paste('B'));eq(#pad.text,Scratch.MAX);eq(pad.revision,revision)
assert(not pad:paste('\0'));eq(#pad.text,Scratch.MAX)
assert(#pad:display()<=Scratch.COLUMNS+3)
pad:clear();pad:paste('AB');pad:key('LEFT');assert(pad:paste('12'));eq(pad.text,'A12B')
pad:invalidate('LOST');assert(not pad:apply(function()error('must not apply')end))
pad:key('CLR');assert(not pad.fault)

local state=Plan.attach(N.new())
local ui=dofile(base..'nav_workflow.lua')(Entry,Coord,Text).new(state,pad)
local function convert(lat,lon)return lat*100,lon*100 end
ui:availability(1,true,1);ui:availability(2,true,1)
ui:newPoint(1);ui:newPoint(2)
pad:paste('ALPHA');assert(ui:field(2,1));eq(ui.heads[2].form.values[1],'ALPHA');eq(pad.text,'')
eq(ui.heads[1].form.values[1],nil);eq(#state.route,0)
pad:paste('91');assert(not ui:field(1,2));eq(pad.text,'91');eq(ui.heads[1].form.values[2],nil)
pad:key('CLR');pad:paste('N 13 30.000');assert(ui:field(1,2));near(ui.heads[1].form.values[2],13.5)
pad:paste('E 144 45.000');assert(ui:field(1,3));near(ui.heads[1].form.values[3],144.75)
pad:paste('FIRST');assert(ui:field(1,1));pad:paste('120');assert(ui:field(1,4))
pad:paste('BAD;NAME');assert(not ui:field(1,1));eq(ui.heads[1].form.values[1],'FIRST');eq(pad.text,'BAD;NAME')
pad:key('CLR');pad:key('DEL');assert(ui:field(1,4));eq(ui.heads[1].form.values[4],nil);assert(not pad.delete)
assert(not ui:field(1,1));eq(ui.heads[1].form.values[1],'FIRST') -- one-shot only
pad:key('CLR');pad:paste('0');assert(ui:field(1,4));eq(ui.heads[1].form.values[4],0)
ui:store(1,convert);eq(#state.route,1);eq(state.selected,0)
local original=state.route[1]
ui:newPoint(1,original);pad:paste('99');ui:store(1,convert)
eq(state.route[1],original);assert(ui.heads[1].form.error~='')
pad:key('CLR');ui:button(1,'R4');eq(ui.heads[1].form.mode,'UTM')
local utm=assert(Coord.formatUTM(13.5,144.75));pad:paste(utm);assert(ui:field(1,2))
near(ui.heads[1].form.values[2],13.5);near(ui.heads[1].form.values[3],144.75)
ui:button(1,'R4');eq(ui.heads[1].form.mode,'MGRS')
local mgrs=assert(Coord.formatMGRS(13.5,144.75))
pad:paste(mgrs);assert(ui:field(1,2));eq(ui.heads[1].form.positionResolution,1)
pad:paste('54P UQ 1234 5678');assert(ui:field(1,2));eq(ui.heads[1].form.positionResolution,10)
local lat,lon=ui.heads[1].form.values[2],ui.heads[1].form.values[3]
pad:paste('54P UQ 123 5678');assert(not ui:field(1,2));eq(ui.heads[1].form.values[2],lat);eq(ui.heads[1].form.values[3],lon)
pad:key('CLR');pad:key('DEL');assert(not ui:field(1,3));assert(not pad.delete);eq(ui.heads[1].form.values[2],lat)
pad:key('DEL');assert(ui:field(1,2));eq(ui.heads[1].form.values[2],nil);eq(ui.heads[1].form.values[3],nil)
eq(ui.heads[1].form.positionResolution,nil);eq(ui.heads[1].form.positionReference,nil)
ui:store(1,convert);eq(state.route[1],original)
pad:paste('KEEP');ui:home(1,'FLT');eq(pad.text,'KEEP');eq(ui.heads[1].form,nil)
ui:home(1,'HSD');ui.heads[1].page='LIST'
pad:key('DEL');ui:button(1,'L3');assert(not pad.delete);eq(#state.route,1)
pad:key('DEL');ui:button(1,'R4');eq(ui.heads[1].page,'CONFIRM');eq(#state.route,1)
ui:button(1,'L5');eq(#state.route,1) -- retain explicit record confirmation

local params={AH6LTGP_INSTALLED=1,AH6LCAMERA_LASER_CODE=1688}
local sent={}
local sys=dofile(base..'systems.lua').new({scratch=pad,get=function(k)return params[k]or 0 end,
    set=function(k,v)params[k]=v end,laser=function(code)sent[#sent+1]=code;return true end})
sys:visible(1,'FUEL',true);sys:visible(2,'LSR',true)
pad:clear();pad:paste('120.5');sys:button(1,'L1');eq(sys.reserve,120.5);eq(pad.text,'')
pad:paste('999');sys:button(1,'L1');eq(sys.reserve,120.5);eq(pad.text,'999')
pad:key('CLR');pad:paste('30');sys:button(1,'L2');eq(sys.reserveMode,'MIN');eq(sys.reserve,30)
pad:key('DEL');sys:button(1,'L2');eq(sys.reserve,0);assert(not pad.delete)
pad:paste('80');sys:key('ENT');eq(sys.reserve,0);eq(pad.text,'80')
pad:key('CLR');pad:paste('1687');sys:button(2,'L1');eq(sent[1],1687);eq(pad.text,'')
pad:key('DEL');sys:button(2,'L1');eq(#sent,1);assert(not pad.delete);assert(pad.error:find('CANNOT'))
pad:paste('1999');sys:button(2,'L1');eq(#sent,1);eq(pad.text,'1999')
pad:clear();pad:paste('1688');params.AH6LTGP_INSTALLED=0;sys:button(2,'L1');eq(#sent,1);eq(pad.text,'1688')
params.AH6LTGP_INSTALLED=1;sys:visible(2,'LSR',false);sys:button(2,'L1');eq(#sent,1)
pad:clear();pad:key('DEL');sys:button(1,'L3');assert(not pad.delete);eq(sys.reserve,80)

-- Use the actual classification/list backend, with only terrain data injected.
local points={}
for i,kind in ipairs({'A','A','V','D','T','N'})do
    points[i]={id=i,source_id=i,kind=kind,label='FAC'..i,name='FACILITY '..i,x=i*100,z=0,lat=13,lon=144,ground_height=0}
end
local cat=Catalogue.new({facilities=function()return points,'OK'end,
    call=function()return{[2]={isHeliport=true}}end})
ui=dofile(base..'nav_plan_workflow.lua').attach(ui,state,dofile(base..'hsi_guidance.lua'),Catalogue,
    {catalogue=function()return cat end,own=function()return{x=0,z=0}end})
ui:home(1,'HSD');ui:button(1,'SETUP');ui:button(1,'L5');eq(ui.heads[1].page,'FAC')
pad:clear()
for i=1,#Catalogue.FILTERS do
    local count,selected=#state.route,state.selected
    if i>1 then ui:button(1,'R1')end
    eq(ui:frame(1).PAGE_ID,7);eq(ui.heads[1].page,'FAC');eq(ui.heads[1].facFilter or 1,i)
    eq(ui:frame(1).L5,'SEARCH')
    local rows=cat:list({x=0,z=0},i);eq(#rows,i==1 and 6 or 1)
    if i>1 then eq(rows[1].point.navKind,Catalogue.FILTERS[i])end
    assert(ui:frame(1).TARGET_NAME:find('FILTER '..Catalogue.FILTERS[i],1,true))
    eq(#state.route,count);eq(state.selected,selected)
end
eq(ui.heads[2].facFilter,nil) -- independent head filters
pad:paste('HELD');ui:button(1,'R1');eq(ui.heads[1].facFilter,1);eq(pad.text,'HELD');eq(ui.heads[1].page,'FAC')
pad:clear()
points[1].name='ALPHA (EAST)';points[2].name='Alpha   Pad';points[3].name='100% BEACON'
eq(Catalogue.searchQuery('  alpha   pad  '),'ALPHA PAD')
assert(not Catalogue.searchQuery('FAC3\nBAD'));assert(not Catalogue.searchQuery(string.rep('A',257)))
eq(#cat:list(nil,1,'('),1);eq(#cat:list(nil,1,'%'),1);eq(#cat:list(nil,1,'.'),0) -- literal, not Lua patterns
eq(#cat:list(nil,1,'alpha pad'),1);eq(#cat:list(nil,1,'fac3'),1)
local count,selected,revision=#state.route,state.selected,state.planRevision
pad:paste('  alpha  ');ui:button(1,'L5');eq(pad.text,'');assert(not pad:visible())
eq(ui.heads[1].facSearch,'ALPHA');eq(ui.heads[1].page,'FAC');eq(ui.heads[1].facBrowse,1)
assert(ui:frame(1).TARGET_NAME:find('2 FOUND',1,true));assert(ui:frame(1).TARGET_NAME:find('FIND ALPHA',1,true))
ui:button(1,'R1');eq(ui.heads[1].facFilter,2);eq(ui.heads[1].facSearch,'ALPHA')
assert(ui:frame(1).TARGET_NAME:find('1 FOUND',1,true))
ui:button(1,'R1');eq(ui.heads[1].facFilter,3);assert(ui:frame(1).TARGET_NAME:find('1 FOUND',1,true))
ui:button(1,'R1');eq(ui.heads[1].facFilter,4);assert(ui:frame(1).FACILITY_NAME:find('NO MATCHING'))
ui:button(1,'R3');eq(#state.route,count) -- no result cannot be stored
ui:button(1,'L5');eq(ui.heads[1].facSearch,'');eq(ui.heads[1].facFilter,4)
assert(ui:frame(1).TARGET_NAME:find('1 FOUND',1,true)) -- empty search clears query, not type
pad:paste('fac3');ui:button(1,'L5');eq(ui.heads[1].facSearch,'FAC3');eq(pad.text,'')
pad:paste('FAC3\nBAD');ui:button(1,'L5');eq(ui.heads[1].facSearch,'FAC3');eq(pad.text,'FAC3\nBAD')
pad:clear();pad:invalidate('LOST');ui:button(1,'L5');eq(ui.heads[1].facSearch,'FAC3');assert(pad.fault)
pad:clear();pad:paste('    ');ui:button(1,'L5');eq(ui.heads[1].facSearch,'');eq(pad.text,'')
pad:paste('FAC3');ui:button(1,'L5')
ui:home(2,'HSD');ui:button(2,'SETUP');ui:button(2,'L5');pad:paste('pad');ui:button(2,'L5')
eq(ui.heads[2].facSearch,'PAD');eq(ui.heads[2].facFilter,nil);eq(ui.heads[1].facSearch,'FAC3')
eq(ui.heads[1].facFilter,4);eq(#state.route,count);eq(state.selected,selected);eq(state.planRevision,revision)
ui:button(1,'R6');ui:button(1,'L5');eq(ui.heads[1].facSearch,'FAC3');eq(ui.heads[1].facFilter,4) -- persist on reopen
ui:button(1,'R3');eq(#state.route,count+1);eq(state.selected,selected) -- explicit store only
local saved=cat.points;cat.points={};assert(ui:frame(1).FACILITY_NAME:find('NO MATCHING'));cat.points=saved
ui:home(1,'HSD');ui:button(1,'R5');local draft=ui.heads[1].planEdit
ui:button(1,'R1');ui:button(1,'R1');eq(ui.heads[1].page,'FAC')
ui:button(1,'R1');eq(ui.heads[1].page,'FAC');eq(ui.heads[1].planEdit,draft)
pad:key('DEL');ui:button(1,'L5');assert(not pad.delete);eq(ui.heads[1].facSearch,'');eq(ui.heads[1].planEdit,draft)
ui:button(1,'R5');eq(ui.heads[1].page,'FPL');eq(ui.heads[1].planEdit,draft);eq(#draft.rows,1)
eq(state.selected,selected);eq(state.planRevision,revision)
print('MFK fields/grid/systems, record protection, cycling facility types and literal per-head search passed')
