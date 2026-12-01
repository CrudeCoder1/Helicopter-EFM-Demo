-- Read-only received-bearing adapter. Tuning belongs to ARC-182; the GPS route
-- and TACAN are never changed here. Native receiver access is optional/fail-closed.
local M={}
function M.new(N,loadNative)
    local s={nextSample=0,lastTime=nil,key=nil,cached=nil,attempted=false}
    local function clear(self)self.cached=nil;self.nextSample=0 end
    function s:sample(now,radio,own)
        local out={kind='ADF',selected=radio.selected==true,valid=false,frequency=radio.frequency,reason='DF OFF'}
        if not out.selected then clear(self);self.key=nil;return out end
        if not radio.powered then clear(self);self.key=nil;out.reason='RADIO OFF';return out end
        if not N.finite(now) or now<0 then clear(self);out.reason='CLOCK INVALID';return out end
        local device=radio.device or 18
        if(device~=18 and device~=24)or not N.finite(radio.frequency) or radio.frequency<(device==24 and 30e6 or 108e6) or radio.frequency>=400e6
            or (radio.modulation~=0 and radio.modulation~=1) then clear(self);out.reason='TUNING INVALID';return out end
        if not N.finite(own.x) or not N.finite(own.z) then clear(self);out.reason='POSITION INVALID';return out end
        if not N.finite(own.gridHeading) or not N.finite(own.magnetic) then clear(self);out.reason='HEADING INVALID';return out end
        local key=device..'/'..tostring(radio.frequency)..'/'..radio.modulation..'/'..tostring(radio.revision)
        if self.key~=key or (self.lastTime and now<self.lastTime) then clear(self);self.key=key end
        self.lastTime=now
        if not self.attempted then
            self.attempted=true
            local ok,native=pcall(loadNative)
            if ok and type(native)=='table' and native.version==1 and type(native.sample)=='function' then self.native=native end
        end
        if not self.native then out.reason='BACKEND UNAVAILABLE';return out end
        if device==24 and self.native.radio3_ADF~=true then clear(self);out.reason='BACKEND UNAVAILABLE';return out end
        if now>=self.nextSample then
            self.nextSample=now+.1 -- 10 Hz reception; ARGUS orientation still updates at 30 Hz
            local ok,value=pcall(self.native.sample,radio.frequency,radio.modulation,own.x,own.z,device)
            self.cached=ok and type(value)=='table' and value or {reason='BACKEND FAULT'}
            self.sampleTime=now
        end
        local value=self.cached
        if not value or not N.finite(self.sampleTime) or now-self.sampleTime>.35 then out.reason='STALE SIGNAL';return out end
        out.reason=type(value.reason)=='string' and value.reason:sub(1,32) or 'NO SIGNAL'
        if value.valid==1 and N.finite(value.gridBearing) and value.gridBearing>=0 and value.gridBearing<2*math.pi
            and N.finite(value.quality) and value.quality>0 then
            -- Native bearing is CW from local grid X; yaw/magnetic sensors supply
            -- the matching magnetic reference without needing powered GPS.
            out.bearing=math.deg(N.wrap(value.gridBearing-own.gridHeading+own.magnetic))
            out.valid=true;out.quality=value.quality;out.reason='RECEIVING'
        end
        return out
    end
    return s
end
return M
