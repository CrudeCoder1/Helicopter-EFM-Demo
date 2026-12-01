-- Full physical MFD canvas, not a rescaled/cropped ARGUS viewport. The shared
-- publisher recomputes geometry in one isotropic metric for this aspect ratio.
return function(prefix,parent,w,h)
    local nativeAdd=Add
    dofile(LockOn_Options.script_path..'ARGUS7000/indicator/definitions.lua')
    Add=function(e)
        e.name=prefix..e.name
        if e.parent_element and e.parent_element~=''then e.parent_element=prefix..e.parent_element
        else e.parent_element=parent end
        e.collimated=false;nativeAdd(e)
    end
    local vertices={{-w,-h},{-w,h},{w,h},{w,-h}}
    local black=MakeMaterial(nil,{0,0,0,255})
    local clip=CreateElement 'ceMeshPoly';clip.name='ARGUS_screen_clip'
    clip.vertices=vertices;clip.indices=box_indices;clip.material=black
    clip.h_clip_relation=h_clip_relations.REWRITE_LEVEL;clip.level=NOCLIP_LEVEL;clip.isvisible=false;Add(clip)
    local bg=CreateElement 'ceMeshPoly';bg.name='ARGUS_screen_background'
    bg.vertices=vertices;bg.indices=box_indices;bg.material=black
    bg.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;bg.level=NOCLIP_LEVEL;bg.additive_alpha=false;Add(bg)
    AH6LMAP_CANVAS={width=w,height=h}
    dofile(LockOn_Options.script_path..'TGP/map_navigation.lua')
    AH6LMAP_CANVAS=nil;Add=nativeAdd
    if type(log)=='table'then log.write('AH6LMFD_MAP',log.INFO,
        prefix..' full_canvas half_width='..tostring(w)..' half_height='..tostring(h)..' isotropic projection; bold text/lines')end
end
