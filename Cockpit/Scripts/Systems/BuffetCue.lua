-- Auditory cue only. No aerodynamic or control force changes.
-- ETL is a provisional normalized-flow proxy; VRS activity reconstructs the
-- r12 target difference from existing FM telemetry, not a measured VRS state.
local M={}
local function clamp(x,a,b)return math.max(a,math.min(b,x)) end
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<1e6 end
local function smooth(x)x=clamp(x,0,1);return x*x*(3-2*x) end
local function hermite(x,a,b,ya,yb,da,db)
    local h=b-a;local t=(x-a)/h
    return (2*t^3-3*t^2+1)*ya+(t^3-2*t^2+t)*h*da+(-2*t^3+3*t^2)*yb+(t^3-t^2)*h*db
end
local function momentum(x,z)
    local lo,hi=0,2
    if z>=0 then local speed=math.sqrt(x*x+z*z);hi=speed>1 and 1/speed or 1
    elseif x>=.75 then hi=1/x end
    for i=1,56 do
        local m=(lo+hi)*.5
        if m*math.sqrt(x*x+(z+m)^2)<1 then lo=m else hi=m end
    end
    return (lo+hi)*.5
end
local function axial(z)
    if z>=-.2 then return 2/(math.sqrt(z*z+4)+z) end
    if z<=-2.1 then return 2/(-z+math.sqrt(z*z-4)) end
    local D,N,X,B=-.2,-.45,-1.5,-2.1
    local atD=D+2/(math.sqrt(D*D+4)+D)
    local slopeD=.5+D/(2*math.sqrt(D*D+4))
    local atB=B+2/(-B+math.sqrt(B*B-4))
    local slopeB=.5-B/(2*math.sqrt(B*B-4))
    local total
    if z>=N then total=hermite(z,N,D,.85,atD,0,slopeD)
    elseif z>=X then total=hermite(z,X,N,1.25,.85,0,0)
    else total=hermite(z,B,X,atB,1.25,slopeB,0) end
    return total-z
end
function M.baseline(ct,mu,z)
    if not(finite(ct) and finite(mu) and finite(z)) or ct<=0 then return 0 end
    local vh=math.sqrt(ct/2);local x=math.abs(mu)/vh
    if z>=-.2 or x>=.95 then return vh*momentum(x,z) end
    local f=smooth(x/.95);local descent=smooth((-z-.2)/.25)
    local reg=(.95*.95-x*x)/.95;local effective=math.sqrt(x*x+reg*reg)
    local target=(1-f)*axial(z)+f*momentum(effective,z)
    if descent<1 then
        local normal=momentum(x,z)+(1-f)*(axial(z)-momentum(0,z))
        target=normal+(target-normal)*descent
    end
    return vh*target
end
function M.targets(ct,mu,z,target,nr,profile,revision,tailAngle,tailVx,tailVz)
    if not(finite(ct) and finite(mu) and finite(z) and finite(target) and finite(nr)
       and finite(profile) and finite(revision)) or ct<=1e-8 or nr<50 or target<=0 then return 0,0,0 end
    local vh=math.sqrt(ct/2);local x=math.abs(mu)/vh
    -- Disc in-plane flow / induced-velocity scale; not a validated ETL onset.
    local etl=smooth((x-.35)/.30)*(1-smooth((x-1.15)/.50))
    local vrs=0
    if ((profile==1 and revision==12) or (profile==0 and revision==7)) and z<-.2 and x<.95 then
        local delta=(target-M.baseline(ct,mu,z))/vh
        -- Initial audition scaling; zero-ish mismatch ignored and output bounded.
        vrs=smooth((delta-.01)/.18)
    end
    local tail=0
    if finite(tailAngle) and finite(tailVx) and finite(tailVz) then
        local angle=tailAngle;local speed=math.sqrt(tailVx*tailVx+tailVz*tailVz)
        -- Provisional positive-angle tail cue: matches the marked deceleration
        -- side, but sign alone is not a general deceleration detector. Fade
        -- out at reverse-flow angles and in nearly stagnant flow.
        tail=smooth((angle-11)/8)*(1-smooth((angle-35)/25))*smooth((speed-20)/25)
    end
    return etl*(1-vrs),vrs,tail
end
function M.new(dt)
    local state={level=0}
    function state:update(ct,mu,z,target,nr,profile,revision,tailAngle,tailVx,tailVz)
        local etl,vrs,tail=M.targets(ct,mu,z,target,nr,profile,revision,tailAngle,tailVx,tailVz)
        -- ETL audio disabled again; preserve the calculated diagnostic.
        local desired=math.max(vrs,tail*.85)
        local tau=desired>self.level and .35 or .8
        self.level=self.level+(desired-self.level)*(1-math.exp(-dt/tau))
        if not finite(nr) or nr<10 then self.level=0 end
        return self.level,etl,vrs,tail
    end
    return state
end
function M.newCyclic(dt)
    local state={level=0,rateX=0,rateY=0}
    function state:update(stickPitch,stickRoll,nr)
        local sane=finite(stickPitch) and finite(stickRoll) and finite(nr) and nr>=50
            and math.abs(stickPitch)<=110 and math.abs(stickRoll)<=110
        if not sane then
            self.lastPitch=nil;self.rateX=0;self.rateY=0
        else
            if not self.lastPitch then self.lastPitch=stickPitch;self.lastRoll=stickRoll end
            -- DBG_STICK_* values are percentages. Convert to normalized stick
            -- travel per second; filter signed derivatives before magnitude.
            local k=1-math.exp(-dt/.025)
            self.rateX=self.rateX+((stickPitch-self.lastPitch)/(100*dt)-self.rateX)*k
            self.rateY=self.rateY+((stickRoll-self.lastRoll)/(100*dt)-self.rateY)*k
            self.lastPitch=stickPitch;self.lastRoll=stickRoll
        end
        local speed=math.sqrt(self.rateX*self.rateX+self.rateY*self.rateY)
        -- Isolation audition: two-axis magnitude; silent at or below 100%
        -- normalized travel/s, smoothly rising to full at 300%/s.
        local desired=sane and smooth((speed-1.00)/2.00) or 0
        -- At the 50 ms cockpit update cadence this release is effectively
        -- one or two updates; it cannot respond faster than the update rate.
        local tau=desired>self.level and .04 or .016
        self.level=self.level+(desired-self.level)*(1-math.exp(-dt/tau))
        if not finite(nr) or nr<10 then self.level=0 end
        return self.level,desired
    end
    return state
end
return M
