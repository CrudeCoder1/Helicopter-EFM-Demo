-- Read-only facility catalogue; private snapshots enter the MFD database only
-- through explicit STORE / INSERT / DIRECT actions. No radio tuning/reception.
local M={MAX=4096,SEARCH_MAX=256,FILTERS={'ALL','AIRPORT','HELIPORT','VOR','DME','TACAN','NDB'}}
local kinds={A='AIRPORT',V='VOR',D='DME',T='TACAN',N='NDB'}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function normalized(text)return(text:upper():gsub('^%s+',''):gsub('%s+$',''):gsub('%s+',' '))end
function M.searchQuery(text)
    if type(text)~='string'or #text>M.SEARCH_MAX or text:find('[^\032-\126]')then
        return nil,'SEARCH: SINGLE LINE / MAX '..M.SEARCH_MAX..' CHARACTERS'
    end
    return normalized(text)
end
function M.new(Data,T,getRelated)
    local facilities,status=Data.facilities(T,getRelated)
    local c={points={},filter=1,status=status,limited=false}
    local raw=Data.call(getRelated,'Airdromes')or Data.call(T and T.GetTerrainConfig,'Airdromes')or{}
    if type(raw)~='table'then raw={}end
    for _,p in ipairs(facilities)do
        if #c.points>=M.MAX then c.limited=true;break end
        local kind=kinds[p.kind]
        local original=p.kind=='A'and raw[p.source_id]
        if type(original)=='table'and(original.isHeliport==true or original.type=='HELIPORT'or original.type=='heliport'
            or original.category=='HELIPORT')then kind='HELIPORT'end
        if kind then p.navKind=kind;c.points[#c.points+1]=p end
    end
    function c:list(own,filter,search)
        local rows={};local selected=M.FILTERS[filter or self.filter]or'ALL'
        local query=M.searchQuery(search or'');if not query then return rows end
        for _,p in ipairs(self.points)do
            local matches=query==''or normalized(p.name or''):find(query,1,true)or normalized(p.label or''):find(query,1,true)
            if(selected=='ALL'or p.navKind==selected)and matches then
                local distance=own and finite(own.x)and finite(own.z)and math.sqrt((p.x-own.x)^2+(p.z-own.z)^2)or nil
                rows[#rows+1]={point=p,distance=distance}
            end
        end
        table.sort(rows,function(a,b)
            if a.distance and b.distance and a.distance~=b.distance then return a.distance<b.distance end
            return a.point.id<b.point.id
        end)
        return rows
    end
    function c:store(state,p)
        if not p then return nil,'NO FACILITY SELECTED'end
        for i,point in ipairs(state.route)do if point.facilityId==p.id then return i,'FACILITY ALREADY STORED'end end
        if #state.route>=128 then return nil,'WAYPOINT DATABASE FULL'end
        local point={id=state:allocateId(),x=p.x,z=p.z,label=p.label:sub(1,16),lat=p.lat,lon=p.lon,
            breakBefore=true,user=true,routePoint=false,kind=p.navKind,facilityId=p.id,
            facilityName=p.name,frequency=p.frequency,channel=p.channel}
        if finite(p.ground_height)then point.elevationFt=p.ground_height*3.280839895 end
        state.route[#state.route+1]=point
        return #state.route,'FACILITY STORED / NAV UNCHANGED'
    end
    return c
end
function M.description(p)
    if not p then return'NO FACILITY'end
    local frequency='FREQ ---'
    if finite(p.frequency)and p.frequency>0 then
        frequency=p.frequency<1e6 and string.format('%.1f KHZ',p.frequency/1000)or string.format('%.3f MHZ',p.frequency/1e6)
    end
    if p.navKind=='TACAN'and(type(p.channel)=='number'or type(p.channel)=='string')then frequency='CH '..tostring(p.channel)end
    return p.navKind..' / '..frequency..'\n'..p.name
end
return M
