-- Numeric parameter ring between independent avLuaDevice states. No shared tables.
-- Payload first, slot serial next, head last. A bad batch is never partly applied.
local M={VERSION=1,SLOTS=64}
local function integer(v)return type(v)=='number' and v==math.floor(v) and v>=0 and v<1e9 end
function M.new(param)
    local h={}
    local function get(n)h[n]=h[n] or param('TNL_LINK_'..n);return h[n]:get()end
    local function set(n,v)h[n]=h[n] or param('TNL_LINK_'..n);h[n]:set(v)end
    local s={}
    function s:reset()
        self.generation=(get('GEN')+1)%1000000;self.head=0
        set('VERSION',M.VERSION);set('HEAD',0);set('ACK',0);set('GEN',self.generation)
    end
    function s:heartbeat(time)set('TIME',time)end
    function s:send(code,value,time)
        local ack=get('ACK')
        if not integer(ack) or ack>self.head or self.head-ack>=M.SLOTS then self:reset();set('FAULT',get('FAULT')+1);return false end
        local seq=self.head+1;local p=((seq-1)%M.SLOTS+1)..'_'
        set(p..'CODE',code);set(p..'VALUE',value);set(p..'TIME',time)
        set(p..'GEN',self.generation);set(p..'SEQ',seq);set('HEAD',seq);self.head=seq
        return true
    end
    function s:receive(time)
        local head,gen=get('HEAD'),get('GEN')
        if get('VERSION')~=M.VERSION then return {},'NO LINK' end
        if not integer(head) or not integer(gen) then return {},'BAD FRAME' end
        local changed=self.seenGeneration~=gen
        if changed then self.seenGeneration=gen;self.tail=0 end
        local tail=self.tail or 0
        local function reject(reason)self.tail=head;set('ACK',head);return {},reason end
        if head<tail or head-tail>M.SLOTS then return reject('INPUT OVERRUN') end
        local beat=get('TIME')
        if type(time)~='number' or time~=time or type(beat)~='number' or beat~=beat or time<beat-.01 or time-beat>1 then
            return reject('LINK STALE')
        end
        local out={}
        for seq=tail+1,head do
            local p=((seq-1)%M.SLOTS+1)..'_'
            local code,value,stamp=get(p..'CODE'),get(p..'VALUE'),get(p..'TIME')
            if get(p..'SEQ')~=seq or get(p..'GEN')~=gen or not integer(code) or code<1 or code>11
                or (code<=2 and value~=1 and value~=-1) or (code>2 and value~=1 and value~=0)
                or type(stamp)~='number' or stamp~=stamp or time<stamp-.01 or time-stamp>2 then return reject('BAD INPUT') end
            out[#out+1]={code=code,value=value}
        end
        if get('HEAD')~=head or get('GEN')~=gen then return {},'TORN FRAME' end
        self.tail=head;set('ACK',head)
        return out,changed and 'RESET' or nil
    end
    return s
end
return M
