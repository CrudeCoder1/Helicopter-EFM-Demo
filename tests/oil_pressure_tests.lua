-- Actual shared MFD systems logic, no DCS runtime or personal files.
local root=AH6L_TEST_ROOT or'./'
local params={FM_PHYSICS_REVISION=14,EFM_NR_RPM=100,MainFuelTank_lb=200,AftFuelTank_lb=0,
    ENG_OIL_SCHEMA=1,ENG_OIL_VALID=1,ENG_OIL_PRESSURE_PSI=40,ENG_OIL_QUALIFIED=1,ENG_OIL_LOW=1}
local drawCalls={}
local scratch=dofile(root..'Cockpit/Scripts/Modern/scratchpad.lua').new()
local sys=dofile(root..'Cockpit/Scripts/Modern/systems.lua').new({scratch=scratch,
    get=function(k)return params[k]or 0 end,set=function(k,v)params[k]=v end,
    draw=function(arg)drawCalls[arg]=true;return 0 end})
local now=0
local function tick()now=now+.1;sys:update(now)end
for _,page in ipairs({'MAIN','SYSTEMS','ENG','FUEL','WPN','LSR','SETTINGS'})do
    sys:visible(1,page,true);sys:visible(2,page,true);tick()
    assert(params.AH6LSYS_ALERT=='ENG OIL PRESS'and params.AH6LSYS_ALERT_COUNT==1)
end
assert(params.AH6LSYS_OIL_PRESS=='OIL 40.0 PSI'and not drawCalls[319])
params.ENG_OIL_LOW=0;tick();assert(params.AH6LSYS_ALERT=='')
params.ENG_OIL_QUALIFIED=0;params.ENG_OIL_PRESSURE_PSI=0;tick();assert(params.AH6LSYS_ALERT=='')
params.ENG_OIL_VALID=0;tick();assert(params.AH6LSYS_ALERT=='OIL DATA'and params.AH6LSYS_OIL_PRESS=='---')
params.ENG_OIL_VALID=1;params.ENG_OIL_LOW=1;tick();assert(params.AH6LSYS_ALERT=='OIL DATA')
params.ENG_OIL_QUALIFIED=1;params.ENG_OUT_WARN=1;params.EFM_NR_RPM=80
local seen={}
for i=1,50 do tick();seen[params.AH6LSYS_ALERT]=true end
assert(seen['ENGINE OUT']and seen['LOW ROTOR RPM']and seen['ENG OIL PRESS'])
params.ENG_OIL_PRESSURE_PSI=0/0;tick();assert(params.AH6LSYS_OIL_PRESS=='---')
params.FM_PHYSICS_REVISION=0;tick();assert(params.AH6LSYS_ALERT=='ENG DATA')
print('PASS: shared engine-oil caution on all MFD system pages, actual PSI, invalid data and fair cycling')
