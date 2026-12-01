-- Mission-local ordered plan over the existing point database. No file I/O,
-- aircraft/ARGUS writes, or automatic activation of a newly stored point.
local M={MAX=128}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function copy(rows)
    local out={};for i,row in ipairs(rows)do out[i]={id=row.id,legId=row.legId,breakBefore=row.breakBefore==true}end;return out
end
function M.attach(s)
    s.flightPlan={};s.planRevision=0;s.guidanceMode='COURSE';s.nextLegId=1
    function s:allocateLegId()local id=self.nextLegId;self.nextLegId=id+1;return id end
    function s:findId(id)
        for i,p in ipairs(self.route)do if p.id==id then return p,i end end
    end
    function s:planIndex(id)
        local active=self.activePlanIndex
        if active and self.flightPlan[active]and self.flightPlan[active].id==id then return active end
        for i,row in ipairs(self.flightPlan)do if row.id==id then return i end end
    end
    function s:previousPlanPoint()
        if self.direct then return end
        local target=self.route[self.selected];local i=target and self:planIndex(target.id)
        if not i or i<2 or self.flightPlan[i].breakBefore then return end
        return self:findId(self.flightPlan[i-1].id)
    end
    function s:mapLegs()
        local out={}
        for i=2,#self.flightPlan do
            local a=self:findId(self.flightPlan[i-1].id);local b=self:findId(self.flightPlan[i].id)
            if a and b and not self.flightPlan[i].breakBefore then out[#out+1]={a=a,b=b}end
        end
        return out
    end
    local load=s.load
    function s:load(raw,reason)
        load(self,raw,reason);self.flightPlan={}
        for _,p in ipairs(self.route)do
            p.kind='MISSION'
            self.flightPlan[#self.flightPlan+1]={id=p.id,legId=self:allocateLegId(),breakBefore=p.breakBefore==true}
        end
        self.planRevision=self.planRevision+1;self.guidanceMode='COURSE';self.headingBug=nil
        self.activePlanIndex=self.selected>0 and self.selected or nil
        self.resumePlanIndex=nil
    end
    function s:planDraft()
        return{rows=copy(self.flightPlan),revision=self.planRevision,browse=1}
    end
    function s:activatePlan(draft)
        if type(draft)~='table'or draft.revision~=self.planRevision then return false,'PLAN CHANGED / REOPEN'end
        if type(draft.rows)~='table'then return false,'INVALID PLAN'end
        if #draft.rows==0 then return false,'PLAN EMPTY / ADD A POINT'end
        if #draft.rows>M.MAX then return false,'PLAN FULL'end
        local seen={}
        for _,row in ipairs(draft.rows)do
            if type(row)~='table'or not self:findId(row.id)then return false,'POINT CHANGED / REOPEN'end
            -- Repeated facilities are valid at different legs; consecutive
            -- identical points cannot define a usable leg.
            if seen.last==row.id then return false,'ADJACENT DUPLICATE POINT'end
            seen[row.id]=true;seen.last=row.id
        end
        local active=self.flightPlan[self.direct and self.resumePlanIndex or self.activePlanIndex]
        local oldLeg=active and active.legId
        self.flightPlan=copy(draft.rows);self.planRevision=self.planRevision+1
        for _,p in ipairs(self.route)do p.routePoint=seen[p.id]==true end
        local retained
        for i,row in ipairs(self.flightPlan)do
            if row.legId and row.legId==oldLeg then retained=i end
            row.legId=row.legId or self:allocateLegId()
        end
        local row=self.flightPlan[retained or(#self.flightPlan>1 and 2 or 1)]
        local _,index=self:findId(row.id)
        self.selected=index;self.direct=false;self.resumeId=nil;self.resumePlanIndex=nil;self:resetSequence()
        self.activePlanIndex=retained or(#self.flightPlan>1 and 2 or 1)
        self.status=self.auto and'AUTO ROUTE'or'MANUAL ROUTE'
        return true,'FLIGHT PLAN ACTIVATED'
    end
    function s:stepPlan(direction)
        local p=self.route[self.selected];local i=p and self:planIndex(p.id)
        local n=math.max(1,math.min(#self.flightPlan,(i or 1)+direction))
        local row=self.flightPlan[n]
        if row then
            local _,index=self:findId(row.id)
            if index then self:manualSelect(index);self.activePlanIndex=n end
        end
    end
    function s:deletePoint(point)
        local _,index=self:findId(point.id)
        if not index or self.route[index]~=point then return false end
        table.remove(self.route,index)
        for i=#self.flightPlan,1,-1 do
            if self.flightPlan[i].id==point.id then
                for _,key in ipairs({'activePlanIndex','resumePlanIndex'})do
                    if self[key]==i then self[key]=nil elseif self[key]and self[key]>i then self[key]=self[key]-1 end
                end
                table.remove(self.flightPlan,i)
                if self.flightPlan[i]then self.flightPlan[i].breakBefore=true end
            end
        end
        self.planRevision=self.planRevision+1;self.previous=nil
        if self.selected==index then self.selected=0;self.status='SELECT DIRECT DESTINATION'
        elseif self.selected>index then self.selected=self.selected-1 end
        if self.route[index]then self.route[index].breakBefore=true end
        return true
    end
    local manualSelect,directTo=s.manualSelect,s.directTo
    function s:manualSelect(index)
        manualSelect(self,index)
        if not self.direct then
            self.activePlanIndex=nil
            local p=self.route[self.selected];self.activePlanIndex=p and self:planIndex(p.id)
            self.resumePlanIndex=nil;self.resumeId=nil
        end
    end
    function s:directTo(index)
        if self.route[index]and not self.direct then self.resumePlanIndex=self.activePlanIndex end
        return directTo(self,index)
    end
    function s:resume()
        if not self.direct then return true end
        local row=self.flightPlan[self.resumePlanIndex]
        local point,index
        if row then point,index=self:findId(row.id)end
        if not point or row.id~=self.resumeId then self.status='ROUTE POINT MISSING / SELECT MANUALLY';return false end
        local active=self.resumePlanIndex;self:manualSelect(index);self.activePlanIndex=active;return true
    end
    function s:update(own,stamp)
        local target=self.route[self.selected];self.sequenceReason=nil
        if self.auto and not self.direct and target and target.routePoint then
            if not(own and finite(own.x)and finite(own.z))then self.sequenceReason='AUTO WAIT POSITION'
            elseif not finite(stamp)then self.sequenceReason='AUTO WAIT CLOCK'
            elseif not finite(own.speed)or own.speed>=1500 then self.sequenceReason='AUTO WAIT VELOCITY'end
        end
        if not(self.auto and not self.direct and not self.complete and not self.suspended and target and target.routePoint
            and own and finite(own.x)and finite(own.z)and math.abs(own.x)<=1e8 and math.abs(own.z)<=1e8
            and finite(own.speed)and own.speed>=2.5 and own.speed<1500 and finite(stamp))then self.previous=nil;return end
        local old=self.previous;self.previous={x=own.x,z=own.z,stamp=stamp,target=target}
        if not old or old.target~=target then return end
        local dt=stamp-old.stamp;local travelled=math.sqrt((own.x-old.x)^2+(own.z-old.z)^2)
        if dt<=0 or dt>2 or travelled>math.max(200,own.speed*dt*4+30)or travelled<.1 then return end
        local distance=math.sqrt((target.x-own.x)^2+(target.z-own.z)^2)
        local before=math.sqrt((target.x-old.x)^2+(target.z-old.z)^2)
        local captured=distance<=100 and before>distance+.01
        local a=self:previousPlanPoint()
        if a then
            local dx,dz=target.x-a.x,target.z-a.z;local length=math.sqrt(dx*dx+dz*dz)
            if length>1 then
                local pa=((old.x-a.x)*dx+(old.z-a.z)*dz)/length
                local along=((own.x-a.x)*dx+(own.z-a.z)*dz)/length
                local error=(dx*(own.z-a.z)-dz*(own.x-a.x))/length
                captured=captured or(pa<length and along>=length and math.abs(error)<=200)
            end
        end
        if not captured then return end
        self.previous=nil
        local i=self:planIndex(target.id);local nextRow=i and self.flightPlan[i+1]
        local nextPoint,index
        if nextRow then nextPoint,index=self:findId(nextRow.id)end
        if nextPoint and not nextRow.breakBefore then self.selected=index;self.activePlanIndex=i+1;self.status='AUTO ROUTE'
        elseif nextRow then self.suspended=true;self.status='ROUTE GAP / MANUAL NEXT'
        else self.complete=true;self.status='END ROUTE'end
    end
    return s
end
return M
