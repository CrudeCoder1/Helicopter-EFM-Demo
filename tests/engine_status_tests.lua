-- Lua 5.1-compatible, simulator-free tests. Run from the repository root:
-- lua tests/engine_status_tests.lua
local root = AH6L_TEST_ROOT or "./"
local realDofile, realRequire, realOpen, realDate = dofile, require, io.open, os.date
local module = realDofile(root.."Cockpit/Scripts/Systems/EngineStatusRecorder.lua")
local state, writes, hook = {}, {}, nil
local function handle(name)
    return {
        get = function()
            if hook then hook(name) end
            return state[name] or 0
        end,
        set = function(_, value)
            writes[name] = (writes[name] or 0) + 1
            state[name] = value
        end,
    }
end
local function healthy()
    for _, f in ipairs(module.fields) do if f[2] then state[f[2]] = 0 end end
    for _, name in ipairs({"AH6L_DMG_ENGINE_CORE", "AH6L_DMG_ENGINE_COMPARTMENT",
        "AH6L_DMG_POWER_SCALE", "AH6L_DMG_OIL_FRACTION", "AH6L_DMG_ENGINE_OIL_SCALE",
        "AH6L_DMG_CAUSES_ENABLED", "AH6L_DMG_ROTOR_OVERSPEED_SCHEMA"}) do state[name] = 1 end
    state.DBG_DERATE = 100; state.DBG_N1 = 95; state.EFM_N2_RPM = 100
    state.ENGINE_TRQ = 45; state.DBG_TOT = 650; state.DBG_THROTTLE_PCT = 100
    state.DBG_ENGINE_GROSS_TORQUE = 3500; state.DBG_FAT_C = 7
    state.ENG_OIL_SCHEMA=1;state.ENG_OIL_VALID=1;state.ENG_OIL_PRESSURE_PSI=120
    state.ENG_OIL_MINIMUM_PSI=115;state.ENG_OIL_QUALIFIED=1;state.ENG_OIL_LOW=0
    state.AH6L_IMPACT_SCHEMA=3;state.AH6L_IMPACT_TAIL_INTEGRITY=1
    state.AH6L_IMPACT_LEFT_INTEGRITY=1;state.AH6L_IMPACT_RIGHT_INTEGRITY=1
    state.AH6L_GC_SCHEMA=1;state.AH6L_GC_SEQ=1;state.AH6L_GC_FRAME=1;state.AH6L_GC_DT_S=.006
    state.AH6L_GC_SNAPSHOT_VALID=1;state.AH6L_GC_HYPOTHESIS=1
    state.AH6L_GC_WORLD_AGE=-1;state.AH6L_GC_BODY_AGE=-1;state.AH6L_GC_SURFACE_AGE=-1
    for c=0,3 do state['AH6L_GC_C'..c..'_AGE']=-1;state['AH6L_GC_C'..c..'_CANDIDATE_REASON']=1 end
    state.AH6L_DCB_SCHEMA=1;state.AH6L_DCB_SEQ=1;state.AH6L_DCB_SNAPSHOT_VALID=1;state.AH6L_DCB_LAST_CELL=-1
    state.AH6L_DCB_BATTERY_AVAILABLE=1;state.AH6L_DCB_DC_BUS_V=28
    state.AH6L_FUEL_SCHEMA=1;state.AH6L_FUEL_SEQ=1;state.AH6L_FUEL_SNAPSHOT_VALID=1
    state.AH6L_FUEL_DT_S=.006;state.AH6L_FUEL_MAIN_KG=100;state.AH6L_FUEL_AFT_KG=80
    for _, f in ipairs(module.fields) do
        if f[1]:match('^callback_c%d+_integrity$') then state[f[2]]=1 end
    end
end
local indices = {}
for i, field in ipairs(module.fields) do indices[field[1]] = i end
local function get(values, name) return values[indices[name]] end
local function check(values, name, expected)
    assert(get(values, name) == expected, name..": "..tostring(get(values, name)))
end
local reader = module.new(handle)
assert(#module.headers == 448 and #module.fields == 448)
local legacyNames={'schema_revision','valid','sample_time_s','n1_pct','n2_pct','torque_psi','tot_c',
    'throttle_pct','gross_torque_ftlb','atmospheric_power_available_pct','ambient_temp_c','core_integrity',
    'compartment_integrity','power_scale','oil_fraction','oil_pressure_scale','engine_out','drive_disconnected',
    'drive_wear','lubrication_wear','abuse_wear','thermal_wear','n1_wear','takeoff_exposure_s',
    'damage_causes_enabled','effective_power_available_pct','pristine'}
for i,name in ipairs(legacyNames) do assert(module.headers[i]=='engine_status_'..name) end
assert(module.headers[26]=='engine_status_effective_power_available_pct')
assert(module.headers[27]=='engine_status_pristine')
assert(module.headers[28]=='engine_status_rotor_overspeed_schema')
healthy()
local v = reader:read(12)
check(v, "schema_revision", 8); check(v, "valid", 1); check(v, "pristine", 1)
check(v, "fuel_snapshot_valid", 1);check(v, "fuel_main_kg", 100);check(v, "fuel_aft_kg", 80)
check(v, "callback_snapshot_valid", 1);check(v, "callback_c41_integrity", 1)
check(v, "ground_snapshot_valid", 1);check(v, "ground_qualified", 0)
check(v, "sample_time_s", 12); check(v, "effective_power_available_pct", 100)
state.AH6L_DMG_POWER_SCALE = .846978
state.AH6L_DMG_ENGINE_ABUSE = .2186; state.AH6L_DMG_THERMAL_WEAR = .2186
v = reader:read(13)
check(v, "valid", 1); check(v, "pristine", 0); check(v, "power_scale", .846978)
assert(math.abs(get(v,"effective_power_available_pct") - 84.6978) < 1e-9)
healthy()
state.AH6L_DMG_ENGINE_COMPARTMENT = .4; state.AH6L_DMG_OIL_FRACTION = .2
state.AH6L_DMG_ENGINE_OIL_SCALE = 2/3; state.AH6L_DMG_LUBE_WEAR = .4
state.AH6L_DMG_TORQUE_EXPOSURE_S = 320.5
v = reader:read(14)
check(v, "valid", 1); check(v, "pristine", 0); check(v, "takeoff_exposure_s", 320.5)
healthy()
state.AH6L_DMG_ENGINE_CORE = 0; state.AH6L_DMG_POWER_SCALE = 0
state.AH6L_DMG_ENGINE_OUT = 1; state.AH6L_DMG_DRIVE_DISCONNECTED = 1
v = reader:read(15)
check(v, "valid", 1); check(v, "pristine", 0); check(v, "effective_power_available_pct", 0)
state = {}
v = reader:read(16)
check(v, "valid", 0); check(v, "pristine", 0)
healthy(); state.AH6L_DMG_OIL_FRACTION = math.huge
v = reader:read(17)
check(v, "valid", 0); check(v, "oil_fraction", 0)
healthy(); state.AH6L_DMG_POWER_SCALE = 1.1
check(reader:read(18), "valid", 0)
healthy(); check(reader:read(-1), "valid", 0)
healthy(); state.AH6L_DMG_ROTOR_OVERSPEED_SCHEMA=0
check(reader:read(18), "valid", 0) -- Old/missing rotor publisher is not silently healthy.
healthy(); state.AH6L_DMG_ROTOR_OVERSPEED_WEAR=.02;state.AH6L_DMG_ROTOR_OVERSPEED_S=65
v=reader:read(19)
check(v,'valid',1);check(v,'pristine',0);check(v,'power_scale',1)
check(v,'rotor_overspeed_wear',.02);check(v,'rotor_overspeed_exposure_s',65)
state.AH6L_DMG_ROTOR_OVERSPEED_FAILED=1;state.AH6L_DMG_DRIVE_DISCONNECTED=1
check(reader:read(19),'rotor_overspeed_failed',1)
for name,value in pairs({AH6L_DMG_ROTOR_OVERSPEED_WEAR=1.1, AH6L_DMG_ROTOR_OVERSPEED_S=-1,
    AH6L_DMG_ROTOR_CRITICAL_S=math.huge, AH6L_DMG_ROTOR_OVERSPEED_FAILED=.5}) do
    healthy();state[name]=value;check(reader:read(19),'valid',0)
end
assert(next(writes) == nil, "Health sampler wrote parameters")
healthy();state.ENG_OIL_PRESSURE_PSI=40;state.ENG_OIL_LOW=1
v=reader:read(20);check(v,'valid',1);check(v,'pristine',0);check(v,'oil_pressure_psi',40);check(v,'oil_pressure_low',1)
for name,value in pairs({ENG_OIL_SCHEMA=0,ENG_OIL_VALID=0,ENG_OIL_PRESSURE_PSI=-1,ENG_OIL_MINIMUM_PSI=49,ENG_OIL_QUALIFIED=.5})do
    healthy();state[name]=value;check(reader:read(20),'valid',0)
end
healthy();state.ENG_OIL_LOW=1;state.ENG_OIL_QUALIFIED=0;check(reader:read(20),'valid',0)
healthy();state.AH6L_IMPACT_LEFT_WEAR=.5;state.AH6L_IMPACT_CONTACT_MASK=5;state.AH6L_IMPACT_LEFT_FORCE_N=40000
v=reader:read(20);check(v,'valid',1);check(v,'impact_left_wear',.5);check(v,'impact_left_force_n',40000)
for name,value in pairs({AH6L_IMPACT_SCHEMA=0,AH6L_IMPACT_CONTACT_MASK=16,AH6L_IMPACT_LEFT_FORCE_N=-1,AH6L_IMPACT_TAIL_WEAR=1.1})do
    healthy();state[name]=value;check(reader:read(20),'valid',0)
end
local previousTail={'oil_pressure_schema','oil_pressure_valid','oil_pressure_psi','oil_pressure_minimum_psi',
    'oil_pressure_qualified','oil_pressure_low','impact_schema','impact_contact_mask','impact_left_force_n','impact_right_force_n',
    'impact_left_wear','impact_right_wear','impact_tail_wear','impact_tail_integrity','impact_left_integrity','impact_right_integrity'}
for i,name in ipairs(previousTail)do assert(module.headers[32+i]=='engine_status_'..name)end
healthy();state.AH6L_IMPACT_LEFT_PEAK_N=150000;state.AH6L_IMPACT_BODY_EVENTS=1
state.AH6L_IMPACT_BODY_ENERGY_J=20000;state.AH6L_IMPACT_PROTECTED=1
v=reader:read(20);check(v,'valid',1);check(v,'impact_left_peak_n',150000);check(v,'impact_protected',1)
for name,value in pairs({AH6L_IMPACT_SCHEMA=1,AH6L_IMPACT_RECEIVED=-1,AH6L_IMPACT_REJECTED=.5,
    AH6L_IMPACT_BODY_ENERGY_J=-1,AH6L_IMPACT_BODY_VALID=.5,AH6L_IMPACT_PROTECTED=2,AH6L_IMPACT_LAST_CAUSE=4,
    AH6L_IMPACT_LEFT_PEAK_N=-1,AH6L_IMPACT_LAST_REJECT=8,AH6L_IMPACT_BODY_REASON=5})do
    healthy();state[name]=value;check(reader:read(20),'valid',0)
end
healthy();state.AH6L_IMPACT_LEFT_ELASTIC_RATIO=.8;state.AH6L_IMPACT_LEFT_STAGE=1
v=reader:read(20);check(v,'valid',1);check(v,'pristine',1);check(v,'impact_left_elastic_ratio',.8)
state.AH6L_IMPACT_LEFT_WEAR=.1;state.AH6L_IMPACT_LEFT_STAGE=2
v=reader:read(20);check(v,'valid',1);check(v,'pristine',0)
for name,value in pairs({AH6L_IMPACT_SCHEMA=2,AH6L_IMPACT_LEFT_ELASTIC_RATIO=1.1,
    AH6L_IMPACT_RIGHT_ELASTIC_RATIO=-1,AH6L_IMPACT_LEFT_STAGE=4,AH6L_IMPACT_RIGHT_STAGE=.5,
    AH6L_IMPACT_LEFT_CONTACT_SET=-1,AH6L_IMPACT_RIGHT_CONTACT_SET=2,AH6L_IMPACT_LEFT_LOAD_RATIO=-1,
    AH6L_IMPACT_LEFT_BODY_SIDE_ENERGY_J=-1,AH6L_IMPACT_RIGHT_BODY_SIDE_ENERGY_J=math.huge})do
    healthy();state[name]=value;check(reader:read(20),'valid',0)
end
local oldDiagnosticTail={'impact_feedback_received','impact_feedback_accepted','impact_feedback_rejected',
    'impact_metadata_invalid','impact_last_reject','impact_compression','impact_compression_valid',
    'impact_left_peak_n','impact_right_peak_n','impact_left_impulse_ns','impact_right_impulse_ns',
    'impact_body_valid','impact_body_source','impact_body_events','impact_body_energy_j','impact_body_last_energy_j',
    'impact_body_last_delta_v_ms','impact_body_normal_speed_ms','impact_body_height_m','impact_protected',
    'impact_last_damage_cause','impact_last_damage_time_s','impact_body_reason','impact_raw_peak_n'}
for i,name in ipairs(oldDiagnosticTail)do assert(module.headers[48+i]=='engine_status_'..name)end
local responseTail={'impact_left_elastic_ratio','impact_right_elastic_ratio','impact_left_load_ratio','impact_right_load_ratio',
    'impact_left_stage','impact_right_stage','impact_left_contact_set','impact_right_contact_set',
    'impact_left_body_side_energy_j','impact_right_body_side_energy_j'}
for i,name in ipairs(responseTail)do assert(module.headers[72+i]=='engine_status_'..name)end
assert(module.headers[83]=='engine_status_ground_schema')
healthy();state.AH6L_GC_C0_RAW_MASK=1;state.AH6L_GC_C0_CANDIDATE_REASON=2
v=reader:read(20);check(v,'valid',1);check(v,'ground_snapshot_valid',1);check(v,'ground_c0_candidate_valid',0)
for name,value in pairs({AH6L_GC_SCHEMA=0,AH6L_GC_QUALIFIED=1,AH6L_GC_SEQ=-1,AH6L_GC_SOURCE_MASK=8,
    AH6L_GC_RAW_MASK=1024,AH6L_GC_WORLD_AGE=-2,AH6L_GC_BODY_AGE=.5,AH6L_GC_C0_RAW_MASK=32,
    AH6L_GC_C0_PEAK_MASK=-1,AH6L_GC_C0_CANDIDATE_REASON=9,AH6L_GC_C0_CANDIDATE_WORK_J=-1,
    AH6L_GC_C0_CANDIDATE_VALID=1,AH6L_GC_C0_RAW_FX=math.huge,AH6L_GC_C1_RECEIVED=-1})do
    healthy();state[name]=value;v=reader:read(20);check(v,'ground_snapshot_valid',0);check(v,'valid',1)
end
healthy();state.AH6L_GC_SOURCE_MASK=7;state.AH6L_GC_C0_AGE=0;state.AH6L_GC_C0_RAW_MASK=31
state.AH6L_GC_C0_CANDIDATE_VALID=1;state.AH6L_GC_C0_CANDIDATE_REASON=0
state.AH6L_GC_C0_CANDIDATE_LOADED=1;state.AH6L_GC_C0_CANDIDATE_NORMAL_N=10000
state.AH6L_GC_C0_CANDIDATE_SIGNED_POWER_W=-100
v=reader:read(20);check(v,'ground_snapshot_valid',1);check(v,'ground_qualified',0);check(v,'pristine',1)
healthy();hook=function(name)
    if name=='AH6L_GC_C0_RAW_FX' then state.AH6L_GC_SEQ=state.AH6L_GC_SEQ+1;hook=nil end
end
v=reader:read(20);check(v,'ground_snapshot_valid',0);check(v,'valid',1)

assert(module.headers[292]=='engine_status_callback_schema')
for name,value in pairs({AH6L_DCB_SCHEMA=0,AH6L_DCB_SEQ=-1,AH6L_DCB_RECEIVED=1,AH6L_DCB_LAST_RESULT=6,
    AH6L_DCB_C65_COUNT=.5,AH6L_DCB_C65_REDUCED=1,AH6L_DCB_C41_INTEGRITY=-.1,
    AH6L_DCB_LAST_RAW=math.huge,AH6L_DCB_LAST_RAW_VALID=.5,AH6L_DCB_DC_BUS_V=29,
    AH6L_DCB_BATTERY_AVAILABLE=2}) do
    healthy();state[name]=value;v=reader:read(20)
    check(v,'callback_snapshot_valid',0);check(v,'ground_snapshot_valid',1);check(v,'valid',1)
end
healthy();state.AH6L_DCB_RECEIVED=3;state.AH6L_DCB_REDUCED=1;state.AH6L_DCB_UNCHANGED=2
state.AH6L_DCB_C65_COUNT=3;state.AH6L_DCB_C65_REDUCED=1;state.AH6L_DCB_C65_INTEGRITY=.8
state.AH6L_DCB_LAST_CELL=65;state.AH6L_DCB_LAST_BEFORE=.8;state.AH6L_DCB_LAST_AFTER=.8
state.AH6L_DCB_LAST_RAW_VALID=1;state.AH6L_DCB_LAST_RAW=1;state.AH6L_DCB_LAST_RESULT=4
v=reader:read(20);check(v,'callback_snapshot_valid',1);check(v,'callback_c65_count',3)
check(v,'callback_c65_integrity',.8);check(v,'callback_reduced',1)
healthy();hook=function(name)
    if name=='AH6L_DCB_C65_COUNT' then state.AH6L_DCB_SEQ=state.AH6L_DCB_SEQ+1;hook=nil end
end
v=reader:read(20);check(v,'callback_snapshot_valid',0);check(v,'ground_snapshot_valid',1);check(v,'valid',1)
assert(next(writes)==nil,'Callback sampler wrote parameters')

assert(module.headers[434]=='engine_status_fuel_schema' and module.headers[433]=='engine_status_callback_c100_integrity')
for name,value in pairs({AH6L_FUEL_SCHEMA=0,AH6L_FUEL_SNAPSHOT_VALID=0,AH6L_FUEL_SEQ=-1,
    AH6L_FUEL_MAIN_KG=-1,AH6L_FUEL_AFT_KG=math.huge,AH6L_FUEL_MAIN_LEVEL=.5,AH6L_FUEL_AFT_LEVEL=4,
    AH6L_FUEL_MAIN_LEAK_KG_S=-1,AH6L_FUEL_AFT_LOST_KG=-1,AH6L_FUEL_UNLIMITED=2,
    AH6L_FUEL_PROTECTED=.5,AH6L_FUEL_TIME_S=-1,AH6L_FUEL_DT_S=0}) do
    healthy();state[name]=value;v=reader:read(20)
    check(v,'fuel_snapshot_valid',0);check(v,'callback_snapshot_valid',1);check(v,'ground_snapshot_valid',1);check(v,'valid',1)
end
healthy();state.AH6L_FUEL_MAIN_LEVEL=3;state.AH6L_FUEL_MAIN_LEAK_KG_S=.2;state.AH6L_FUEL_MAIN_LOST_KG=12
v=reader:read(20);check(v,'fuel_snapshot_valid',1);check(v,'fuel_main_leak_kg_s',.2);check(v,'fuel_main_lost_kg',12)
check(v,'pristine',1) -- Historical engine/impact scope is NOT silently expanded to fuel.
for _,name in ipairs({'AH6L_FUEL_UNLIMITED','AH6L_FUEL_PROTECTED'}) do
    state[name]=1;check(reader:read(20),'fuel_snapshot_valid',0);state[name]=0
end
state.AH6L_FUEL_MAIN_KG=0;check(reader:read(20),'fuel_snapshot_valid',0)
state.AH6L_FUEL_MAIN_LEAK_KG_S=0;v=reader:read(20)
check(v,'fuel_snapshot_valid',1);check(v,'fuel_main_level',3) -- Empty but perforated is not leaking mass.
healthy();hook=function(name)
    if name=='AH6L_FUEL_MAIN_KG' then state.AH6L_FUEL_SEQ=state.AH6L_FUEL_SEQ+1;hook=nil end
end
v=reader:read(20);check(v,'fuel_snapshot_valid',0);check(v,'callback_snapshot_valid',1);check(v,'valid',1)
healthy();for name in pairs(state) do if name:match('^AH6L_FUEL_') then state[name]=0 end end
v=reader:read(20);check(v,'fuel_snapshot_valid',0);check(v,'valid',1) -- Older publisher missing, not a genuine empty tank.
assert(next(writes)==nil,'Fuel sampler wrote parameters')

-- Execute the actual main CSV header builder and row writer, without unrelated
-- avionics/controllers or any DCS file/configuration access.
local files, messages = {}, {}
local lfs = {writedir=function() return "mem/" end, attributes=function(p) return files[p] and {} or nil end}
LockOn_Options = {script_path=root.."Cockpit/Scripts/"}
GetSelf = function() return {} end
GetDevice = function() return {} end
get_base_data = function() return {} end
get_param_handle = handle
require = function(name) if name == "lfs" then return lfs end; return realRequire(name) end
dofile = function(path)
    if path:match("command_defs.lua$") or path:match("utilityFunctions.lua$") then return {} end
    return realDofile(path)
end
local function text(path)
    local f = assert(realOpen(path,"rb")); local s = f:read("*a"); f:close()
    return s:gsub("\r\n", "\n")
end
local source = text(root.."Cockpit/Scripts/Systems/Avionics.lua")
local prefix = assert(source:match("^(.-)local update_time_step"))
local writer = assert(source:match("(local function writeDebugCsv.-)\nfunction updateDebugReadout"))
local emit = assert(loadstring(prefix.."\n"..writer..[[
return function(...) writeDebugCsv(...); return DEBUG_CSV_HEADER,debugCsvRows[#debugCsvRows] end
]]))()
local function split(s, separator)
    local out = {}
    for cell in (s..separator):gmatch("(.-)"..separator) do out[#out+1] = cell end
    return out
end
local function csvRow(s) return split((s:gsub("\n$", "")), ",") end
healthy()
state.AH6L_FUEL_MAIN_LEVEL=2;state.AH6L_FUEL_MAIN_LEAK_KG_S=.05;state.AH6L_FUEL_MAIN_LOST_KG=1.25
local header, row = emit(20,0,140,0,.9,true,function(n) return state[n] or 0 end)
local names, cells = csvRow(header), csvRow(row)
assert(#names == 355 + #module.headers and #cells == #names)
assert(names[1] == "time_s" and names[355] == "wake_curvature_cosine")
for i, name in ipairs(module.headers) do assert(names[355+i] == name) end
assert(tonumber(cells[1]) == 20)
for i, name in ipairs(names) do
    if name == "event_marker" then assert(tonumber(cells[i]) == 1) end
end
assert(tonumber(cells[355+indices.valid]) == 1)
assert(tonumber(cells[355+indices.pristine]) == 1)
assert(tonumber(cells[355+indices.fuel_snapshot_valid]) == 1)
assert(tonumber(cells[355+indices.fuel_main_leak_kg_s]) == .05 and tonumber(cells[355+indices.fuel_main_lost_kg]) == 1.25)
state.AH6L_DMG_POWER_SCALE = .85
local header2, row2 = emit(20.2,0,140,0,.9,false,function(n) return state[n] or 0 end)
assert(header == header2)
cells = csvRow(row2)
assert(tonumber(cells[355+indices.power_scale]) == .85)
assert(tonumber(cells[355+indices.effective_power_available_pct]) == 85)

-- Run the complete high-rate recorder with in-memory DCS-style file APIs,
-- including a collision, a marker, an invalid health sample and a sequence race.
local clock = 30
get_model_time = function() return clock end
make_default_activity = function() end
print_message_to_user = function(s) messages[#messages+1] = s end
log = nil
os.date = function() return "20000101T000000Z" end
io.open = function(path, mode)
    assert(path:sub(1,4) == "mem/", "Unexpected file access: "..path)
    if mode == "wb" then
        local buffer = ""
        return {write=function(_, s) buffer=buffer..s end, flush=function() end,
            close=function() files[path]=buffer end}
    end
    assert(mode == "rb")
    if not files[path] then return nil,"missing" end
    local pos = 1
    return {read=function(_, n)
        if pos>#files[path] then return nil end
        local s=files[path]:sub(pos,pos+n-1);pos=pos+#s;return s
    end, close=function() end}
end
local yaw = realDofile(root.."Cockpit/Scripts/Systems/YawChannels.lua")
healthy()
for _, f in ipairs(yaw) do state["AH6L_YAW_"..f[2]] = 0 end
state.AH6L_YAW_SCHEMA=1; state.AH6L_YAW_SEQ=10; state.AH6L_YAW_TIME=30
state.AH6L_YAW_VALID=1; state.AH6L_YAW_GROUPS_VALID=1
state.AH6L_YAW_RECORD_ENABLE=1; state.AH6L_YAW_RECORD_MARK=0
state.FM_PHYSICS_REVISION=13
local collision="mem/Logs/AH6L_Yaw_20000101T000000Z_0001.csv"
files[collision]="keep existing recording"
realDofile(root.."Cockpit/Scripts/Systems/YawRecorder.lua")
update() -- begins recording, but does not duplicate the initial native sequence
local function advance()
    clock=clock+.02;state.AH6L_YAW_TIME=clock-.006
    state.AH6L_YAW_SEQ=state.AH6L_YAW_SEQ+1;update()
end
advance()
state.AH6L_DMG_POWER_SCALE=.85;state.AH6L_YAW_RECORD_MARK=1
state.AH6L_FUEL_MAIN_LEVEL=3;state.AH6L_FUEL_MAIN_LEAK_KG_S=.2;state.AH6L_FUEL_MAIN_LOST_KG=2
advance()
state.AH6L_DMG_OIL_FRACTION=0/0
advance() -- retains aerodynamic row and flags engine status invalid
healthy()
hook=function(name)
    if name == "AH6L_DMG_POWER_SCALE" then state.AH6L_YAW_SEQ=state.AH6L_YAW_SEQ+1;hook=nil end
end
advance() -- sequence changes while the appended block is sampled: reject row
state.AH6L_YAW_RECORD_ENABLE=0;update()
assert(files[collision] == "keep existing recording")
local saved=assert(files["mem/Logs/AH6L_Yaw_20000101T000000Z_0002.csv"])
local lines={};for line in saved:gmatch("[^\n]+") do lines[#lines+1]=line end
assert(#lines == 4, "Unexpected saved row count")
names=csvRow(lines[1]);assert(#names == 76 + #module.headers)
assert(names[1] == "lua_time_s" and names[76] == "blade_guard_invalid")
for i,name in ipairs(module.headers) do assert(names[76+i] == name) end
local first,second,third=csvRow(lines[2]),csvRow(lines[3]),csvRow(lines[4])
assert(#first == #names and #second == #names and #third == #names)
assert(tonumber(first[76+indices.pristine]) == 1)
assert(tonumber(second[3]) == 1 and tonumber(second[4]) == 1)
assert(tonumber(second[76+indices.power_scale]) == .85)
assert(tonumber(second[76+indices.fuel_snapshot_valid]) == 1 and tonumber(second[76+indices.fuel_main_lost_kg]) == 2)
assert(tonumber(third[76+indices.valid]) == 0)
for name in pairs(writes) do
    assert(name == "AH6L_YAW_RECORD_ENABLE" or name == "AH6L_YAW_RECORD_MARK", "Unexpected parameter write: "..name)
end
for _, message in ipairs(messages) do assert(not message:find("FAILED",1,true), message) end
io.open,os.date,dofile,require=realOpen,realDate,realDofile,realRequire
print("Engine sampler and both CSV recorders: Lua checks passed")
