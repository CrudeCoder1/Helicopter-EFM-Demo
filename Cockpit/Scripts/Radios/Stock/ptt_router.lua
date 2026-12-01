-- SPDX-License-Identifier: GPL-3.0-only
-- Press-owned routing only. NEVER opens a microphone, calls VOIP, or sends RF.
local M={}
function M.new(emit,radios)
    local s={selected=0,owner=0,held=false,release_required=true,available={[16]=false,[17]=false,[18]=false},starts=0,stops=0}
    for _,id in ipairs(radios or{})do s.available[id]=false end
    local function stop(reason)
        if s.owner~=0 then
            local old=s.owner;s.owner=0;s.stops=s.stops+1;emit('stop',old,reason)
        end
    end
    function s:select(id)
        if self.available[id]==nil then id=0 end
        if id~=self.selected then stop('selection_changed');self.selected=id end
    end
    function s:availability(id,on)
        if self.available[id]==nil then return false end
        self.available[id]=on==true
        if not self.available[id] and self.owner==id then stop('power_or_readiness_lost') end
        return true
    end
    function s:press()
        if self.held then return false end
        self.held=true
        if self.release_required or not self.available[self.selected] then return false end
        self.owner=self.selected;self.starts=self.starts+1;emit('start',self.owner,'press');return true
    end
    function s:release()
        self.held=false;self.release_required=false;stop('release')
    end
    function s:shutdown()
        stop('shutdown');self.held=false;self.release_required=true;self.selected=0
        for id in pairs(self.available)do self.available[id]=false end
    end
    return s
end
return M
