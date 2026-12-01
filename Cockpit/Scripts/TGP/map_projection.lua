-- Pure read-only projection of the AUTHORITATIVE ARGUS state. No navigation
-- controller, state:frame(), sequencing, facility-selection list or input writes.
local M={}
function M.frame(N,state,base,own,tacan,style)
    local box=style.box
    local f={waypoints={},facilities={},lines={},box=box,map=false,ownX=0,ownY=0,
        ownAngle=0,range=base.range,orientation=base.orientation,limited=false}
    if not base.map then return f end
    local center=own
    local plan=state.info and state.infoPage==3 and state.selected
    if plan then center=state.selected
    elseif state.mode==2 then
        center=state.arrCenter
        if not center and state.source=='GPS' then center=state.route[state.active] end
        if not center and state.source=='TACAN' then
            for _,p in ipairs(state.facilities)do
                if (p.kind=='T' or p.kind=='V') and tacan and p.label==tacan.ident then center=p;break end
            end
        end
    end
    if not center or not N.finite(base.orientation) or not N.finite(base.range) or base.range<=0 then return f end
    f.map=true
    local originY=state.mode==1 and not plan and style.enrouteOrigin or 0
    local scale=base.range*N.NM*(state.mode==1 and not plan and .74 or 1)
    local function project(p)return N.project(center,p,base.orientation,scale,originY)end
    local function line(a,b,kind)
        if #f.lines>=128 then f.limited=true;return end
        local ax,ay=project(a);local bx,by=project(b)
        local x1,y1,x2,y2=N.clip(ax,ay,bx,by,box)
        if x1 then f.lines[#f.lines+1]={x1=x1,y1=y1,x2=x2,y2=y2,kind=kind}end
    end
    f.ownX,f.ownY=project(own)
    if own.heading then f.ownAngle=-N.signed(own.heading-base.orientation)end
    f.ownVisible=N.inside(f.ownX,f.ownY,box)
    if not f.ownVisible then
        f.ownArrow=true
        local x,y=f.ownX,f.ownY
        local factor=math.min((box[2]-.10)/math.max(math.abs(x),1e-9),(box[4]-.10)/math.max(math.abs(y),1e-9))
        f.ownX,f.ownY=x*factor,y*factor;f.ownAngle=-math.atan2(x,y)
    end
    if plan then
        f.ownVisible=false;f.ownArrow=false
        for _,rw in ipairs(state.selected.runways or {})do line(rw.a,rw.b,'runway')end
        return f
    end
    local occupied={}
    if f.ownVisible then occupied[1]={f.ownX-.14,f.ownX+.14,f.ownY-.20,f.ownY+.14}end
    local function label(x,y,value,forced)
        local length=math.min(#value+1,48)*.115
        local offsets={{.17,.13},{.17,-.18},{-.17-length,.13},{-.17-length,-.18}}
        local function clear(r)
            for _,b in ipairs(occupied)do
                if r[1]<b[2]and r[2]>b[1]and r[3]<b[4]and r[4]>b[3]then return false end
            end
            return true
        end
        for _,offset in ipairs(offsets)do
            local lx,ly=x+offset[1],y+offset[2]
            local r={lx,lx+length,ly-.075,ly+.075}
            if r[1]>=box[1]and r[2]<=box[2]and r[3]>=box[3]and r[4]<=box[4]and clear(r)then
                occupied[#occupied+1]=r;return true,lx,ly
            end
        end
        if forced then
            local lx=N.clamp(x+.17,box[1],math.max(box[1],box[2]-length))
            local ly=N.clamp(y+.13,box[3]+.08,box[4]-.08)
            occupied[#occupied+1]={lx,lx+length,ly-.075,ly+.075};return true,lx,ly
        end
        return false,x,y
    end
    if #state.route>0 then
        local order={state.active}
        for i=1,#state.route do if i~=state.active then order[#order+1]=i end end
        for _,i in ipairs(order)do
            local p=state.route[i]
            if p then
                local x,y=project(p)
                if N.inside(x,y,box)then
                    if #f.waypoints<64 then
                        local show,lx,ly=label(x,y,p.label,i==state.active)
                        f.waypoints[#f.waypoints+1]={x=x,y=y,label=p.label,active=i==state.active,
                            showLabel=show,labelX=lx,labelY=ly}
                    else f.limited=true end
                end
            end
        end
        if state.active>1 and state.route[state.active] and not state.route[state.active].breakBefore then
            line(state.route[state.active-1],state.route[state.active],'route')
        end
        for i=2,#state.route do
            if i~=state.active and not state.route[i].breakBefore then line(state.route[i-1],state.route[i],'route')end
        end
    end
    local candidates={}
    if state.mode~=3 then
        for _,p in ipairs(state.facilities)do
            local x,y=project(p)
            if N.inside(x,y,box)then candidates[#candidates+1]={facility=p,x=x,y=y,distance=N.vector(own,p)}end
        end
    end
    table.sort(candidates,function(a,b)
        if (a.facility==state.selected)~=(b.facility==state.selected)then return a.facility==state.selected end
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.facility.id<b.facility.id
    end)
    for _,c in ipairs(candidates)do
        if #f.facilities>=48 then f.limited=true;break end
        local p=c.facility
        local show,lx,ly=label(c.x,c.y,p.label..'-'..p.kind,p==state.selected)
        f.facilities[#f.facilities+1]={x=c.x,y=c.y,label=p.label..'-'..p.kind,kind=p.kind,selected=p==state.selected,
            tuned=tacan and tacan.range and tacan.range>=0 and (p.kind=='T' or p.kind=='V') and p.label==tacan.ident,
            showLabel=show,labelX=lx,labelY=ly}
        for _,rw in ipairs(p.runways or {})do line(rw.a,rw.b,'runway')end
    end
    return f
end
return M
