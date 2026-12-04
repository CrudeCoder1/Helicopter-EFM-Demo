-- Loaded after the pilot page when both screens share a native indicator.
-- Standalone trial indicators also work with a nil/zero mirror offset.
dofile(LockOn_Options.common_script_path..'elements_defs.lua')
local nativeAdd=Add
local gate=assert(AH6LELEMENT_GATE)
local offset=AH6LMIRROR_OFFSET
local root
if not offset then
    root=CreateElement 'ceSimple'
    root.name='AH6LCOPILOT_MIRROR_ROOT'
    root.collimated=false
    root.element_params={'AH6LCAMERA_POWER'}
    root.controllers={{'parameter_in_range',0,.5,1.5}}
    nativeAdd(root)
end
Add=function(element)
    element.name='AH6LCOPILOT_'..element.name
    element.collimated=false
    dofile(LockOn_Options.script_path..'MFDL/presentation.lua').symbology(element,'PILOT') -- including the otherwise-default invisible clip
    local parent=element.parent_element
    if parent and parent~='' then
        -- Some pilot-page helpers pass tape.name AFTER Add renamed that object.
        -- Do not prefix an already-qualified parent a second time.
        if parent:sub(1,12)~='AH6LCOPILOT_'then
            element.parent_element='AH6LCOPILOT_'..parent
        end
    elseif offset then
        -- Preserve the accepted non-collimated element semantics. Baking the
        -- shift into top-level origins avoids an extra ceSimple parent with
        -- another collimation/clip coordinate system.
        local p=element.init_pos or {0,0,0}
        element.init_pos={p[1]+offset[1],p[2]+offset[2],(p[3] or 0)+offset[3]}
    else element.parent_element=root.name end
    nativeAdd(gate.native(element,'PILOT'))
end
-- The trial builder appends the unchanged pilot page below, except its layout
-- loader uses mirror_layout.lua. The native camera and telemetry are shared.

-- A literal plane in the cockpit, not a screen-space overlay or an EDM model.
-- elements_defs already loaded by mirror wrapper
dofile(LockOn_Options.common_script_path..'Fonts/fonts_cmn.lua')
SetScale(METERS)
local layout=dofile(LockOn_Options.script_path..'TGP/mirror_layout.lua')
local w,h=layout.sw/2,layout.sh/2
local footerShift=h*.24 -- Presentation-only: reserve the shared scratchpad strip.
local k=layout.sw/.36
local black=MakeMaterial(nil,{0,0,0,255})
local frame=MakeMaterial(nil,{25,32,29,255})
local palette=dofile(LockOn_Options.script_path..'Modern/palette.lua')
local green=MakeMaterial(nil,palette.yellow)
local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
local font=Fonts.make(palette.yellow,'AH6LTGP_font')
local function add(e)
    e.collimated=false;e.additive_alpha=false
    if e.use_mipfilter==nil then e.use_mipfilter=true end
    e.h_clip_relation=e.h_clip_relation or h_clip_relations.COMPARE;e.level=e.level or 8
    Add(e)
end
local function quad(name,x0,y0,x1,y1,material,relation,level)
    local e=CreateElement 'ceMeshPoly';e.name=name;e.primitivetype='triangles'
    e.vertices={{x0,y0},{x1,y0},{x1,y1},{x0,y1}};e.indices={0,1,2,0,2,3};e.material=material
    e.h_clip_relation=relation;e.level=level;add(e);return e
end
local clip=CreateElement 'ceMeshPoly';clip.name='TGP_clip'
clip.vertices={{-w-.006*k,-h-.006*k},{w+.006*k,-h-.006*k},{w+.006*k,h+.006*k},{-w-.006*k,h+.006*k}}
clip.indices={0,1,2,0,2,3};clip.material=black;clip.isvisible=false
clip.h_clip_relation=h_clip_relations.REWRITE_LEVEL;clip.level=7;Add(clip)
quad('TGP_frame',-w-.006*k,-h-.006*k,w+.006*k,h+.006*k,frame,h_clip_relations.INCREASE_IF_LEVEL,7)
quad('TGP_background',-w,-h,w,h,black)
-- Full aperture video, with proportional centre crop and overlaid labels.
dofile(LockOn_Options.script_path..'MFDL/video.lua')(w,h,add)
quad('TGP_cross_left',-w*.12,-.0008*k,-w*.025,.0008*k,green)
quad('TGP_cross_right',w*.025,-.0008*k,w*.12,.0008*k,green)
quad('TGP_cross_top',-.0008*k,h*.035,.0008*k,h*.16,green)
quad('TGP_cross_bottom',-.0008*k,-h*.16,.0008*k,-h*.035,green)
local function text(name,value,x,y,params,controllers,style)
    style=style or {};local scale=style.scale or 1
    -- Two exactly aligned yellow passes strengthen alpha without shifted edges.
    for i,offset in ipairs({{0,0},{0,0}})do
        local e={};e.name=name..(i==1 and ''or('_ink'..i))
        e.material=font;e.value=value;e.formats={value}
        e.init_pos={x+offset[1],y+offset[2],0};e.alignment='CenterCenter'
        e.stringdefs={.0138*k*scale,.0086*k*scale,0,0}
        e.use_mipfilter=false -- crisp small text, no dim blurred mip levels
        e.element_params=params or {};e.controllers=controllers or {}
        e.parent_element=style.parent;e.level=style.level
        e.collimated=false;e.additive_alpha=false;e.h_clip_relation=h_clip_relations.COMPARE;e.level=e.level or 8
        Fonts.add(e,font)
    end
end
for i,label in ipairs({'EO','MWIR','MWIR INV'})do
    text('TGP_mode_'..i,label,0,h*.90,{'AH6LCAMERA_VIDEO_MODE'},
        {{'parameter_in_range',0,i-1.4,i-.6}})
end
text('TGP_brightness','B%02.0f',-w*.76,h*.90,{'AH6LCAMERA_BRIGHTNESS'},{{'text_using_parameter',0,0}})
text('TGP_contrast','C%02.0f',w*.76,h*.90,{'AH6LCAMERA_CONTRAST'},{{'text_using_parameter',0,0}})
text('TGP_fov','F%04.1f',-w*.54,h*.77,{'AH6LCAMERA_FOV_DEG'},{{'text_using_parameter',0,0}})
text('TGP_az','AZ %+3.0f',0,h*.77,{'AH6LCAMERA_AZ_DEG'},{{'text_using_parameter',0,0}})
text('TGP_el','EL %+3.0f',w*.54,h*.77,{'AH6LCAMERA_EL_DEG'},{{'text_using_parameter',0,0}})
for i,label in ipairs({'MANUAL','GROUND LOCK','LOCK LIMIT','NO TERRAIN HIT','TERRAIN MASK'}) do
    text('TGP_lock_'..i,label,0,-h*.625+footerShift,{'AH6LCAMERA_LOCK_STATE'},{{'parameter_in_range',0,i-1.4,i-.6}})
end
text('TGP_range','EST %5.0f M',-w*.40,-h*.732+footerShift,{'AH6LCAMERA_TERRAIN_M','AH6LCAMERA_RANGE_VALID'},
    {{'parameter_in_range',1,.5,1.5},{'text_using_parameter',0,0}})
text('TGP_no_range','EST ----- M',-w*.40,-h*.732+footerShift,{'AH6LCAMERA_RANGE_VALID'},{{'parameter_in_range',0,-.5,.5}})
for i,state in ipairs({'OFF','ON','INHIB'}) do
    text('TGP_laser_'..i,'%04.0f '..state,w*.52,-h*.732+footerShift,{'AH6LCAMERA_LASER_CODE','AH6LCAMERA_LASER_STATE'},
        {{'parameter_in_range',1,i-1.4,i-.6},{'parameter_in_range',0,1110.5,1788.5},{'text_using_parameter',0,0}})
    text('TGP_laser_unknown_'..i,'---- '..state,w*.52,-h*.732+footerShift,{'AH6LCAMERA_LASER_CODE','AH6LCAMERA_LASER_STATE'},
        {{'parameter_in_range',1,i-1.4,i-.6},{'parameter_in_range',0,-.5,1110.49}})
end

-- A bounded, clockwise heading tape in the existing footer. Full sensor frames
-- and their aspect ratios above are unchanged; no compass is baked into video.
local top,bottom=-h*.80+footerShift,-h*.90+footerShift
local left,right=-w*.64,w*.64
local spacing=w*.60/60
local tape=CreateElement 'ceSimple';tape.name='TGP_compass_tape';tape.init_pos={0,footerShift,0}
tape.element_params={'AH6LCAMERA_HEADING_DEG','AH6LCAMERA_HEADING_REF'}
tape.controllers={{'parameter_in_range',1,2.5,3.5},{'move_left_right_using_parameter',0,-spacing}};add(tape)
-- One full turn plus 90 degrees of overlap at each end is sufficient for the
-- clipped +/-63-degree window, including a seamless 359/000 transition.
-- ceStringPoly did not reliably respect a nested stencil in the r46 visual
-- trial. Explicit per-element visibility keeps the ENTIRE glyph/tick inside
-- the display, and clear of the fixed centre box, even without text stencilling.
local function tape_visibility(degree,side,window,gap)
    local low,high=degree-window,degree-gap
    if side=='L'then low,high=degree+gap,degree+window end
    return {{'parameter_in_range',0,low,high},{'parameter_in_range',1,2.5,3.5}}
end
for degree=-90,450,5 do
    local x=degree*spacing;local y1=-h*.805;local y0=-h*(degree%10==0 and .927 or .918)
    for _,side in ipairs({'L','R'})do
        local ticks=CreateElement 'ceMeshPoly';ticks.name='TGP_compass_tick_'..(degree+90)..'_'..side;ticks.material=green
        ticks.primitivetype='triangles';ticks.parent_element=tape.name;local half=.00014
        ticks.vertices={{x-half,y0},{x+half,y0},{x+half,y1},{x-half,y1}};ticks.indices={0,1,2,0,2,3}
        ticks.element_params={'AH6LCAMERA_HEADING_DEG','AH6LCAMERA_HEADING_REF'}
        ticks.controllers=tape_visibility(degree,side,61,10);add(ticks)
    end
end
local cardinal={[0]='N',[90]='E',[180]='S',[270]='W'}
for degree=-90,450,30 do
    local label=cardinal[degree%360]or string.format('%03d',degree%360)
    for _,side in ipairs({'L','R'})do
        text('TGP_compass_label_'..(degree+90)..'_'..side,label,degree*spacing,-h*.860,
             {'AH6LCAMERA_HEADING_DEG','AH6LCAMERA_HEADING_REF'},tape_visibility(degree,side,52,22),
              {scale=.55,parent=tape.name})
    end
end
-- Fixed centre highlight always shows the exact rounded camera bearing, not
-- just the nearest moving tick. M=magnetic, matching the aircraft instruments.
quad('TGP_heading_left',-w*.14,bottom+.0005,-w*.14+.00028,top-.0005,green)
quad('TGP_heading_right',w*.14-.00028,bottom+.0005,w*.14,top-.0005,green)
local heading_style={weight=.00024,scale=.90}
text('TGP_heading_M','%03.0fM',0,-h*.850+footerShift,
     {'AH6LCAMERA_HEADING_READOUT','AH6LCAMERA_HEADING_REF'},
     {{'parameter_in_range',1,2.6,3.4},{'text_using_parameter',0,0}},heading_style)
text('TGP_heading_invalid','---',0,-h*.850+footerShift,{'AH6LCAMERA_HEADING_REF'},{{'parameter_in_range',0,-.5,.5}},heading_style)

dofile(LockOn_Options.script_path..'MFDL/presentation.lua').draw('PILOT',nil,true)
