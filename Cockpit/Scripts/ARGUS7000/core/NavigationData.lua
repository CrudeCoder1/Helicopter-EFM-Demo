-- Read-only loaded-terrain adapter. No file execution, mission/world inventory,
-- vendor writes, global beacon replacement or shared Lua-state assumptions.
local M = {}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
function M.call(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a,b,c=pcall(fn,...);if ok then return a,b,c end
end
function M.keys(t)
    local out={};if type(t)=='table' then for k in pairs(t) do out[#out+1]=k end end
    table.sort(out,function(a,b) if type(a)==type(b) and type(a)=='number' then return a<b end;return tostring(a)<tostring(b) end)
    return out
end
function M.label(s,fallback)
    if type(s)~='string' or s=='' then s=fallback or '-' end
    return s:upper():gsub('[^A-Z0-9 ./+%-]','-'):sub(1,48)
end
function M.point(T,x,z)
    if not finite(x) or not finite(z) or math.abs(x)>1e8 or math.abs(z)>1e8 then return nil end
    local p={x=x,z=z}
    local lat,lon=M.call(T and T.convertMetersToLatLon,x,z)
    if finite(lat) and finite(lon) and math.abs(lat)<=90 and math.abs(lon)<=180 then p.lat,p.lon=lat,lon end
    return p
end
function M.route(raw,T)
    local out={};local rejected=0;local gap=false
    for _,id in ipairs(M.keys(raw)) do
        local r=raw[id]
        local p=type(r)=='table' and M.point(T,r.x,r.y)
        if p then
            p.source_id=id;p.id='route:'..tostring(id)
            p.label=M.label(r.name,'WPT'..tostring(id));p.altitude=finite(r.alt) and r.alt or nil
            p.speed=finite(r.speed) and r.speed or nil;p.breakBefore=gap;gap=false;out[#out+1]=p
        else rejected=rejected+1;gap=true end
    end
    return out,rejected
end
function M.facilities(T,getRelated)
    T=T or {};local out={};local status={airfields=false,beacons=false,radio=false,runway_errors=0}
    local airfields=M.call(getRelated,'Airdromes')
    if type(airfields)~='table' or next(airfields)==nil then airfields=M.call(T.GetTerrainConfig,'Airdromes') end
    local radios=M.call(T.getRadio);local radioById={}
    if type(radios)=='table' then
        status.radio=true
        for _,r in pairs(radios) do if type(r)=='table' and r.radioId then radioById[r.radioId]=r end end
    end
    if type(airfields)=='table' then
        status.airfields=true
        for _,id in ipairs(M.keys(airfields)) do
            local a=airfields[id];local ref=type(a)=='table' and a.reference_point
            local p=type(ref)=='table' and M.point(T,ref.x,ref.y)
            if p then
                p.id='airfield:'..tostring(id);p.source_id=id;p.kind='A'
                p.name=M.label(a.display_name or (a.names and a.names.en),tostring(id))
                p.label=M.label(a.code or a.icao or a.ICAO,p.name):sub(1,12)
                p.abandoned=a.abandoned;p.civilian=a.civilian;p.runways={};p.radios={}
                -- A ground sample is not a surveyed field elevation or obstacle clearance.
                p.ground_height=M.call(T.GetHeight,p.x,p.z)
                if not finite(p.ground_height) then p.ground_height=nil end
                for _,radioId in pairs(type(a.radio)=='table' and a.radio or {}) do
                    local radio=radioById[radioId]
                    if radio then
                        for _,f in pairs(type(radio.frequency)=='table' and radio.frequency or {}) do
                            local hz=type(f)=='table' and (f.frequency or f[2])
                            local modulation=type(f)=='table' and (f.modulation or f[1])
                            if finite(hz) and hz>0 then
                                p.radios[#p.radios+1]={hz=hz,modulation=modulation,roles=radio.role}
                            end
                        end
                    end
                end
                table.sort(p.radios,function(a,b)return a.hz<b.hz end)
                if type(a.roadnet)=='string' then
                    local runways=M.call(T.getRunwayList,a.roadnet)
                    if type(runways)~='table' then status.runway_errors=status.runway_errors+1 end
                    for _,rid in ipairs(M.keys(runways)) do
                        local rw=runways[rid]
                        if type(rw)=='table' then
                            local a1=M.point(T,rw.edge1x,rw.edge1y);local a2=M.point(T,rw.edge2x,rw.edge2y)
                            if a1 and a2 then p.runways[#p.runways+1]={a=a1,b=a2,label=M.label(tostring(rw.edge1name or '?')..'/'..tostring(rw.edge2name or '?'))} end
                        end
                    end
                end
                out[#out+1]=p
            end
        end
    end
    -- DCS public beacon type IDs. Only supported navigation categories, not ILS,
    -- markers or arbitrary map objects, enter the general facility catalogue.
    local kinds={[1]='V',[2]='D',[3]='V',[4]='T',[5]='V',[8]='N',[4104]='N',[4136]='N',[16408]='N',[16424]='N',[65536]='N'}
    local beacons=M.call(T.getBeacons)
    if type(beacons)=='table' then
        status.beacons=true
        for _,id in ipairs(M.keys(beacons)) do
            local b=beacons[id];local kind=type(b)=='table' and kinds[b.type]
            local v=type(b)=='table' and b.position
            local p=kind and type(v)=='table' and M.point(T,v.x or v[1],v.z or v[3])
            if p then
                p.id='beacon:'..tostring(b.beaconId or id);p.source_id=b.beaconId or id;p.kind=kind
                p.name=M.label(b.display_name or b.name,b.callsign);p.label=M.label(b.callsign,p.name):sub(1,12)
                p.frequency=finite(b.frequency) and b.frequency or nil;p.channel=b.channel;p.runways={};p.radios={}
                out[#out+1]=p
            end
        end
    end
    table.sort(out,function(a,b)return a.id<b.id end)
    return out,status
end
return M
