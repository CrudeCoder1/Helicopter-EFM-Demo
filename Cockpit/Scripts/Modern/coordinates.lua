-- Original WGS84 UTM/MGRS math (sixth-order Krueger n-series transverse Mercator).
-- Geographic lat/lon ONLY: simulator-grid conversion remains the terrain API's job.
-- MGRS input denotes the CENTRE of its precision cell; never implies metre accuracy.
local M={}
local a,f,k=6378137,1/298.257223563,.9996
local e2=f*(2-f);local ep=e2/(1-e2)
local eccentricity=math.sqrt(e2)
local n=f/(2-f)
local A=a/(1+n)*(1+n^2/4+n^4/64+n^6/256)
local alpha={n/2-2*n^2/3+5*n^3/16+41*n^4/180-127*n^5/288+7891*n^6/37800,
    13*n^2/48-3*n^3/5+557*n^4/1440+281*n^5/630-1983433*n^6/1935360,
    61*n^3/240-103*n^4/140+15061*n^5/26880+167603*n^6/181440,
    49561*n^4/161280-179*n^5/168+6601661*n^6/7257600,
    34729*n^5/80640-3418889*n^6/1995840,212378941*n^6/319334400}
local beta={n/2-2*n^2/3+37*n^3/96-n^4/360-81*n^5/512+96199*n^6/604800,
    n^2/48+n^3/15-437*n^4/1440+46*n^5/105-1118711*n^6/3870720,
    17*n^3/480-37*n^4/840-209*n^5/4480+5569*n^6/90720,
    4397*n^4/161280-11*n^5/504-830251*n^6/7257600,
    4583*n^5/161280-108847*n^6/3991680,20648693*n^6/638668800}
local function sinh(x)return(math.exp(x)-math.exp(-x))/2 end
local function cosh(x)return(math.exp(x)+math.exp(-x))/2 end
local function asinh(x)return(x<0 and -1 or 1)*math.log(math.abs(x)+math.sqrt(x*x+1))end
local function atanh(x)return math.log((1+x)/(1-x))/2 end
local rad,deg=math.pi/180,180/math.pi
local bands='CDEFGHJKLMNPQRSTUVWX'
local columns={'ABCDEFGH','JKLMNPQR','STUVWXYZ'}
local rows='ABCDEFGHJKLMNPQRSTUV'
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function integer(v)return finite(v)and v%1==0 end
local function band(lat)return bands:sub(math.min(20,math.floor((lat+80)/8)+1),math.min(20,math.floor((lat+80)/8)+1))end
local function zone(lat,lon)
    local z=math.min(60,math.floor((lon+180)/6)+1)
    if lat>=56 and lat<64 and lon>=3 and lon<12 then z=32 end
    if lat>=72 and lat<=84 and lon>=0 and lon<42 then
        z=lon<9 and 31 or lon<21 and 33 or lon<33 and 35 or 37
    end
    return z
end
function M.toUTM(lat,lon)
    if not(finite(lat)and finite(lon))or lat< -80 or lat>84 or math.abs(lon)>180 then
        return nil,'UTM/MGRS DOMAIN -80 TO 84 LAT'
    end
    local z=zone(lat,lon);local p=lat*rad;local l=(lon-((z-1)*6-177))*rad
    local tau=math.tan(p)
    local sigma=sinh(eccentricity*atanh(eccentricity*tau/math.sqrt(1+tau*tau)))
    local tp=tau*math.sqrt(1+sigma*sigma)-sigma*math.sqrt(1+tau*tau)
    local xp=math.atan2(tp,math.cos(l));local yp=asinh(math.sin(l)/math.sqrt(tp*tp+math.cos(l)^2))
    local xi,eta=xp,yp
    for j=1,6 do
        xi=xi+alpha[j]*math.sin(2*j*xp)*cosh(2*j*yp)
        eta=eta+alpha[j]*math.cos(2*j*xp)*sinh(2*j*yp)
    end
    local east=500000+k*A*eta;local north=k*A*xi
    if lat<0 then north=north+10000000 end
    return{zone=z,hemisphere=lat<0 and'S'or'N',band=band(lat),easting=east,northing=north}
end
function M.fromUTM(z,hemisphere,east,north,cellMargin)
    if not(integer(z)and z>=1 and z<=60)or(hemisphere~='N'and hemisphere~='S')or
        not(finite(east)and finite(north))or east<100000 or east>=900000 or north<0 or north>10000000 then
        return nil,'INVALID UTM ZONE / HEMISPHERE / METRES'
    end
    local xi=(north-(hemisphere=='S'and 10000000 or 0))/(k*A);local eta=(east-500000)/(k*A)
    local xp,yp=xi,eta
    for j=1,6 do
        xp=xp-beta[j]*math.sin(2*j*xi)*cosh(2*j*eta)
        yp=yp-beta[j]*math.cos(2*j*xi)*sinh(2*j*eta)
    end
    local tp=math.sin(xp)/math.sqrt(sinh(yp)^2+math.cos(xp)^2)
    local tau=tp/(1-e2)
    for iteration=1,6 do
        local tpa=sinh(asinh(tau)-eccentricity*atanh(eccentricity*tau/math.sqrt(1+tau*tau)))
        local delta=(tp-tpa)*(1+(1-e2)*tau*tau)/((1-e2)*math.sqrt(1+tau*tau)*math.sqrt(1+tpa*tpa))
        tau=tau+delta;if math.abs(delta)<1e-13*math.max(1,math.abs(tau))then break end
    end
    local lat=math.atan(tau)*deg
    local lon=(z-1)*6-177+math.atan2(sinh(yp),math.cos(xp))*deg
    lon=(lon+180)%360-180
    local margin=cellMargin or .00001
    if not(finite(lat)and finite(lon))or lat< -80-margin or lat>84+margin or
        (hemisphere=='N'and lat< -.00001)or(hemisphere=='S'and lat>.00001)then return nil,'UTM OUTSIDE DOMAIN'end
    return{lat=lat,lon=math.max(-180,math.min(180,lon)),zone=z,hemisphere=hemisphere,resolution=1,kind='UTM'}
end
function M.parseUTM(text)
    if type(text)~='string'then return nil,'USE ZONE N/S EAST NORTH'end
    local z,h,e,n=text:upper():match('^%s*(%d%d?)%s+([NS])%s+(%d+%.?%d*)%s+(%d+%.?%d*)%s*$')
    if not z then return nil,'USE 38 N 450000 4650000'end
    return M.fromUTM(tonumber(z),h,tonumber(e),tonumber(n))
end
function M.parseMGRS(text)
    if type(text)~='string'then return nil,'FULL MGRS REFERENCE REQUIRED'end
    local compact=text:upper():gsub('%s+','')
    local zs,b,col,row,digits=compact:match('^(%d%d?)([A-Z])([A-Z])([A-Z])(%d+)$')
    local z=tonumber(zs)
    local bi=b and bands:find(b,1,true)
    if not z or z<1 or z>60 or not bi or #digits<2 or #digits>10 or #digits%2~=0 then
        return nil,'USE 38T KM 12345 67890'
    end
    -- Compact digits split equally. Explicitly separated E/N groups must ALSO
    -- be equal: never reinterpret "1 12345" as two three-digit components.
    local suffix=text:upper():match('[A-Z]%s*([%d%s]+)%s*$')
    suffix=suffix and suffix:match('^%s*(.-)%s*$')
    if suffix and suffix:find('%s')then
        local eastDigits,northDigits=suffix:match('^(%d+)%s+(%d+)$')
        if not eastDigits or #eastDigits~=#northDigits then return nil,'MGRS EAST / NORTH NEED EQUAL PRECISION'end
    end
    if b=='X'and(z==32 or z==34 or z==36)then return nil,'INVALID SVALBARD GRID ZONE'end
    local ci=columns[(z-1)%3+1]:find(col,1,true);local ri=rows:find(row,1,true)
    if not ci or not ri then return nil,'INVALID MGRS 100 KM SQUARE'end
    local precision=#digits/2;local cell=10^(5-precision)
    local east=ci*100000+tonumber(digits:sub(1,precision))*cell+cell/2
    local rowIndex=(ri-1-(z%2==0 and 5 or 0))%20
    local base=rowIndex*100000+tonumber(digits:sub(precision+1))*cell+cell/2
    local south=-80+(bi-1)*8;local north=b=='X'and 84 or south+8
    local hemisphere=bi<=10 and'S'or'N'
    local function intersectsGrid(east,northing)
        local west,eastLimit=(z-1)*6-180,z*6-180
        if b=='V'then if z==31 then eastLimit=3 elseif z==32 then west=3;eastLimit=12 end end
        if b=='X'then
            if z==31 then west=0;eastLimit=9 elseif z==33 then west=9;eastLimit=21
            elseif z==35 then west=21;eastLimit=33 elseif z==37 then west=33;eastLimit=42 end
        end
        local loLat,hiLat,loLon,hiLon=math.huge,-math.huge,math.huge,-math.huge
        local central=(z-1)*6-177
        for _,de in ipairs({-cell/2+.000001,0,cell/2-.000001})do
            for _,dn in ipairs({-cell/2+.000001,0,cell/2-.000001})do
                local p=M.fromUTM(z,hemisphere,east+de,northing+dn,cell/55000+.00001)
                if p then
                    local lon=central+(p.lon-central+180)%360-180
                    loLat=math.min(loLat,p.lat);hiLat=math.max(hiLat,p.lat)
                    loLon=math.min(loLon,lon);hiLon=math.max(hiLon,lon)
                end
            end
        end
        return hiLat>=south and loLat<north and hiLon>=west and loLon<eastLimit
    end
    for cycle=0,5 do
        local point=M.fromUTM(z,hemisphere,east,base+cycle*2000000,cell/110000+.00001)
        if point and point.lat>=south-cell/110000 and point.lat<north+cell/110000 and
            intersectsGrid(east,base+cycle*2000000)then
            point.kind='MGRS';point.resolution=cell;point.band=b;point.precision=precision
            return point
        end
    end
    return nil,'MGRS SQUARE NOT IN LATITUDE BAND'
end
function M.formatUTM(lat,lon)
    local p,err=M.toUTM(lat,lon);if not p then return nil,err end
    return string.format('%02d %s %.0f %.0f',p.zone,p.hemisphere,p.easting,p.northing)
end
function M.formatMGRS(lat,lon)
    local p,err=M.toUTM(lat,lon);if not p then return nil,err end
    local col=columns[(p.zone-1)%3+1]:sub(math.floor(p.easting/100000),math.floor(p.easting/100000))
    local ri=(math.floor(p.northing/100000)+(p.zone%2==0 and 5 or 0))%20+1
    return string.format('%02d%s %s%s %05d %05d',p.zone,p.band,col,rows:sub(ri,ri),
        math.floor(p.easting%100000),math.floor(p.northing%100000))
end
return M
