-- Read-only cockpit samples, not part of the native yaw-observer schema.
-- Append to existing CSVs; never change engine state, controls or damage policy.
local M = {}
M.fields = {
    {"schema_revision"}, {"valid"}, {"sample_time_s"},
    {"n1_pct", "DBG_N1"}, {"n2_pct", "EFM_N2_RPM"},
    {"torque_psi", "ENGINE_TRQ"}, {"tot_c", "DBG_TOT"},
    {"throttle_pct", "DBG_THROTTLE_PCT"},
    {"gross_torque_ftlb", "DBG_ENGINE_GROSS_TORQUE"},
    {"atmospheric_power_available_pct", "DBG_DERATE"},
    {"ambient_temp_c", "DBG_FAT_C"},
    {"core_integrity", "AH6L_DMG_ENGINE_CORE"},
    {"compartment_integrity", "AH6L_DMG_ENGINE_COMPARTMENT"},
    {"power_scale", "AH6L_DMG_POWER_SCALE"},
    {"oil_fraction", "AH6L_DMG_OIL_FRACTION"},
    {"oil_pressure_scale", "AH6L_DMG_ENGINE_OIL_SCALE"},
    {"engine_out", "AH6L_DMG_ENGINE_OUT"},
    {"drive_disconnected", "AH6L_DMG_DRIVE_DISCONNECTED"},
    {"drive_wear", "AH6L_DMG_DRIVE_WEAR"},
    {"lubrication_wear", "AH6L_DMG_LUBE_WEAR"},
    {"abuse_wear", "AH6L_DMG_ENGINE_ABUSE"},
    {"thermal_wear", "AH6L_DMG_THERMAL_WEAR"},
    {"n1_wear", "AH6L_DMG_N1_WEAR"},
    {"takeoff_exposure_s", "AH6L_DMG_TORQUE_EXPOSURE_S"},
    {"damage_causes_enabled", "AH6L_DMG_CAUSES_ENABLED"},
    {"effective_power_available_pct"}, {"pristine"},
    -- Append only: the original 27 columns retain their positions.
    {"rotor_overspeed_schema", "AH6L_DMG_ROTOR_OVERSPEED_SCHEMA"},
    {"rotor_overspeed_wear", "AH6L_DMG_ROTOR_OVERSPEED_WEAR"},
    {"rotor_overspeed_exposure_s", "AH6L_DMG_ROTOR_OVERSPEED_S"},
    {"rotor_overspeed_critical_s", "AH6L_DMG_ROTOR_CRITICAL_S"},
    {"rotor_overspeed_failed", "AH6L_DMG_ROTOR_OVERSPEED_FAILED"},
}
M.headers = {}
for i, field in ipairs(M.fields) do M.headers[i] = "engine_status_" .. field[1] end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function M.new(getHandle)
    local handles, indices = {}, {}
    for i, field in ipairs(M.fields) do
        indices[field[1]] = i
        if field[2] then handles[i] = getHandle(field[2]) end
    end
    local reader = {}
    function reader:read(now)
        local values, valid = {}, finite(now) and now >= 0
        for i, field in ipairs(M.fields) do
            local value = 0
            if field[2] then
                local handle = handles[i]
                value = handle and handle:get() or nil
                if not finite(value) then value = 0; valid = false end
            end
            values[i] = value
        end
        local function v(name) return values[indices[name]] end
        local function set(name, value) values[indices[name]] = value end
        for _, name in ipairs({"core_integrity", "compartment_integrity", "power_scale",
            "oil_fraction", "oil_pressure_scale", "drive_wear", "lubrication_wear",
            "abuse_wear", "thermal_wear", "n1_wear", "rotor_overspeed_wear"}) do
            if v(name) < 0 or v(name) > 1 then valid = false end
        end
        for _, name in ipairs({"engine_out", "drive_disconnected", "damage_causes_enabled", "rotor_overspeed_failed"}) do
            if v(name) ~= 0 and v(name) ~= 1 then valid = false end
        end
        if v("takeoff_exposure_s") < 0 then valid = false end
        if v("rotor_overspeed_schema") ~= 1 or v("rotor_overspeed_exposure_s") < 0 or
            v("rotor_overspeed_critical_s") < 0 then valid = false end
        -- Missing DCS parameters read as zero. A published core is positive, or
        -- the producer reports engine-out; an all-zero missing block is invalid.
        if v("core_integrity") <= 0 and v("engine_out") ~= 1 then valid = false end
        set("schema_revision", 2)
        set("sample_time_s", finite(now) and now or 0)
        set("valid", valid and 1 or 0)
        set("effective_power_available_pct", valid and
            v("atmospheric_power_available_pct") * v("power_scale") or 0)
        local pristine = valid and v("engine_out") == 0 and v("drive_disconnected") == 0 and v("rotor_overspeed_failed") == 0
        for _, name in ipairs({"core_integrity", "compartment_integrity", "power_scale",
            "oil_fraction", "oil_pressure_scale"}) do
            pristine = pristine and v(name) == 1
        end
        for _, name in ipairs({"drive_wear", "lubrication_wear", "abuse_wear", "thermal_wear", "n1_wear", "rotor_overspeed_wear"}) do
            pristine = pristine and v(name) == 0
        end
        set("pristine", pristine and 1 or 0)
        return values
    end
    return reader
end
return M
