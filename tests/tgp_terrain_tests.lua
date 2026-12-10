-- Terrain sampling and exact per-tick reuse; no DCS/native performance claim.
local root=AH6L_TEST_ROOT or ''
local range=dofile(root..'Cockpit/Scripts/TGP/terrain_range.lua')
local function close(a,b)assert(math.abs(a-b)<.0001,tostring(a)..' ~= '..tostring(b))end
local calls=0
local function flat(x,z)calls=calls+1;return 0 end
local function cast(fn,y,limit)return range.cast(fn,0,y,0,0,-1,0,limit or 20000)end
local d,status,x,y,z=cast(flat,20000)
close(d,20000);assert(status=='TERRAIN EST');close(y,0)
assert(calls==2019,'10m march resolution changed')
close(cast(flat,2,7),2) -- range endpoint below one full march step
local distance,why=range.cast(flat,nil,50,0,1,0,0,20000)
assert(distance==-1 and why=='INVALID')
distance,why=range.cast(flat,0,0,0,0,-1,0,20000)
assert(distance==-1 and why=='ORIGIN BELOW TERRAIN')
distance,why=range.cast(flat,0,50,0,2,0,0,20000)
assert(distance==-1 and why=='INVALID')
local function ridge(x,z)return x>=1499 and x<=1501 and 100 or 0 end
distance,why=range.cast(ridge,0,50,0,1,0,0,20000)
close(distance,1499);assert(why=='TERRAIN EST','must retain distant narrow-ridge detection at the existing sampling resolution')
local function mountain(x,z)return x>=100 and 300 or 0 end
distance,why=range.cast(mountain,0,50,0,math.sqrt(.75),.5,0,500)
assert(distance>100 and distance<120 and why=='TERRAIN EST','upward rays must still detect mountains')

local cached=range.new_tick_cache()
local function query(t,height,origin,maximum)
 return cached(t,height or flat,origin or 0,50,0,0,-1,0,maximum or 20000)
end
calls=0;local first={query(1)};local used=calls
local again={query(1)};assert(calls==used and #again==#first)
for i=1,#first do assert(again[i]==first[i])end
query(1.02);assert(calls==used*2,'new tick must recast')
query(0);assert(calls==used*3,'clock rewind must recast')
query(0,nil,1);assert(calls==used*4,'origin change must recast')
query(0,nil,1,100);assert(calls==used*5,'range change must recast')
local before=calls;query(nil);query(nil);assert(calls==before+used*2,'missing clock cannot memoize')
before=calls;query(-1);query(-1);assert(calls==before+used*2,'invalid clock cannot memoize')
local providerCalls=0
local function provider(x,z)providerCalls=providerCalls+1;return 0 end
query(2,provider);local providerUsed=providerCalls
query(2,provider);assert(providerCalls==providerUsed)
query(2,flat);assert(calls>before,'provider identity is part of the key')
-- A failure cannot poison a later query, even with the exact same tick/provider.
local broken=true
local function flaky(x,z)if broken then error('unavailable')end;return 0 end
distance,why=query(3,flaky);assert(distance==-1 and why=='TERRAIN ERROR')
broken=false;close(query(3,flaky),50)
-- Each device/module instance gets its own cache; no global provider reuse.
before=calls;local other=range.new_tick_cache();other(1,flat,0,50,0,0,-1,0,20000);assert(calls>before)
print('PASS: terrain accuracy, endpoint/invalid/upward/ridge cases and exact tick-cache invalidation')
