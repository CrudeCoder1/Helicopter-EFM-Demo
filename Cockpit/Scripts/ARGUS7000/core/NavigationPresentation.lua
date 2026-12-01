-- Pure presentation mathematics. Received ARC-182 DF and TACAN use the manual's
-- ADF drawing conventions; this is not a claim of an authentic TACAN adapter.
local M = {RADIO_LINES=10}
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
function M.offsetStroke(N,line,box,offset)
    if not line then return nil end
    local dx,dy=line.x2-line.x1,line.y2-line.y1;local length=math.sqrt(dx*dx+dy*dy)
    if length<1e-9 then return nil end
    local x,y=-dy/length*offset,dx/length*offset
    local x1,y1,x2,y2=N.clip(line.x1+x,line.y1+y,line.x2+x,line.y2+y,box)
    if x1 then return {x1=x1,y1=y1,x2=x2,y2=y2} end
end
function M.routeStroke(N,line,box,offset)
    if not line or line.kind~='route' then return nil end
    return M.offsetStroke(N,line,box,offset)
end
function M.duration(seconds)
    if not finite(seconds) or seconds<0 or seconds>=100*3600 then return '--:--:--' end
    seconds=math.floor(seconds+.5)
    if seconds>=100*3600 then return '--:--:--' end
    return string.format('%02d:%02d:%02d',math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
end
function M.time(own,guidance,clock,mode)
    local t={label=mode=='ETE' and 'ETE' or 'ETA',text='--:--:--',eteText='--:--:--',etaText='--:--:--'}
    -- Manual pp.4/23: distance/groundspeed, not the receiver's closing-speed TTG.
    -- TACAN retains its measured slant range; no silent GPS waypoint substitution.
    if guidance.valid and own.valid and finite(own.speed) and own.speed>=2.5 and finite(guidance.distance) and guidance.distance>=0 then
        local seconds=guidance.distance*1852/own.speed
        if finite(seconds) and seconds<100*3600 then t.ete=seconds;t.eteText=M.duration(seconds) end
    end
    if t.ete and finite(clock) and clock>=0 then
        local arrival=math.floor(clock%86400+t.ete+.5)
        t.day=math.floor(arrival/86400);t.eta=arrival%86400;t.etaText=M.duration(t.eta)
    end
    if mode=='ETE' then t.text=t.eteText
    else t.text=t.etaText;if t.day and t.day>0 then t.label='ETA+'..t.day end end
    return t
end
function M.received(t)
    return t and finite(t.range) and t.range>=0 and finite(t.bearing) and t.bearing>=0 and t.bearing<=360
        and type(t.ident)=='string' and t.ident:find('%S')~=nil
end
function M.receivedBearing(t)
    if t and t.kind=='ADF' then
        return t.valid==true and finite(t.bearing) and t.bearing>=0 and t.bearing<360
    end
    return M.received(t)
end
function M.radio(N,state,frame,own,tacan,aspect,depRadius)
    local r={lines={},visible=false,card=false,x=0,y=0,cardAngle=0,angle=0,only=false}
    if not state.radioOverlay or state.menu or state.info or not M.receivedBearing(tacan) or not finite(own.magnetic) then return r end
    local a,radius
    if not own.valid then
        r.only=true;r.card=true;radius=math.min(.90,.68*(aspect or 2));a=math.rad(tacan.bearing)-own.magnetic;r.cardAngle=own.magnetic
    elseif frame.map and finite(frame.orientation) and finite(own.magOffset) then
        r.x,r.y=frame.ownX,frame.ownY
        a=math.rad(tacan.bearing)-(frame.orientation+own.magOffset)
        r.cardAngle=frame.orientation+own.magOffset
        radius=state.mode==1 and .94/.74 or state.mode==3 and math.min(.90,.68*(aspect or 2)) or .94
        -- Match the fitted DEP rose without changing reception or any bearing.
        if state.mode==0 and finite(depRadius) and depRadius>0 then radius=depRadius end
        r.card=state.mode==3
    else return r end
    r.angle=-N.signed(a)
    local box=frame.box or {-.96,.96,-.72*(aspect or 2),.72*(aspect or 2)}
    local function segment(x1,y1,x2,y2)
        local ax,ay,bx,by=N.clip(x1,y1,x2,y2,box)
        if ax then r.lines[#r.lines+1]={x1=ax,y1=ay,x2=bx,y2=by} end
    end
    if state.mode==2 and not r.only then
        -- Manual p.14: only an on-screen aircraft gets an ARR vector, never the
        -- off-screen substitute arrow. Direction is received bearing, not database.
        if not frame.ownVisible or frame.ownArrow then return r end
        segment(r.x,r.y,r.x+.60*math.sin(a),r.y+.60*math.cos(a))
        r.kind='vector'
    else
        local sn,cs=math.sin(a),math.cos(a)
        local function point(x,y)return r.x+x*cs+y*sn,r.y-x*sn+y*cs end
        local function stroke(x1,y1,x2,y2)
            local ax,ay=point(x1,y1);local bx,by=point(x2,y2);segment(ax,ay,bx,by)
        end
        -- Broad hollow triangle with a short double-line shaft and opposing tail.
        -- Leave the middle empty instead of drawing a needle through the aircraft.
        local head={{0,radius},{-.105,radius-.14},{.105,radius-.14}}
        for i,p in ipairs(head) do local q=head[i%#head+1];stroke(p[1],p[2],q[1],q[2]) end
        stroke(-.025,radius-.14,-.025,radius-.33);stroke(.025,radius-.14,.025,radius-.33)
        stroke(-.018,-radius,-.018,-radius+.25);stroke(.018,-radius,.018,-radius+.25)
        r.kind='rose'
    end
    r.visible=#r.lines>0
    return r
end
return M
