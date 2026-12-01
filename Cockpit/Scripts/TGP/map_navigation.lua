-- MFD-specific landscape presentation. Original ARGUS text/mode/brightness is
-- read-only; map geometry comes from its separately recomputed AH6LMAP_* pool.
local canvas=assert(AH6LMAP_CANVAS)
local w,h=canvas.width,canvas.height
local s=dofile(LockOn_Options.script_path..'TGP/map_style.lua')(w,h)
local u=s.unit
local Symbols=dofile(LockOn_Options.script_path..'ARGUS7000/core/NavigationSymbols.lua')
local green=MakeMaterial(nil,ARGUS_Green)
local function copy(a)local b={};for i,v in ipairs(a or {})do b[i]=v end;return b end
local function add(e,params,controllers,level,parent)
    e.parent_element=parent or 'ARGUS_root'
    e.level=level or DEFAULT_LEVEL;e.h_clip_relation=h_clip_relations.COMPARE
    e.element_params,e.controllers=addBrightness(copy(params),copy(controllers))
    e.use_mipfilter=true;e.additive_alpha=true;e.collimated=false
    Add(e)
end
local function origin(name,parent,params,controllers)
    local e=CreateElement 'ceSimple';e.name=name;e.parent_element=parent;e.collimated=false
    e.element_params=params;e.controllers=controllers;Add(e);return name
end
origin('ARGUS_root',nil,{'ARGUS_Power','AH6LMAP_READY'},
    {{'parameter_in_range',0,.5,1.5},{'parameter_in_range',1,.5,1.5}})
local mask=CreateElement 'ceMeshPoly';mask.name='ARGUS_map_clip';mask.parent_element='ARGUS_root'
mask.vertices={{-w,s.mapBottom},{-w,s.mapTop},{w,s.mapTop},{w,s.mapBottom}}
mask.indices=box_indices;mask.material=green;mask.isvisible=false;mask.collimated=false
mask.level=DEFAULT_LEVEL;mask.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;Add(mask)
origin('ARGUS_map','ARGUS_root',{'AH6LMAP_VISIBLE'},{{'parameter_in_range',0,.5,1.5}})
local function glyph(name,value,param,x,y,align,level,parent,font,params,controllers)
    params=params or(param and {param}or{})
    controllers=controllers or(param and {{'text_using_parameter',0,0}}or{})
    -- Five construction-time copies thicken the existing atlas strokes without
    -- changing character aspect or relying on unsupported native font weight.
    for i,offset in ipairs({{0,0},{-s.bold,0},{s.bold,0},{0,-s.bold},{0,s.bold}})do
        local e=CreateElement 'ceStringPoly';e.name=name..(i==1 and ''or'_bold'..i)
        e.material=Argus_indication_font;e.init_pos={x+offset[1],y+offset[2],0}
        e.alignment=align or'LeftCenter';e.stringdefs=font or s.fonts.readout
        e.value=value;e.formats={'%s'};add(e,params,controllers,level,parent)
    end
end
local function text(name,param,x,y,align,font,level,parent)
    glyph(name,nil,param,x*w,y*h,align,level,parent,font)
end
local function stroke(name,points,indices,parent,params,controllers,level,thickness)
    local vertices,triangles=Symbols.mesh(points,indices,thickness or s.stroke)
    local e=CreateElement 'ceMeshPoly';e.name=name;e.material=green
    e.primitivetype='triangles';e.vertices=vertices;e.indices=triangles
    add(e,params,controllers,level or WINDOW_LEVEL,parent)
end
stroke('ARGUS_top_rule',{{-w,.69*h},{-.23*w,.69*h},{.23*w,.69*h},{w,.69*h}},
    {0,1,2,3},nil,nil,nil,DEFAULT_LEVEL)
stroke('ARGUS_bottom_rule',{{-w,-.69*h},{w,-.69*h}},{0,1},nil,nil,nil,DEFAULT_LEVEL)
stroke('ARGUS_heading_box',{{-.23*w,.99*h},{.23*w,.99*h},{.23*w,.71*h},{-.23*w,.71*h}},
    {0,1,1,2,2,3,3,0},nil,nil,nil,DEFAULT_LEVEL)
stroke('ARGUS_heading_index',{{-.035*w,.71*h},{.035*w,.71*h},{-.012*w,.66*h},{.012*w,.66*h}},
    {0,1,0,2,1,3},nil,nil,nil,DEFAULT_LEVEL)
stroke('ARGUS_heading_index_tip',{{-.012*w,.66*h},{.012*w,.66*h},{0,.64*h}},
    {0,2,1,2},nil,nil,nil,WINDOW_LEVEL)
text('ARGUS_bearing','ARGUS_BRGREADOUT',-.95,.91,'LeftCenter')
text('ARGUS_distance','ARGUS_DISTREADOUT',-.95,.76,'LeftCenter')
text('ARGUS_heading_label','ARGUS_HEADERREF',0,.945,'CenterCenter',s.fonts.caption)
text('ARGUS_heading','ARGUS_HDGTEXT',0,.79,'CenterCenter',s.fonts.heading)
text('ARGUS_speed','ARGUS_SPEEDTEXT',.95,.91,'RightCenter')
text('ARGUS_time','ARGUS_TIMETEXT',.95,.76,'RightCenter',s.fonts.time)
text('ARGUS_time_label','ARGUS_TIMELABEL',.26,.76,'LeftCenter',s.fonts.caption)
text('ARGUS_destination','ARGUS_IDREADOUT',-.95,-.79,'LeftCenter',s.fonts.footer)
text('ARGUS_track_error','ARGUS_FOOTERRIGHT',.95,-.79,'RightCenter',s.fonts.footer)
text('ARGUS_selected','ARGUS_SELREADOUT',-.95,-.94,'LeftCenter',s.fonts.footer)
text('ARGUS_mode','ARGUS_MODETEXT',.95,-.94,'RightCenter',s.fonts.footer)
text('ARGUS_time_scope','ARGUS_TIMESCOPE',0,-.94,'CenterCenter',s.fonts.caption)
text('ARGUS_tacan_secondary','ARGUS_TACTEXT',0,-.59,'CenterCenter',s.fonts.map,WINDOW_LEVEL,'ARGUS_map')
text('ARGUS_status','ARGUS_STATUSTEXT',0,.59,'CenterCenter',s.fonts.caption,WINDOW_LEVEL)

origin('ARGUS_aircraft','ARGUS_map',{'AH6LMAP_OWNVISIBLE','AH6LMAP_OWNX','AH6LMAP_OWNY','AH6LMAP_OWNANGLE'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,u},{'move_up_down_using_parameter',2,u},{'rotate_using_parameter',3,1}})
local points,indices=Symbols.aircraft(u*1.35)
stroke('ARGUS_aircraft_symbol',points,indices,'ARGUS_aircraft',{'AH6LMAP_OWNARROW'},{{'parameter_in_range',0,-.1,.1}})
stroke('ARGUS_offscreen_arrow',{{0,u*.12},{-u*.065,0},{u*.065,0},{0,-u*.12}},
    {0,1,0,2,0,3},'ARGUS_aircraft',{'AH6LMAP_OWNARROW'},{{'parameter_in_range',0,.5,1.5}})
local function compass(name,parent,radius,angle)
    local p,l=Symbols.compass(radius,u*1.10)
    stroke(name..'_ticks',p,l,parent,nil,nil,WINDOW_LEVEL,s.stroke)
    for i=0,11 do
        local a=math.rad(i*30);local r=radius-u*.23
        glyph(name..'_label'..i,tostring(i*3),nil,r*math.sin(a),r*math.cos(a),'CenterCenter',WINDOW_LEVEL,
            parent,s.fonts.compass,{angle},{{'rotate_using_parameter',0,-1}})
    end
end
for mode=0,1 do
    local root=origin('ARGUS_compass'..mode,'ARGUS_map',
        {'ARGUS_Mode','AH6LMAP_OWNX','AH6LMAP_OWNY','AH6LMAP_RINGANGLE','AH6LMAP_COMPASS'},
        {{'parameter_in_range',0,mode-.1,mode+.1},{'move_left_right_using_parameter',1,u},
         {'move_up_down_using_parameter',2,u},{'rotate_using_parameter',3,1},{'parameter_in_range',4,.5,1.5}})
    compass('ARGUS_compass'..mode,root,u*(mode==0 and .94 or .94/.74),'AH6LMAP_RINGANGLE')
end
for _,pool in ipairs({{'W',64},{'F',48}})do
    for i=1,pool[2]do
        local key='AH6LMAP_'..pool[1]..i..'_';local name='ARGUS_'..pool[1]..i..'_'
        local root=origin(name..'root','ARGUS_map',{key..'VISIBLE',key..'X',key..'Y'},
            {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,u},{'move_up_down_using_parameter',2,u}})
        if pool[1]=='W'then
            local p,l=Symbols.waypoint(u*1.25);stroke(name..'symbol',p,l,root)
        else
            local d=u*.027
            stroke(name..'symbol',{{-d,-d},{d,-d},{d,d},{-d,d}},{0,1,1,2,2,3,3,0},root)
        end
        local labelRoot=origin(name..'label_root','ARGUS_map',{key..'VISIBLE',key..'LABELX',key..'LABELY'},
            {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,u},{'move_up_down_using_parameter',2,u}})
        glyph(name..'text',nil,key..'LABEL',0,0,'LeftCenter',WINDOW_LEVEL,labelRoot,s.fonts.map)
    end
end
local function segment(name,key,parent)
    for edge=1,5 do
        local prefix=key..'S'..edge..'_'
        local e=CreateElement 'ceSimpleLineObject';e.name=name..'_stroke'..edge;e.material=green
        e.width=s.stroke;e.primitivetype='lines';e.vertices={{0,0},{u,0}};e.indices={0,1}
        add(e,{prefix..'VISIBLE',prefix..'X1',prefix..'Y1',prefix..'X2',prefix..'Y2'},
            {{'parameter_in_range',0,.5,1.5},{'line_object_set_point_using_parameters',0,1,2,u,u},
             {'line_object_set_point_using_parameters',1,3,4,u,u}},WINDOW_LEVEL,parent)
    end
end
for i=1,128 do segment('ARGUS_L'..i,'AH6LMAP_L'..i..'_','ARGUS_map')end
local radio=origin('ARGUS_radio','ARGUS_root',{'AH6LMAP_RADIOVISIBLE'},{{'parameter_in_range',0,.5,1.5}})
for i=1,10 do segment('ARGUS_R'..i,'AH6LMAP_R'..i..'_',radio)end
local card=origin('ARGUS_radio_card',radio,{'AH6LMAP_RADIOCARD','AH6LMAP_RADIOX','AH6LMAP_RADIOY','AH6LMAP_RADIOANGLE'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,u},
     {'move_up_down_using_parameter',2,u},{'rotate_using_parameter',3,1}})
compass('ARGUS_radio_compass',card,u*.90,'AH6LMAP_RADIOANGLE')
local only=origin('ARGUS_radio_aircraft',radio,{'AH6LMAP_RADIOAIRCRAFT'},{{'parameter_in_range',0,.5,1.5}})
stroke('ARGUS_radio_aircraft_symbol',points,indices,only)
local panel=origin('ARGUS_panel','ARGUS_root',{'ARGUS_PanelVisible'},{{'parameter_in_range',0,.5,1.5}})
for i=1,14 do
    text('ARGUS_panel_row'..i,'ARGUS_INFO'..i,-.92,.59-(i-1)*.090,'LeftCenter',s.fonts.panel,WINDOW_LEVEL,panel)
end
local ladder=origin('ARGUS_cdi_scale_root','ARGUS_root',{'ARGUS_CDIVALID'},{{'parameter_in_range',0,.5,1.5}})
local p={{-w*.28,-h*.84},{w*.28,-h*.84},{w*.28,-h*.73},{-w*.28,-h*.73}}
local l={0,1,1,2,2,3,3,0}
for i=-5,5 do
    if i~=0 then
        local n=#p;local x=i*w*.047
        p[n+1]={x,-h*.84};p[n+2]={x,-h*.73};l[#l+1]=n;l[#l+1]=n+1
    end
end
stroke('ARGUS_cdi_scale',p,l,ladder,nil,nil,DEFAULT_LEVEL)
local cdi=origin('ARGUS_cdi','ARGUS_root',{'ARGUS_CDIVALID','ARGUS_CDIX'},
    {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,w*.84}})
stroke('ARGUS_cdi_needle',{{0,-h*.74},{-w*.02,-h*.83},{w*.02,-h*.83}},
    {0,1,1,2,2,0},cdi,nil,nil,DEFAULT_LEVEL)
