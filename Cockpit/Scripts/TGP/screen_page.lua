-- One instance per screen; placement in register.lua selects the physical head.
dofile(LockOn_Options.common_script_path..'elements_defs.lua')
dofile(LockOn_Options.common_script_path..'Fonts/fonts_cmn.lua')
SetScale(METERS)
local side=AH6LMFD_SIDE==1 and 'COPILOT' or 'PILOT'
local prefix='AH6LMFD_'..side..'_'
local display=dofile(LockOn_Options.script_path..'MFDL/presentation.lua')
local restore=display.install(side)
local layout=dofile(LockOn_Options.script_path..'TGP/layout.lua')
local w,h=layout.sw/2,layout.sh/2
local black=MakeMaterial(nil,{0,0,0,255})
local palette=dofile(LockOn_Options.script_path..'Modern/palette.lua')
local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
local green=Fonts.make(palette.white,prefix..'FONT')
local root=CreateElement 'ceSimple';root.name=prefix..'UI_ROOT'
root.collimated=false
root.element_params={prefix..'UI'};root.controllers={{'parameter_in_range',0,.5,1.5}};Add(root)
local background=CreateElement 'ceMeshPoly';background.name=prefix..'BACKGROUND'
background.vertices={{-w,-h},{-w,h},{w,h},{w,-h}};background.indices={0,1,2,0,2,3}
background.material=black;background.parent_element=root.name;background.additive_alpha=false
background.h_clip_relation=h_clip_relations.REWRITE_LEVEL;background.level=7;Add(background)
local function text(name,value,y,params,controllers,size)
    local e={};e.name=prefix..name;e.parent_element=root.name
    e.material=green;e.value=value;e.init_pos={0,y,0};e.alignment='CenterCenter'
    e.stringdefs={size or .012,(size or .012)*.65,0,0};e.collimated=false
    e.h_clip_relation=h_clip_relations.COMPARE;e.level=7
    e.element_params=params;e.controllers=controllers;Fonts.add(e,green)
end
text('NO_TGP','NO TGP',0,{prefix..'PAGE','AH6LTGP_INSTALLED'},
    {{'parameter_in_range',0,-.1,.1},{'parameter_in_range',1,-.1,.1}},.018)
local mapRoot=CreateElement 'ceSimple';mapRoot.name=prefix..'MAP_ROOT';mapRoot.parent_element=root.name
mapRoot.collimated=false
mapRoot.element_params={prefix..'PAGE'};mapRoot.controllers={{'parameter_in_range',0,.9,1.1}};Add(mapRoot)
local compose=dofile(LockOn_Options.script_path..'Modern/nav_page.lua')
compose(prefix,mapRoot.name)

dofile(LockOn_Options.script_path..'Modern/vsd_page.lua')(prefix,root.name)
dofile(LockOn_Options.script_path..'Modern/systems_page.lua')(prefix,root.name)

display.draw(side,root.name,false)
restore()
