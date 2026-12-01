-- Independent modern navigation state. No ARGUS, device, actuator or DLL calls.
-- Local simulator-grid geometry; bearing reference is always explicit.
local M={RANGES={1,2,5,10,20,40},POINTS=32,LINES=96,MAX_ROUTE=128,BOX={-.061,.061,-.044,.044},
    MAP_RADIUS=.044,MAP_CENTER_Y=-.004,POINT_LIMIT_X=.055,POINT_LIMIT_Y=.041,
    ARRIVAL_M=100,PASS_CORRIDOR_M=200,LABEL_BOX={-.0006,.0140,-.0038,.0038}}
local pi=math.pi
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function coord(v)return finite(v)and math.abs(v)<=1e8 end
local function signed(v)return(v+pi)%(2*pi)-pi end
local function name(v,fallback)
    return(type(v)=='string'and v~=''and v or fallback):upper():gsub('[^A-Z0-9 %-]','-'):sub(1,16)
end
function M.clip(a,b)
    local x,y,dx,dy=a.x,a.y,b.x-a.x,b.y-a.y
    local lo,hi=0,1
    for _,pair in ipairs({{-dx,x-M.BOX[1]},{dx,M.BOX[2]-x},{-dy,y-M.BOX[3]},{dy,M.BOX[4]-y}})do
        local p,q=pair[1],pair[2]
        if math.abs(p)<1e-12 then if q<0 then return end
        else
            local t=q/p
            if p<0 then lo=math.max(lo,t)else hi=math.min(hi,t)end
            if lo>hi then return end
        end
    end
    if(hi-lo)*math.sqrt(dx*dx+dy*dy)<1e-9 then return end
    return{x1=x+lo*dx,y1=y+lo*dy,x2=x+hi*dx,y2=y+hi*dy}
end
function M.new()
    local s={route={},selected=0,range=3,headUp=false,status='LOADING MISSION ROUTE',
        auto=true,direct=false,complete=false,suspended=false,previous=nil,nextId=1}
    function s:resetSequence()self.previous=nil;self.complete=false;self.suspended=false end
    function s:allocateId()local id=self.nextId;self.nextId=id+1;return id end
    function s:manualSelect(index)
        index=#self.route>0 and math.max(1,math.min(#self.route,index))or 0
        local candidate=self.route[index]
        if candidate and not candidate.routePoint then return self:directTo(index)end
        self.selected=#self.route>0 and math.max(1,math.min(#self.route,index))or 0
        self.direct=false;self:resetSequence();self.status=self.auto and'AUTO ROUTE'or'MANUAL ROUTE'
    end
    function s:directTo(index)
        if not self.route[index]then return false end
        local p=self.route[self.selected]
        if not self.direct then self.resumeId=p and p.routePoint and p.id or nil end
        self.selected=index;self.direct=true;self:resetSequence();self.status='DIRECT / ROUTE SUSPENDED';return true
    end
    function s:resume()
        if not self.direct then return true end
        for i,p in ipairs(self.route)do
            if p.id and p.id==self.resumeId and p.routePoint then self:manualSelect(i);return true end
        end
        self.status='ROUTE POINT MISSING / SELECT MANUALLY';return false
    end
    function s:toggleAuto()self.auto=not self.auto;self.previous=nil end
    function s:load(raw,reason)
        if type(raw)=='table'and type(raw.points)=='table'then raw=raw.points end
        local indices={};self.route={};self.selected=0;self.nextId=1;self.direct=false;self.resumeId=nil;self:resetSequence()
        if type(raw)=='table'then
            for k in pairs(raw)do if finite(k)and k>=0 and k%1==0 then indices[#indices+1]=k end end
        end
        table.sort(indices);local previous,gap=nil,false
        for _,i in ipairs(indices)do
            if #self.route>=M.MAX_ROUTE then break end
            local p=raw[i]
            if previous and i~=previous+1 then gap=true end
            previous=i
            if type(p)=='table'and coord(p.x)and coord(p.y)then
                self.route[#self.route+1]={x=p.x,z=p.y,label=name(p.name,'WPT '..i),breakBefore=gap,
                    routePoint=true,id=self:allocateId()}
                if finite(p.alt)and(p.alt_type=='BARO'or p.alt_type=='MSL')then
                    self.route[#self.route].elevationFt=p.alt*3.280839895
                end
                gap=false
            else gap=true end
        end
        self.selected=#self.route>1 and 2 or #self.route
        self.status=#self.route>0 and(self.auto and'AUTO ROUTE'or'MANUAL ROUTE')or(reason or'NO MISSION ROUTE')
    end
    function s:update(own,stamp)
        local target=self.route[self.selected]
        self.sequenceReason=nil
        if self.auto and not self.direct and target and target.routePoint then
            if not(own and coord(own.x)and coord(own.z))then self.sequenceReason='AUTO WAIT POSITION'
            elseif not finite(stamp)then self.sequenceReason='AUTO WAIT CLOCK'
            elseif not finite(own.speed)or own.speed>=1500 then self.sequenceReason='AUTO WAIT VELOCITY'end
        end
        if not(self.auto and not self.direct and not self.complete and not self.suspended and target and target.routePoint and
            own and coord(own.x)and coord(own.z)and finite(own.speed)and own.speed>=2.5 and own.speed<1500 and finite(stamp))then
            self.previous=nil;return
        end
        local old=self.previous
        self.previous={x=own.x,z=own.z,stamp=stamp,target=target}
        if not old or old.target~=target then return end
        local dt=stamp-old.stamp;local travelled=math.sqrt((own.x-old.x)^2+(own.z-old.z)^2)
        if dt<=0 or dt>2 or travelled>math.max(200,own.speed*dt*4+30)or travelled<.1 then return end
        local distance=math.sqrt((target.x-own.x)^2+(target.z-own.z)^2)
        local before=math.sqrt((target.x-old.x)^2+(target.z-old.z)^2)
        local captured=distance<=M.ARRIVAL_M and before>distance+.01
        local a=self.route[self.selected-1]
        if a and not target.breakBefore then
            local dx,dz=target.x-a.x,target.z-a.z;local length=math.sqrt(dx*dx+dz*dz)
            if length>1 then
                local previousAlong=((old.x-a.x)*dx+(old.z-a.z)*dz)/length
                local along=((own.x-a.x)*dx+(own.z-a.z)*dz)/length
                local error=(dx*(own.z-a.z)-dz*(own.x-a.x))/length
                captured=captured or(previousAlong<length and along>=length and math.abs(error)<=M.PASS_CORRIDOR_M)
            end
        end
        if not captured then return end
        self.previous=nil
        local following=self.route[self.selected+1]
        if following and following.routePoint and not following.breakBefore then
            self.selected=self.selected+1;self.status='AUTO ROUTE'
        elseif following and following.routePoint then self.suspended=true;self.status='ROUTE GAP / MANUAL NEXT'
        else self.complete=true;self.status='END ROUTE'end
    end
    return s
end
function M.frame(s,own,view,spi,candidate)
    own=own or{}
    view=view or s
    local range=view.range or s.range
    local f={points={},lines={},VALID=0,OWN_VALID=0,OWN_ANGLE=0,DEST='NO WAYPOINT',BRG='BRG ---',DIST='DIST ---',
        TIME='ETE --:--',XTK='XTK ---',GS='GS ---',STATUS=s.status,RANGE=M.RANGES[range]..' NM',
        SPI_VALID=0,SPI_VISIBLE=0,SPI_OFFMAP=0,SPI_X=0,SPI_Y=0,SPI_LABEL_VISIBLE=0,SPI_LABEL_DX=0,SPI_LABEL_DY=0,
        CANDIDATE_VALID=0,CANDIDATE_VISIBLE=0,CANDIDATE_OFFMAP=0,CANDIDATE_AT_SPI=0,CANDIDATE_X=0,CANDIDATE_Y=0,
        CANDIDATE_LABEL='',CANDIDATE_LABEL_VISIBLE=0,CANDIDATE_LABEL_DX=0,CANDIDATE_LABEL_DY=0,
        ORIENTATION='GRID UP',SEQUENCE=s.direct and'DIRECT / AUTO SUSP'or s.complete and'END ROUTE'or
            s.suspended and'GAP / AUTO SUSP'or s.sequenceReason or(s.auto and'AUTO'or'MAN')}
    local target=s.route[s.selected]
    if target then f.DEST=string.format('%03d %s',s.selected,target.label)end
    if not(coord(own.x)and coord(own.z))then f.STATUS='POSITION UNAVAILABLE';return f end
    f.VALID=1
    local heading=finite(own.yaw)and math.abs(own.yaw)<=2*pi+.01 and(-own.yaw)%(2*pi)or nil
    local orientation=view.headUp and heading or 0
    f.ORIENTATION=view.headUp and(heading and'HDG UP'or'GRID UP / HDG INVALID')or'GRID UP'
    f.OWN_VALID=heading and 1 or 0;f.OWN_ANGLE=heading and-signed(heading-orientation)or 0
    local scale=M.MAP_RADIUS/(M.RANGES[range]*1852)
    local function project(p)
        local dx,dz=p.x-own.x,p.z-own.z
        return{x=(dz*math.cos(orientation)-dx*math.sin(orientation))*scale,
            y=(dx*math.cos(orientation)+dz*math.sin(orientation))*scale}
    end
    local function onMap(p)return math.abs(p.x)<M.POINT_LIMIT_X and math.abs(p.y)<M.POINT_LIMIT_Y end
    -- Caller supplies a fresh/coherent sensor snapshot, not the NAV selection
    -- or an unacknowledged slave request. This overlay never edits the database.
    if type(spi)=='table'and coord(spi.x)and coord(spi.z)then
        local xy=project(spi);f.SPI_VALID=1
        if onMap(xy)then
            f.SPI_VISIBLE=1;f.SPI_X=xy.x;f.SPI_Y=xy.y
            f.spi={x=xy.x,y=xy.y,label='SPI',selected=true}
        else f.SPI_OFFMAP=1 end
    end
    -- Explicit SET TGT is a separate outline overlay, not a sensor report.
    -- Resolve by object identity so a removed/replaced candidate cannot linger.
    local candidateIndex
    for i,p in ipairs(s.route)do if p==candidate then candidateIndex=i;break end end
    if candidateIndex and coord(candidate.x)and coord(candidate.z)then
        local xy=project(candidate);f.CANDIDATE_VALID=1
        f.CANDIDATE_LABEL=string.format('T%03d',candidateIndex)
        if onMap(xy)then
            if f.spi and(candidate.x-spi.x)^2+(candidate.z-spi.z)^2<=1 then
                f.CANDIDATE_AT_SPI=1 -- Live filled SPI wins over the outline.
            else
                f.CANDIDATE_VISIBLE=1;f.CANDIDATE_X=xy.x;f.CANDIDATE_Y=xy.y
                f.candidate={x=xy.x,y=xy.y,label=f.CANDIDATE_LABEL,selected=true}
            end
        else f.CANDIDATE_OFFMAP=1 end
    end
    local function line(a,b,kind)
        local l=M.clip(project(a),project(b));if not l then return end
        if kind==2 then l.kind=2;f.lines[#f.lines+1]=l;return end
        -- Dashed planned legs distinguish them from active/direct without colour.
        local dx,dy=l.x2-l.x1,l.y2-l.y1;local length=math.sqrt(dx*dx+dy*dy)
        for start=0,length,.0045 do
            if #f.lines>=M.LINES then break end
            local finish=math.min(length,start+.0025)
            f.lines[#f.lines+1]={x1=l.x1+dx*start/length,y1=l.y1+dy*start/length,
                x2=l.x1+dx*finish/length,y2=l.y1+dy*finish/length,kind=1}
        end
    end
    if target then
        local dx,dz=target.x-own.x,target.z-own.z;local distance=math.sqrt(dx*dx+dz*dz)
        local bearing=math.atan2(dz,dx);local reference='G'
        if heading and finite(own.magnetic)and own.magnetic>=0 and own.magnetic<=2*pi+.01 then
            bearing=bearing+signed(own.magnetic-heading);reference='M'
        end
        f.BRG=string.format('BRG %03d%s',math.floor(math.deg(bearing)%360+.5)%360,reference)
        if distance<1 then f.BRG='AT POINT'end
        f.DIST=string.format('%.2f NM',distance/1852)
        if finite(own.speed)and own.speed>=2.5 and own.speed<1500 then
            local seconds=distance/own.speed
            f.TIME=seconds<6000 and string.format('ETE %02d:%02d',math.floor(seconds/60),math.floor(seconds%60))or'ETE >99 MIN'
        end
        local a=s.previousPlanPoint and s:previousPlanPoint()or(not s.previousPlanPoint and s.route[s.selected-1])
        if a and(s.previousPlanPoint or not target.breakBefore)then
            local x,z=target.x-a.x,target.z-a.z;local length=math.sqrt(x*x+z*z)
            if length>1 then
                local error=(x*(own.z-a.z)-z*(own.x-a.x))/length
                f.XTK=string.format('XTK %.2f NM %s',math.abs(error)/1852,error>=0 and'R'or'L')
            end
        end
        if s.guidanceMode=='COURSE'and not s.direct and a then line(a,target,2)else line(own,target,2)end
    end
    if finite(own.speed)and own.speed>=0 and own.speed<1500 then f.GS=string.format('GS %.0f KT',own.speed*1.943844492)end
    local order={};if target then order[1]=s.selected end
    for i=1,#s.route do if i~=s.selected then order[#order+1]=i end end
    for _,i in ipairs(order)do
        local p=s.route[i];local xy=project(p)
        if #f.points<M.POINTS and onMap(xy)and(not view.declutter or i==s.selected)then
            f.points[#f.points+1]={x=xy.x,y=xy.y,label=string.format('%03d%s',i,p.target and'T'or''),
                selected=i==s.selected,target=p.target,spi=f.spi and(p.x-spi.x)^2+(p.z-spi.z)^2<=1 or false,
                candidate=f.candidate and(p.x-candidate.x)^2+(p.z-candidate.z)^2<=1 or false,
                showLabel=false,labelDx=0,labelDy=0}
        end
    end
    if s.mapLegs then
        for _,leg in ipairs(s:mapLegs())do if #f.lines>=M.LINES then break end;if not view.declutter then line(leg.a,leg.b,1)end end
    else
        for i=2,#s.route do
            if #f.lines>=M.LINES then break end
            if not view.declutter and not s.route[i].breakBefore then line(s.route[i-1],s.route[i],1)end
        end
    end
    -- SPI gets first label choice, then the candidate and NAV destination. Never paint
    -- identifiers through ownship/other symbols or through each other.
    local occupied={{-.004,.004,-.005,.005}}
    if f.spi then occupied[#occupied+1]={f.spi.x-.0032,f.spi.x+.0032,f.spi.y-.0032,f.spi.y+.0032}end
    local labels={};if f.spi then labels[1]=f.spi end
    if f.candidate then labels[#labels+1]=f.candidate end
    -- Tnnn already identifies the outlined point; do not duplicate its ordinary
    -- numeric label. Both overlays are independent of the 32 route-point slots.
    for _,p in ipairs(f.points)do if not p.candidate then labels[#labels+1]=p end end
    for _,p in ipairs(labels)do
        local r=p.selected and .0043 or .0020
        occupied[#occupied+1]={p.x-r,p.x+r,p.y-r,p.y+r}
    end
    local function clear(box)
        if box[1]<M.BOX[1]or box[2]>M.BOX[2]or box[3]<M.BOX[3]or box[4]>M.BOX[4]then return false end
        for _,o in ipairs(occupied)do
            if box[1]<o[2]and box[2]>o[1]and box[3]<o[4]and box[4]>o[3]then return false end
        end
        return true
    end
    for _,p in ipairs(labels)do
        p.showLabel=false;p.labelDx=0;p.labelDy=0
        for _,offset in ipairs({{.0055,.006},{.0055,-.006},{-.020,.006},{-.020,-.006},
            {.0055,.014},{-.020,.014},{.0055,-.014},{-.020,-.014}})do
            local x,y=p.x+offset[1],p.y+offset[2];local b=M.LABEL_BOX
            local box={x+b[1],x+b[2],y+b[3],y+b[4]}
            if clear(box)then
                p.showLabel=true;p.labelDx=offset[1];p.labelDy=offset[2];occupied[#occupied+1]=box;break
            end
        end
    end
    if f.spi then
        f.SPI_LABEL_VISIBLE=f.spi.showLabel and 1 or 0
        f.SPI_LABEL_DX=f.spi.labelDx;f.SPI_LABEL_DY=f.spi.labelDy
    end
    if f.candidate then
        f.CANDIDATE_LABEL_VISIBLE=f.candidate.showLabel and 1 or 0
        f.CANDIDATE_LABEL_DX=f.candidate.labelDx;f.CANDIDATE_LABEL_DY=f.candidate.labelDy
    end
    return f
end
return M
