-- Original source-aware heading scheduler: .5 s delay, then 10 deg/s.
-- Device simulation time only. No callback-rate repeat or catch-up bursts.
local M={DELAY=.5,INTERVAL=.1}
function M.new()
    local r={held={},down={},direction=0,remaining=M.DELAY}
    local function refresh(self)
        local minus,plus=false,false
        for _,row in pairs(self.held)do
            if row.delta<0 then minus=true else plus=true end
        end
        local direction=minus==plus and 0 or(minus and-1 or 1)
        if direction~=self.direction then self.direction=direction;self.remaining=M.DELAY end
    end
    function r:input(source,side,delta,pressed,enabled)
        if not pressed then self.down[source]=nil;self.held[source]=nil;refresh(self);return false end
        if self.down[source]then return false end
        self.down[source]=true
        if not enabled or(delta~=-1 and delta~=1)then return false end
        self.held[source]={side=side,delta=delta};refresh(self);return true
    end
    function r:cancel(side)
        for source,row in pairs(self.held)do if not side or row.side==side then self.held[source]=nil end end
        -- Preserve physical down latches until release, never reacquire on return.
        refresh(self)
    end
    function r:advance(dt,enabled)
        for source,row in pairs(self.held)do if not enabled(row.side)then self.held[source]=nil end end
        refresh(self)
        if type(dt)~='number'or dt~=dt or dt<=0 or dt>.1 then self.remaining=M.DELAY;return end
        if self.direction==0 then return end
        self.remaining=self.remaining-dt
        if self.remaining>1e-9 then return end
        self.remaining=self.remaining+M.INTERVAL
        -- A shared bug repeats once even if both heads/transports hold it.
        for _,row in pairs(self.held)do return row.side,self.direction end
    end
    return r
end
return M
