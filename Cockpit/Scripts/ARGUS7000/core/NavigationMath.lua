-- Pure Lua navigation/projection helpers. Angles are clockwise radians from north;
-- DCS horizontal coordinates are x/z (route and runway tables call z "y").
local M = {NM=1852, EARTH=6371008.8}
function M.finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
function M.wrap(a) return a%(2*math.pi) end
function M.signed(a) return (a+math.pi)%(2*math.pi)-math.pi end
function M.clamp(v,a,b) return math.max(a,math.min(b,v)) end
function M.geo(p)
    return p and M.finite(p.lat) and M.finite(p.lon) and math.abs(p.lat)<=90 and math.abs(p.lon)<=180
end
function M.vector(a,b)
    if M.geo(a) and M.geo(b) then
        local p1,p2=math.rad(a.lat),math.rad(b.lat)
        local dp,dl=p2-p1,M.signed(math.rad(b.lon-a.lon))
        local h=math.sin(dp/2)^2+math.cos(p1)*math.cos(p2)*math.sin(dl/2)^2
        local d=2*M.EARTH*math.asin(math.sqrt(M.clamp(h,0,1)))
        local bearing=M.wrap(math.atan2(math.sin(dl)*math.cos(p2),math.cos(p1)*math.sin(p2)-math.sin(p1)*math.cos(p2)*math.cos(dl)))
        return d,bearing
    end
    local n,e=b.x-a.x,b.z-a.z
    return math.sqrt(n*n+e*e),M.wrap(math.atan2(e,n))
end
function M.leg(a,b,p)
    local length,course=M.vector(a,b)
    if length<1 then return nil end
    local distance,bearing=M.vector(a,p)
    if M.geo(a) and M.geo(b) and M.geo(p) then
        local delta=distance/M.EARTH
        local cross=math.asin(M.clamp(math.sin(delta)*math.sin(bearing-course),-1,1))*M.EARTH
        local along=math.atan2(math.sin(delta)*math.cos(bearing-course),math.cos(delta))*M.EARTH
        return cross,along,length,course
    end
    return distance*math.sin(bearing-course),distance*math.cos(bearing-course),length,course
end
-- Display coordinates are fractions of half-screen WIDTH on both axes, preserving
-- geometry on the tall CRT. Positive screen y is up. Actual aspect is supplied.
function M.project(center,p,orientation,scale,originY)
    local distance,bearing=M.vector(center,p)
    local a=bearing-orientation
    return distance*math.sin(a)/scale,(originY or 0)+distance*math.cos(a)/scale
end
function M.inside(x,y,box) return x>=box[1] and x<=box[2] and y>=box[3] and y<=box[4] end
-- Liang-Barsky: clipping happens before publishing finite line endpoints.
function M.clip(x1,y1,x2,y2,box)
    local dx,dy=x2-x1,y2-y1
    local lo,hi=0,1
    local ps={-dx,dx,-dy,dy};local qs={x1-box[1],box[2]-x1,y1-box[3],box[4]-y1}
    for i=1,4 do
        if math.abs(ps[i])<1e-12 then if qs[i]<0 then return nil end
        else
            local t=qs[i]/ps[i]
            if ps[i]<0 then lo=math.max(lo,t) else hi=math.min(hi,t) end
            if lo>hi then return nil end
        end
    end
    return x1+lo*dx,y1+lo*dy,x1+hi*dx,y1+hi*dy
end
return M
