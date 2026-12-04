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
end
local indices = {}
for i, field in ipairs(module.fields) do indices[field[1]] = i end
local function get(values, name) return values[indices[name]] end
local function check(values, name, expected)
    assert(get(values, name) == expected, name..": "..tostring(get(values, name)))
end
local reader = module.new(handle)
assert(#module.headers == 32 and #module.fields == 32)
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
check(v, "schema_revision", 2); check(v, "valid", 1); check(v, "pristine", 1)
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
assert(tonumber(third[76+indices.valid]) == 0)
for name in pairs(writes) do
    assert(name == "AH6L_YAW_RECORD_ENABLE" or name == "AH6L_YAW_RECORD_MARK", "Unexpected parameter write: "..name)
end
for _, message in ipairs(messages) do assert(not message:find("FAILED",1,true), message) end
io.open,os.date,dofile,require=realOpen,realDate,realDofile,realRequire
print("Engine sampler and both CSV recorders: Lua checks passed")
