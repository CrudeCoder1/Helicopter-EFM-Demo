-- Elements are allocated once. The device publishes finite, clipped coordinates
-- into fixed slots; no per-frame element creation or custom native renderer.
local width,height=GetHalfWidth(),GetHalfHeight()
local aspect=height/width
local Symbols=dofile(LockOn_Options.script_path..'ARGUS7000/core/NavigationSymbols.lua')
-- Keep the existing font/atlas. Adaptive bands fit its enlarged glyph cells
-- even on short canvases, without changing camera/FOV or navigation scaling.
local L=dofile(LockOn_Options.script_path..'ARGUS7000/core/Typography.lua').layout(width,height)
local readoutFont,headingFont,captionFont=L.readoutFont,L.headingFont,L.captionFont
local mapFont,compassFont,footerFont,panelFont=L.mapFont,L.compassFont,L.footerFont,L.panelFont
if type(get_param_handle)=='function' then get_param_handle('ARGUS_Aspect'):set(aspect) end
local green=MakeMaterial(nil,ARGUS_Green)
local function add(e,params,controllers,level,parent,opaque)
    e.parent_element=parent or 'ARGUS_root'
    e.level=level or DEFAULT_LEVEL;e.h_clip_relation=h_clip_relations.COMPARE
    e.element_params,e.controllers=addBrightness(params or {},controllers or {})
    e.use_mipfilter=true;e.additive_alpha=not opaque;e.collimated=false
    Add(e);return e
end
local function origin(name,parent,params,controllers)
    local e=CreateElement 'ceSimple';e.name=name;e.parent_element=parent
    e.element_params=params;e.controllers=controllers;Add(e);return name
end
origin('ARGUS_root',nil,{'ARGUS_Power'},{{'parameter_in_range',0,.5,1.5}})
local mapMask=CreateElement 'ceMeshPoly'
mapMask.name='ARGUS_map_clip';mapMask.parent_element='ARGUS_root'
mapMask.vertices={{-width,L.mapBottom},{-width,L.mapTop},{width,L.mapTop},{width,L.mapBottom}}
mapMask.indices=box_indices;mapMask.material=green;mapMask.isvisible=false
mapMask.level=DEFAULT_LEVEL;mapMask.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;Add(mapMask)
origin('ARGUS_map','ARGUS_root',{'ARGUS_MapVisible','ARGUS_DEP_OFFSET'},
    {{'parameter_in_range',0,.5,1.5},{'move_up_down_using_parameter',1,width}})
origin('ARGUS_map_captions','ARGUS_root',{'ARGUS_MapVisible'},{{'parameter_in_range',0,.5,1.5}})
local function text(name,value,param,x,y,align,level,parent,font,gate,low,high)
    if param and type(get_param_handle)=='function' then
        local p=get_param_handle(param)
        if type(p:get())~='string' then p:set('') end
    end
    local e=CreateElement 'ceStringPoly';e.name=name;e.material=Argus_indication_font
    e.init_pos={x*width,y*height,0};e.alignment=align or 'LeftCenter'
    e.stringdefs=font or readoutFont
    e.value=value;e.formats={'%s'}
    local params=param and {param} or {};local controllers=param and {{'text_using_parameter',0,0}} or {}
    if gate then
        params[#params+1]=gate;controllers[#controllers+1]={'parameter_in_range',#params-1,low,high}
    end
    return add(e,params,controllers,level,parent)
end
local function number(name,param,format,fallback,x,y,align,font)
    local e=CreateElement 'ceStringPoly';e.name=name;e.material=Argus_indication_font
    e.init_pos={x*width,y,0};e.alignment=align or 'LeftCenter'
    e.stringdefs=font or readoutFont;e.formats={format}
    add(e,{param},{{'parameter_in_range',0,0,1000000000},{'text_using_parameter',0,0}},DEFAULT_LEVEL)
    if fallback then
        text(name..'_missing',fallback,nil,x,y/height,align,DEFAULT_LEVEL,nil,font,param,-1.1,-.9)
    end
end
local function shape(name,vertices,indices,parent,params,controllers,level)
    local e=CreateElement 'ceMeshPoly';e.name=name;e.material=green;e.primitivetype='lines'
    e.vertices=vertices;e.indices=indices
    return add(e,params,controllers,level or WINDOW_LEVEL,parent)
end
local function stroke(name,points,lines,parent,params,controllers,level,thickness)
    local vertices,indices=Symbols.mesh(points,lines,width*(thickness or .008))
    local e=CreateElement 'ceMeshPoly';e.name=name;e.material=green
    e.primitivetype='triangles';e.vertices=vertices;e.indices=indices
    return add(e,params,controllers,level or WINDOW_LEVEL,parent)
end
stroke('ARGUS_top_rule',{{-width,L.headerBottom},{-width*.24,L.headerBottom},{width*.24,L.headerBottom},{width,L.headerBottom}},
    {0,1,2,3},nil,nil,nil,DEFAULT_LEVEL,.006)
shape('ARGUS_bottom_rule',{{-width,L.footerTop},{width,L.footerTop}},{0,1},nil,nil,nil,DEFAULT_LEVEL)
stroke('ARGUS_heading_box',{{-width*.24,.99*height},{width*.24,.99*height},{width*.24,L.headerBottom+width*.015},{-width*.24,L.headerBottom+width*.015}},
    {0,1,1,2,2,3,3,0},nil,nil,nil,DEFAULT_LEVEL,.006)
-- Split at the map stencil boundary so the index visibly crosses the header
-- rule without disabling the physical display's clipping.
stroke('ARGUS_heading_index',{{-width*.045,L.headerBottom+width*.015},{width*.045,L.headerBottom+width*.015},
    {-width*.01875,L.mapTop},{width*.01875,L.mapTop}},
    {0,1,0,2,1,3},nil,nil,nil,DEFAULT_LEVEL,.006)
stroke('ARGUS_heading_index_tip',{{-width*.01875,L.mapTop},{width*.01875,L.mapTop},{0,L.mapTop-width*.025}},
    {0,2,1,2},nil,nil,nil,WINDOW_LEVEL,.006)
local top,bottom=L.topRow/height,L.bottomRow/height
number('ARGUS_bearing','ARGUS_BRGVALUE','%03.0f°','---',-.94,L.topRow)
text('ARGUS_bearing_unit','BRG',nil,-.53,top,'LeftCenter',DEFAULT_LEVEL,nil,L.unitFont)
number('ARGUS_distance','ARGUS_DIST_FINE','%.1f',false,-.94,L.bottomRow)
number('ARGUS_distance_whole','ARGUS_DIST_WHOLE','%.0f',false,-.94,L.bottomRow)
text('ARGUS_distance_missing','---.-',nil,-.94,bottom,'LeftCenter',DEFAULT_LEVEL,nil,readoutFont,'ARGUS_DIST_DISPLAY_VALID',-.1,.1)
text('ARGUS_distance_unit','NM',nil,-.43,bottom,'LeftCenter',DEFAULT_LEVEL,nil,L.unitFont)
text('ARGUS_heading_label',nil,'ARGUS_HEADERREF',0,L.headingLabel/height,'CenterCenter',DEFAULT_LEVEL,nil,captionFont)
text('ARGUS_heading',nil,'ARGUS_HDGTEXT',0,bottom,'CenterCenter',DEFAULT_LEVEL,nil,headingFont)
number('ARGUS_speed','ARGUS_SPEEDVALUE','%.0f','---',.72,L.topRow,'RightCenter')
text('ARGUS_speed_unit','KTS',nil,.94,top,'RightCenter',DEFAULT_LEVEL,nil,L.unitFont)
text('ARGUS_time',nil,'ARGUS_TIME_MAIN',.79,bottom,'RightCenter',DEFAULT_LEVEL,nil,L.timeFont)
text('ARGUS_time_seconds',nil,'ARGUS_TIME_SECONDS',.94,bottom,'RightCenter',DEFAULT_LEVEL,nil,L.secondsFont)
text('ARGUS_time_label',nil,'ARGUS_TIMELABEL',.26,bottom,'LeftCenter',DEFAULT_LEVEL,nil,L.timeLabelFont)
text('ARGUS_destination',nil,'ARGUS_IDLARGE',-.94,L.footerTopRow/height,'LeftCenter',DEFAULT_LEVEL,nil,footerFont)
text('ARGUS_mode',nil,'ARGUS_MODE_MAIN',.94,L.footerBottomRow/height,'RightCenter',DEFAULT_LEVEL,nil,footerFont)
text('ARGUS_mode_auto',nil,'ARGUS_MODE_AUTO',.38,L.footerBottomRow/height,'RightCenter',DEFAULT_LEVEL,nil,L.autoFont)
text('ARGUS_selected',nil,'ARGUS_SELLARGE',-.94,L.footerBottomRow/height,'LeftCenter',DEFAULT_LEVEL,nil,footerFont)
text('ARGUS_time_scope',nil,'ARGUS_TIMESCOPE',0,L.footerBottomRow/height,'CenterCenter',DEFAULT_LEVEL,nil,captionFont)
text('ARGUS_track_error',nil,'ARGUS_FOOTERRIGHT',.94,L.footerTopRow/height,'RightCenter',DEFAULT_LEVEL,nil,footerFont)

origin('ARGUS_aircraft','ARGUS_map',{'ARGUS_OwnVisible','ARGUS_OwnX','ARGUS_OwnY','ARGUS_OwnAngle'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,width},{'move_up_down_using_parameter',2,width},{'rotate_using_parameter',3,1}})
local aircraftPoints,aircraftLines=Symbols.aircraft(width)
stroke('ARGUS_aircraft_symbol',aircraftPoints,aircraftLines,'ARGUS_aircraft',{'ARGUS_OwnArrow'},
    {{'parameter_in_range',0,-.1,.1}},WINDOW_LEVEL,.007)
shape('ARGUS_offscreen_arrow',{{0,width*.09},{-width*.05,0},{width*.05,0},{0,-width*.09}},
    {0,1,0,2,0,3},'ARGUS_aircraft',{'ARGUS_OwnArrow'},{{'parameter_in_range',0,.5,1.5}})

local function compass(name,parent,radius,angleParam,numbered,thickness,dep)
    local points,lines=Symbols.compass(radius,dep and radius/.94 or width)
    stroke(name..'_ticks',points,lines,parent,nil,nil,WINDOW_LEVEL,thickness or .008)
    -- Numbers denote tens of degrees: 0, 3, 6 ... 33, kept upright as the rose
    -- rotates. ENR uses the same numbers on its clipped, aircraft-offset arc.
    for i=0,(numbered and 11 or 0) do
        local a=math.rad(i*30);local r=dep and L.depLabelRadius or radius-width*.20
        local e=CreateElement 'ceStringPoly';e.name=name..'_label'..i;e.material=Argus_indication_font
        e.value=numbered and tostring(i*3) or 'N';e.stringdefs=dep and L.depCompassFont or compassFont;e.alignment='CenterCenter'
        e.init_pos={r*math.sin(a),r*math.cos(a),0}
        add(e,{angleParam},{{'rotate_using_parameter',0,-1}},WINDOW_LEVEL,parent)
    end
end
-- DEP's complete rose fits the revised text bands; ENR's intentionally clipped
-- aircraft-offset arc and all navigation projection/orientation stay unchanged.
for mode=0,1 do
    local root=origin('ARGUS_compass'..mode,'ARGUS_map',{'ARGUS_Mode','ARGUS_OwnX','ARGUS_OwnY','ARGUS_RINGANGLE','ARGUS_CompassVisible'},
        {{'parameter_in_range',0,mode-.1,mode+.1},{'move_left_right_using_parameter',1,width},{'move_up_down_using_parameter',2,width},{'rotate_using_parameter',3,1},{'parameter_in_range',4,.5,1.5}})
    -- ENR's sparse arc benefits from a slightly heavier stroke. DEP and the
    -- independent radio-only/PLAN compass keep their accepted .008 weight.
    compass('ARGUS_compass'..mode,root,mode==0 and L.depRadius or width*.94/.74,'ARGUS_RINGANGLE',true,mode==1 and .012 or .008,mode==0)
end
for i=1,64 do
    local prefix='ARGUS_W'..i..'_'
    local root=origin(prefix..'root','ARGUS_map',{prefix..'VISIBLE',prefix..'X',prefix..'Y'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,width},{'move_up_down_using_parameter',2,width}})
    local points,lines=Symbols.waypoint(width)
    stroke(prefix..'symbol',points,lines,root,nil,nil,WINDOW_LEVEL,.008)
    text(prefix..'text',nil,prefix..'LABEL',.055,.015,'LeftCenter',WINDOW_LEVEL,root,mapFont)
end
for i=1,48 do
    local prefix='ARGUS_F'..i..'_'
    local root=origin(prefix..'root','ARGUS_map',{prefix..'VISIBLE',prefix..'X',prefix..'Y'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,width},{'move_up_down_using_parameter',2,width}})
    local d=width*.018
    shape(prefix..'symbol',{{-d,-d},{d,-d},{d,d},{-d,d}},{0,1,1,2,2,3,3,0},root)
    text(prefix..'text',nil,prefix..'LABEL',.035,.01,'LeftCenter',WINDOW_LEVEL,root,mapFont)
end
local function segment(name,prefix,parent,thickness,route)
    local e=CreateElement 'ceSimpleLineObject';e.name=name;e.material=green;e.width=width*thickness
    e.primitivetype='lines';e.vertices={{0,0},{width,0}};e.indices={0,1}
    local params={prefix..'VISIBLE',prefix..'X1',prefix..'Y1',prefix..'X2',prefix..'Y2'}
    local controllers={{'parameter_in_range',0,.5,1.5},{'line_object_set_point_using_parameters',0,1,2,width,width},
        {'line_object_set_point_using_parameters',1,3,4,width,width}}
    if route~=nil then params[6]=prefix..'ROUTE';controllers[#controllers+1]={'parameter_in_range',5,route-.1,route+.1} end
    add(e,params,controllers,WINDOW_LEVEL,parent)
end
for i=1,128 do
    local prefix='ARGUS_L'..i..'_'
    segment(prefix..'segment',prefix,'ARGUS_map',.02,0)
    segment(prefix..'route',prefix,'ARGUS_map',.05,1)
    segment(prefix..'route_edge1',prefix..'B1_','ARGUS_map',.02)
    segment(prefix..'route_edge2',prefix..'B2_','ARGUS_map',.02)
end
-- ADF-style received radio overlay (manual pp.8-14/25): hollow rose pointer and
-- opposing tail; ARR instead gets a vector from an on-screen aircraft. The core
-- clips geometry and never substitutes a database bearing for failed reception.
local radio=origin('ARGUS_radio','ARGUS_root',{'ARGUS_RadioVisible','ARGUS_DEP_OFFSET'},
    {{'parameter_in_range',0,.5,1.5},{'move_up_down_using_parameter',1,width}})
for i=1,10 do
    local prefix='ARGUS_R'..i..'_'
    segment(prefix..'segment',prefix,radio,.035)
    segment(prefix..'edge1',prefix..'B1_',radio,.02)
    segment(prefix..'edge2',prefix..'B2_',radio,.02)
end
local card=origin('ARGUS_radio_card',radio,{'ARGUS_RadioCard','ARGUS_RadioX','ARGUS_RadioY','ARGUS_RadioCardAngle'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,width},
     {'move_up_down_using_parameter',2,width},{'rotate_using_parameter',3,1}})
compass('ARGUS_radio_compass',card,width*math.min(.94,.68*aspect),'ARGUS_RadioCardAngle',true)
local only=origin('ARGUS_radio_aircraft',radio,{'ARGUS_RadioAircraft'},{{'parameter_in_range',0,.5,1.5}})
local radioPoints,radioLines=Symbols.aircraft(width)
stroke('ARGUS_radio_aircraft_symbol',radioPoints,radioLines,only,nil,nil,WINDOW_LEVEL,.007)

local panel=origin('ARGUS_panel','ARGUS_root',{'ARGUS_PanelVisible'},{{'parameter_in_range',0,.5,1.5}})
for i=1,14 do text('ARGUS_panel_row'..i,nil,'ARGUS_INFO'..i,-.9,(L.panelTop-(i-1)*L.panelStep)/height,'LeftCenter',WINDOW_LEVEL,panel,panelFont) end
local ladder=origin('ARGUS_cdi_scale_root','ARGUS_root',{'ARGUS_CDIVALID'},{{'parameter_in_range',0,.5,1.5}})
local ladderPoints={{-width*.3,L.cdiBottom},{width*.3,L.cdiBottom},{width*.3,L.cdiTop},{-width*.3,L.cdiTop}}
local ladderLines={0,1,1,2,2,3,3,0}
for i=-5,5 do
    if i~=0 then
        local n=#ladderPoints;local x=i*width*.05
        ladderPoints[n+1]={x,L.cdiBottom};ladderPoints[n+2]={x,L.cdiTop}
        ladderLines[#ladderLines+1]=n;ladderLines[#ladderLines+1]=n+1
    end
end
stroke('ARGUS_cdi_scale',ladderPoints,ladderLines,ladder,nil,nil,DEFAULT_LEVEL,.006)
local cdi=origin('ARGUS_cdi','ARGUS_root',{'ARGUS_CDIVALID','ARGUS_CDIX'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,width*.9}})
stroke('ARGUS_cdi_needle',{{0,L.cdiTop-width*.01},{-width*.025,L.cdiBottom+width*.01},{width*.025,L.cdiBottom+width*.01}},
    {0,1,1,2,2,0},cdi,nil,nil,DEFAULT_LEVEL,.009)

-- Captions overprint the full-height DEP rose, not reserve blank chart bands.
-- Draw their black backing after the map geometry, then the original text.
-- This protects the caption strokes without shrinking or masking the numerals.
local function captionPlate(name,y,font,parent,active)
    local e=CreateElement 'ceMeshPoly';e.name=name
    local half=font[1]/2+width*.006
    e.vertices={{-width*.96,y-half},{-width*.96,y+half},{width*.96,y+half},{width*.96,y-half}}
    e.indices=box_indices;e.material=MakeMaterial(nil,{0,0,0,255});e.additive_alpha=false
    local params={'ARGUS_DEP_VIEW'};local controllers={{'parameter_in_range',0,.5,1.5}}
    if active then params[2]=active;controllers[2]={'parameter_in_range',1,.5,1.5}end
    add(e,params,controllers,WINDOW_LEVEL,parent,true)
end
captionPlate('ARGUS_tacan_backing',L.mapBottom+width*.09,mapFont,'ARGUS_map_captions')
text('ARGUS_tacan_secondary',nil,'ARGUS_TACTEXT',0,(L.mapBottom+width*.09)/height,'CenterCenter',WINDOW_LEVEL,'ARGUS_map_captions',mapFont)
captionPlate('ARGUS_status_backing',L.mapTop-width*.08,captionFont,nil,'ARGUS_STATUS_ACTIVE')
text('ARGUS_status',nil,'ARGUS_STATUSTEXT',0,(L.mapTop-width*.08)/height,'CenterCenter',WINDOW_LEVEL,nil,captionFont)
