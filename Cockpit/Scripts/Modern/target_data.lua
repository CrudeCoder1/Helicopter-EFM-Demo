-- Fresh, coherent native terrain-LOS snapshot and a manual slave mailbox.
-- Never fabricates an object track, fires a weapon, or enables the laser.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
function M.snapshot(get,now)
    if get('AH6LCAMERA_TARGET_PROTOCOL')~=1 then return nil,'TARGET UNAVAILABLE'end
    if get('AH6LCAMERA_TARGET_VALID')~=1 or get('AH6LCAMERA_POWER')~=1 or get('AH6LTGP_INSTALLED')~=1 then
        return nil,'NO VALID TGP TERRAIN LOS'
    end
    local seq=get('AH6LCAMERA_TARGET_SEQ');local stamp=get('AH6LCAMERA_TARGET_TIME')
    local x,y,z=get('AH6LCAMERA_TARGET_X'),get('AH6LCAMERA_TARGET_Y'),get('AH6LCAMERA_TARGET_Z')
    local kind=get('AH6LCAMERA_TARGET_KIND')
    -- Old backends publish stationary reports only and leave this optional
    -- handle at zero. New backends publish moving LOS for SPI, not for STORE.
    local moving=get('AH6LCAMERA_TARGET_MOVING')
    if not(finite(seq)and seq>0 and seq%1==0 and finite(stamp)and finite(now))or now<stamp or now-stamp>.5 or
        not(finite(x)and finite(y)and finite(z))or math.abs(x)>1e8 or math.abs(z)>1e8 or y< -2000 or y>30000 or
        (kind~=1 and kind~=2)or(moving~=0 and moving~=1)then return nil,'STALE / INVALID TGP POSITION'end
    if get('AH6LCAMERA_TARGET_SEQ')~=seq or get('AH6LCAMERA_TARGET_VALID')~=1 then return nil,'TGP SNAPSHOT CHANGED / RETRY'end
    return{x=x,y=y,z=z,stamp=stamp,sequence=seq,kind=kind,moving=moving==1,source='TGP TERRAIN ESTIMATE'}
end
function M.new(get,set,clock)
    local m={sequence=0,pending=nil}
    set('AH6LNAV_SLAVE_SEQ',0);set('AH6LNAV_SLAVE_PROTOCOL',1)
    function m:request(point,side)
        if self.pending then return nil,'SLAVE PENDING / WAIT FOR ACK'end
        if get('AH6LCAMERA_TARGET_PROTOCOL')~=1 then return nil,'TARGET UNAVAILABLE'end
        if get('AH6LCAMERA_POWER')~=1 or get('AH6LTGP_INSTALLED')~=1 then return nil,'SHOW TGP ON A POWERED MFD'end
        local y=point and finite(point.elevationFt)and point.elevationFt/3.280839895 or nil
        local now=clock()
        if not(point and finite(point.x)and finite(point.z)and finite(y)and finite(now))or
            math.abs(point.x)>1e8 or math.abs(point.z)>1e8 or y< -2000 or y>30000 then return nil,'VALID TARGET ELEVATION REQUIRED'end
        self.sequence=self.sequence+1
        set('AH6LNAV_SLAVE_X',point.x);set('AH6LNAV_SLAVE_Y',y);set('AH6LNAV_SLAVE_Z',point.z)
        set('AH6LNAV_SLAVE_TIME',now);set('AH6LNAV_SLAVE_SEQ',self.sequence)
        self.pending={sequence=self.sequence,side=side,stamp=now,label=point.label or'POINT'}
        return true,'SLAVE REQUESTED '..self.pending.label..' / VERIFY ACK'
    end
    function m:acknowledge()
        local p=self.pending;if not p then return end
        local now=clock()
        if get('AH6LCAMERA_SLAVE_ACK_SEQ')==p.sequence then
            local status=get('AH6LCAMERA_SLAVE_STATUS')
            local message=({[1]='SLAVED '..p.label..' / VERIFY LOS / LASER RESET',[2]='SLAVE INHIBITED / SENSOR OFF',
                [3]='SLAVE INVALID REQUEST',[4]='SLAVE OUT OF LIMITS / OLD POINT KEPT',[5]='SLAVE REQUEST EXPIRED'})[status]or'SLAVE ACK INVALID'
            self.pending=nil;return p.side,message
        elseif not finite(now)or now<p.stamp or now-p.stamp>1 then
            self.pending=nil;return p.side,'NO SLAVE ACK / RETRY'
        end
    end
    return m
end
function M.store(state,snapshot,describe)
    if snapshot and snapshot.moving then return nil,'STOP SLEW BEFORE STORE'end
    if #state.route>=128 then return nil,'WAYPOINT DATABASE FULL'end
    if not snapshot or not(finite(snapshot.x)and finite(snapshot.y)and finite(snapshot.z))or
        math.abs(snapshot.x)>1e8 or math.abs(snapshot.z)>1e8 then return nil,'NO VALID TGP TERRAIN LOS'end
    local ok,geo=pcall(describe,snapshot)
    if not ok or type(geo)~='table'or not(finite(geo.lat)and finite(geo.lon))or
        math.abs(geo.lat)>89.9 or math.abs(geo.lon)>180 then return nil,'MAP COORD CONVERSION UNAVAILABLE'end
    local elevation=snapshot.y*3.280839895
    if not finite(elevation)or elevation< -1500 or elevation>30000 then return nil,'TARGET ELEVATION OUTSIDE DATA LIMITS'end
    local serial=1;local label
    repeat
        label=string.format('TGT %03d',serial);serial=serial+1
        local used=false;for _,p in ipairs(state.route)do if p.label==label then used=true;break end end
        if not used then break end
    until serial>129
    state.route[#state.route+1]={x=snapshot.x,z=snapshot.z,lat=geo.lat,lon=geo.lon,elevationFt=elevation,
        label=label,id=state:allocateId(),user=true,target=true,routePoint=false,breakBefore=true,
        source='TGP TERRAIN ESTIMATE',targetKind=snapshot.kind,captureSequence=snapshot.sequence,capturedAt=snapshot.stamp}
    return #state.route,label..' STORED / TERRAIN ESTIMATE'
end
return M
