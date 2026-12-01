dofile(LockOn_Options.script_path..'ARGUS7000/indicator/definitions.lua')
local vertices={{-GetHalfWidth(),-GetHalfHeight()},{-GetHalfWidth(),GetHalfHeight()},
    {GetHalfWidth(),GetHalfHeight()},{GetHalfWidth(),-GetHalfHeight()}}
local base=CreateElement 'ceMeshPoly'
base.name='ARGUS_screen_clip';base.vertices=vertices;base.indices=box_indices
base.material=MakeMaterial(nil,{0,0,0,255});base.h_clip_relation=h_clip_relations.REWRITE_LEVEL
base.level=NOCLIP_LEVEL;base.isvisible=false;Add(base)
local background=CreateElement 'ceMeshPoly'
background.name='ARGUS_screen_background';background.vertices=vertices;background.indices=box_indices
background.material=MakeMaterial(nil,{0,0,0,255});background.additive_alpha=false
background.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;background.level=NOCLIP_LEVEL
Add(background)
dofile(LockOn_Options.script_path..'ARGUS7000/indicator/navigation_page.lua')
