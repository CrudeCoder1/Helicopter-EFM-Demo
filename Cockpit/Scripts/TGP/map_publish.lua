-- Optional presentation consumer in the existing ARGUS device. Only AH6LMAP_*
-- outputs are written; ARGUS state, route, receiver and original outputs are read-only.
local root=LockOn_Options.script_path
local N=dofile(root..'ARGUS7000/core/NavigationMath.lua')
local Presentation=dofile(root..'ARGUS7000/core/NavigationPresentation.lua')
local Projection=dofile(root..'TGP/map_projection.lua')
local layout=dofile(root..'TGP/layout.lua')
local style=dofile(root..'TGP/map_style.lua')(layout.sw/2,layout.sh/2)
local M={}
function M.new(getHandle)
    local p={handles={},values={}}
    local function handle(name)
        if not p.handles[name]then p.handles[name]=getHandle(name)end
        return p.handles[name]
    end
    local function set(name,value)
        assert(name:sub(1,8)=='AH6LMAP_','Presentation must not write navigation outputs')
        if type(value)=='string' and tonumber(value)~=nil then value='ID '..value end
        if p.values[name]~=value then handle(name):set(value);p.values[name]=value end
    end
    local function get(name)return handle(name):get()end
    function p:invalidate()set('AH6LMAP_READY',0)end
    p:invalidate()
    for _,kind in ipairs({'W','F'})do
        for i=1,(kind=='W' and 64 or 48)do set('AH6LMAP_'..kind..i..'_LABEL','')end
    end
    local function lines(prefix,line,weight,box)
        -- Native line widths can be ignored. Five explicitly offset, independently
        -- clipped strokes give every dynamic line reliable physical thickness.
        for edge=-2,2 do
            local l=Presentation.offsetStroke(N,line,box,edge*weight/4)
            local key=prefix..'S'..(edge+3)..'_'
            set(key..'VISIBLE',l and 1 or 0)
            if l then
                set(key..'X1',l.x1);set(key..'Y1',l.y1);set(key..'X2',l.x2);set(key..'Y2',l.y2)
            end
        end
    end
    function p:update(state,base,own,tacan,adf,powered)
        self:invalidate()
        local demand=false
        for _,side in ipairs({'PILOT','COPILOT'})do
            if get('AH6LMFD_'..side..'_POWER')>.5 and get('AH6LMFD_'..side..'_PAGE')>.5 and get('AH6LMFD_'..side..'_PAGE')<1.5 then demand=true end
        end
        if not powered or not demand then return end
        local frame=Projection.frame(N,state,base,own,tacan,style)
        local map=frame.map and not state.menu and (not state.info or state.infoPage==3)
        set('AH6LMAP_VISIBLE',map and 1 or 0)
        set('AH6LMAP_OWNX',frame.ownX);set('AH6LMAP_OWNY',frame.ownY);set('AH6LMAP_OWNANGLE',frame.ownAngle)
        set('AH6LMAP_OWNVISIBLE',frame.map and (frame.ownVisible or frame.ownArrow)and 1 or 0)
        set('AH6LMAP_OWNARROW',frame.ownArrow and 1 or 0)
        local ring=frame.orientation and own.magOffset and N.wrap(frame.orientation+own.magOffset)or 0
        set('AH6LMAP_RINGANGLE',ring)
        set('AH6LMAP_COMPASS',map and own.magnetic and state.mode<2 and not(state.info and state.infoPage==3)and 1 or 0)
        for _,pool in ipairs({{'W',64,frame.waypoints},{'F',48,frame.facilities}})do
            for i=1,pool[2]do
                local point=pool[3][i];local key='AH6LMAP_'..pool[1]..i..'_'
                set(key..'VISIBLE',point and 1 or 0)
                if point then
                    set(key..'X',point.x);set(key..'Y',point.y)
                    set(key..'LABELX',point.labelX);set(key..'LABELY',point.labelY)
                    set(key..'LABEL',point.showLabel==false and '' or
                        (point.active and '*'or point.selected and '*'or point.tuned and '+'or '')..point.label)
                end
            end
        end
        for i=1,128 do
            local line=map and frame.lines[i]or nil
            lines('AH6LMAP_L'..i..'_',line,line and line.kind=='route'and .024 or .014,style.box)
        end
        local radio=Presentation.radio(N,state,frame,own,adf.selected and adf or tacan,style.height/style.unit)
        set('AH6LMAP_RADIOVISIBLE',radio.visible and 1 or 0)
        set('AH6LMAP_RADIOCARD',radio.visible and radio.card and 1 or 0)
        set('AH6LMAP_RADIOAIRCRAFT',radio.visible and radio.only and 1 or 0)
        set('AH6LMAP_RADIOX',radio.x);set('AH6LMAP_RADIOY',radio.y);set('AH6LMAP_RADIOANGLE',radio.cardAngle)
        for i=1,10 do lines('AH6LMAP_R'..i..'_',radio.lines[i],.022,style.box)end
        set('AH6LMAP_READY',1)
    end
    return p
end
return M
