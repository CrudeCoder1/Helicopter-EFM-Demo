-- Read-only HVR cues. References are pilot marks, never position/altitude hold.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function position(v)return finite(v.x)and finite(v.y)and finite(v.z)and
    math.abs(v.x)<=1e8 and math.abs(v.z)<=1e8 and math.abs(v.y)<=1e6 end
local function velocity(v)return finite(v.vx)and finite(v.vz)and math.abs(v.vx)<1500 and math.abs(v.vz)<1500 end
function M.new()
    local s={marks={},previous=nil,ax=nil,az=nil}
    function s:update(v,stamp)
        local previous=self.previous
        self.ax,self.az=nil,nil
        if velocity(v)and finite(stamp)then
            if previous then
                local dt=stamp-previous.stamp
                if dt>=.02 and dt<=.5 then
                    local dx,dz=v.vx-previous.vx,v.vz-previous.vz
                    -- Reject teleport/discontinuity cues, not real flight dynamics.
                    if math.abs(dx)<30 and math.abs(dz)<30 then self.ax=dx/dt;self.az=dz/dt end
                end
            end
            self.previous={vx=v.vx,vz=v.vz,stamp=stamp}
        else self.previous=nil end
    end
    function s:mark(side,v)
        if position(v)then self.marks[side]={x=v.x,y=v.y,z=v.z};return true end
        return false
    end
    function s:clear(side)self.marks[side]=nil end
    function s:frame(side,v)
        local f={VALID=0,VX=0,VY=0,AX=0,AY=0,ACC_VALID=0,DRIFT='REF NOT SET',HEIGHT='BOB-UP REF NOT SET',
            FORWARD='FWD --- KT',RIGHT='RIGHT --- KT',OFFSCALE='',REF=0}
        if not(velocity(v)and finite(v.yaw)and math.abs(v.yaw)<=2*math.pi+.01)then return f end
        local angle=-v.yaw;local c,d=math.cos(angle),math.sin(angle)
        local right,forward=v.vz*c-v.vx*d,v.vx*c+v.vz*d
        local speed=math.sqrt(right*right+forward*forward);local scale=.029/(20*.514444444)
        local gain=speed>20*.514444444 and 20*.514444444/speed or 1
        f.VALID=1;f.VX=right*scale*gain;f.VY=forward*scale*gain
        f.FORWARD=string.format('FWD %+05.1f KT',forward*1.943844492)
        f.RIGHT=string.format('RIGHT %+05.1f KT',right*1.943844492)
        if gain<1 then f.OFFSCALE='VELOCITY OFFSCALE'end
        if self.ax and self.az then
            local ar,af=self.az*c-self.ax*d,self.ax*c+self.az*d
            local length=math.sqrt(ar*ar+af*af);local limit=3
            local g=length>limit and limit/length or 1
            f.AX=ar*.018/limit*g;f.AY=af*.018/limit*g;f.ACC_VALID=1
        end
        local mark=self.marks[side]
        if mark and position(v)then
            f.REF=1;f.DRIFT=string.format('DRIFT %.0f FT',math.sqrt((v.x-mark.x)^2+(v.z-mark.z)^2)*3.280839895)
            f.HEIGHT=string.format('BOB-UP %+05.0f FT',(v.y-mark.y)*3.280839895)
        end
        return f
    end
    return s
end
return M
