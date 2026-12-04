-- Structural geometry/gating checks on actual emitted indicator elements.
-- This is not a DCS rasterizer, native stencil test or VR readability approval.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function near(a,b)assert(math.abs(a-b)<1e-9,tostring(a)..' ~= '..tostring(b))end
local function scene(file,side)
    local elements,byName={},{}
    local e=setmetatable({},{__index=_G});e._G=e
    e.LockOn_Options={script_path=scripts,common_script_path='MOCK_COMMON/'}
    e.AH6LMFD_SIDE=side;e.METERS=1;e.SetScale=function()end
    e.fontdescription_cmn={font_general_loc={default={96,146}}}
    e.h_clip_relations={COMPARE=1,REWRITE_LEVEL=2,INCREASE_IF_LEVEL=3}
    e.MakeMaterial=function(_,color)return color end
    e.MakeFont=function(_,color,name)return name end
    e.CreateElement=function(kind)return{kind=kind}end
    e.Add=function(element)
        assert(not byName[element.name],'Duplicate element '..element.name)
        elements[#elements+1]=element;byName[element.name]=element
    end
    e.dofile=function(path)
        if path:sub(1,12)=='MOCK_COMMON/'then return end
        return setfenv(assert(loadfile(path)),e)()
    end
    e.dofile(scripts..file)
    return elements,byName
end
local function param(element,name)
    for _,p in ipairs(element.element_params or{})do if p==name then return true end end
    return false
end
local function ancestors(element,byName,fn)
    fn(element)
    if element.parent_element and byName[element.parent_element]then ancestors(byName[element.parent_element],byName,fn)end
end
local function yPosition(element,byName)
    local y=0;ancestors(element,byName,function(e)y=y+(e.init_pos and e.init_pos[2]or 0)end);return y
end
local function shown(element,byName,values)
    local visible=true
    ancestors(element,byName,function(e)
        for _,c in ipairs(e.controllers or{})do
            if c[1]=='parameter_in_range'then
                local value=values[e.element_params[c[2]+1]]or 0
                if value<c[3]or value>c[4]then visible=false end
            end
        end
    end)
    return visible
end
for side,name in ipairs({'PILOT','COPILOT'})do
    local elements,byName=scene('TGP/screen_page.lua',side-1)
    local p='AH6LMFDL_'..name..'_';local m='AH6LMFD_'..name..'_'
    local pad=assert(byName[p..'SCRATCH_ROOT'])
    assert(param(pad,'AH6LMFK_SCRATCH_AVAILABLE'))
    assert(param(pad,'AH6LMFK_SCRATCH_ACTIVE'))
    eq(pad.controllers[2][1],'parameter_in_range');eq(pad.controllers[2][2],1)
    local power,unfold=false,false
    ancestors(pad,byName,function(e)
        power=power or param(e,m..'POWER');unfold=unfold or param(e,m..'UNFOLDED')
        assert(not param(e,p..'MENU'),'Scratchpad must not be gated by menu')
    end)
    assert(power and unfold)
    local value=assert(byName[p..'SCRATCH_VALUE']);assert(param(value,'AH6LMFK_SCRATCH'))
    near(value.init_pos[1],0);eq(value.alignment,'CenterCenter')
    local status=assert(byName[p..'SCRATCH_STATUS']);assert(param(status,'AH6LMFK_'..name..'_STATUS'))
    assert(status.parent_element~=pad.name,'Operational notices must not depend on nonempty scratchpad')
    assert(param(byName[status.parent_element],'AH6LMFK_'..name..'_STATUS_VISIBLE'))
    local values={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,
        AH6LMFK_SCRATCH_AVAILABLE=1,AH6LMFK_SCRATCH_ACTIVE=1,['AH6LMFK_'..name..'_STATUS_VISIBLE']=1}
    for page=0,2 do
        values[m..'PAGE']=page
        eq(shown(pad,byName,values),page~=0);eq(shown(byName[status.parent_element],byName,values),page~=0)
        eq(shown(byName[p..'ALERT'],byName,values),true) -- aircraft alerts do not inherit TGP entry exclusion
    end
    values.AH6LMFK_SCRATCH_ACTIVE=0;eq(shown(pad,byName,values),false)
    local bg=byName[p..'SCRATCH_BG'];near(bg.vertices[1][2],-.066);near(bg.vertices[2][2],-.054)
    for _,text in ipairs({value,status})do
        local y=yPosition(text,byName);local half=text.stringdefs[1]/2
        assert(y-half>-.066 and y+half<-.054)
    end
    local alert=assert(byName[p..'ALERT']);near(alert.init_pos[2],-.071)
    for i=1,4 do near(byName[p..'KEY_B'..i].init_pos[2],-.071)end
    -- Every edited footer readout stays above the scratchpad's top edge.
    for _,short in ipairs({'HVR_BARO','GS','VS','NAV_DIST','NAV_TIME','HVR_DRIFT','HVR_HEIGHT'})do
        local text=assert(byName[m..'VSD_'..short])
        assert(yPosition(text,byName)-text.stringdefs[1]/2>-.054,short..' overlaps pad')
    end
    local hsi=byName[m..'VSD_HSI'];local bug=byName[m..'VSD_HSI_BUG_MARK']
    local maxRadius=0
    for _,v in ipairs(bug.vertices)do maxRadius=math.max(maxRadius,math.sqrt(v[1]^2+v[2]^2))end
    assert(hsi.init_pos[2]-maxRadius-(bug.width or 0)/2>-.054,'Rotating HSI bug overlaps pad')
    assert(not byName[m..'NAV_FILTER'],'Cycling FILTER must not create a subpage')
    local facilities=assert(byName[m..'NAV_FAC']);assert(param(facilities,'AH6LNAV_'..name..'_PAGE_ID'))
    local gate=facilities.controllers[1];assert(gate[3]<7 and gate[4]>7)
    -- No old modal entry/other-head-focus overlay survives.
    assert(not byName[m..'NAV_ENTRY']);assert(not byName[m..'SYS_EDIT'])
end

-- Actual shared TGP composition emits both native head copies. Check footer
-- shifting and full-aperture video without changing camera geometry/crop.
local elements,byName=scene('TGP/dual_page.lua')
for _,prefix in ipairs({'','AH6LCOPILOT_'})do
    local display=prefix..'AH6LMFDL_'..(prefix==''and'COPILOT'or'PILOT')..'_'
    assert(not byName[display..'SCRATCH_ROOT']);assert(not byName[display..'SCRATCH_STATUS_ROOT'])
    assert(not byName[display..'SCRATCH_VALUE']);assert(not byName[display..'SCRATCH_BG'])
    assert(byName[display..'ALERT']);assert(byName[display..'NOTICE'])
    local function get(name)return assert(byName[prefix..name],prefix..name)end
    local tape=get('TGP_compass_tape')
    for _,name in ipairs({'TGP_lock_1','TGP_range','TGP_laser_1','TGP_heading_M','TGP_heading_invalid'})do
        local text=get(name);local y=text.init_pos[2]
        -- Top-level dual origins include only a horizontal head offset here.
        assert(y-text.stringdefs[1]/2>-.054,name..' overlaps scratchpad')
    end
    local tick=get('TGP_compass_tick_90_L')
    for _,v in ipairs(tick.vertices)do assert(v[2]+tape.init_pos[2]>-.054)end
    for channel=1,2 do
        local video=get('TGP_live_scene_'..channel)
        near(video.vertices[1][1],-.1016);near(video.vertices[1][2],.0762)
        near(video.vertices[3][1],.1016);near(video.vertices[3][2],-.0762)
        eq(video.material,'render_target_1')
    end
end
print('Both heads: centred/idle-hidden entry, TGP exclusion with alerts retained, facility browser and unchanged video aperture passed')
