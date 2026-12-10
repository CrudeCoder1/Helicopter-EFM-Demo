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
    -- Append only: the schema-1/2 fields above keep their original positions.
    {"oil_pressure_schema", "ENG_OIL_SCHEMA"},
    {"oil_pressure_valid", "ENG_OIL_VALID"},
    {"oil_pressure_psi", "ENG_OIL_PRESSURE_PSI"},
    {"oil_pressure_minimum_psi", "ENG_OIL_MINIMUM_PSI"},
    {"oil_pressure_qualified", "ENG_OIL_QUALIFIED"},
    {"oil_pressure_low", "ENG_OIL_LOW"},
    {"impact_schema", "AH6L_IMPACT_SCHEMA"},
    {"impact_contact_mask", "AH6L_IMPACT_CONTACT_MASK"},
    {"impact_left_force_n", "AH6L_IMPACT_LEFT_FORCE_N"},
    {"impact_right_force_n", "AH6L_IMPACT_RIGHT_FORCE_N"},
    {"impact_left_wear", "AH6L_IMPACT_LEFT_WEAR"},
    {"impact_right_wear", "AH6L_IMPACT_RIGHT_WEAR"},
    {"impact_tail_wear", "AH6L_IMPACT_TAIL_WEAR"},
    {"impact_tail_integrity", "AH6L_IMPACT_TAIL_INTEGRITY"},
    {"impact_left_integrity", "AH6L_IMPACT_LEFT_INTEGRITY"},
    {"impact_right_integrity", "AH6L_IMPACT_RIGHT_INTEGRITY"},
    -- Revision 4: retain every original field; add persistent impact evidence.
    {"impact_feedback_received", "AH6L_IMPACT_RECEIVED"},
    {"impact_feedback_accepted", "AH6L_IMPACT_ACCEPTED"},
    {"impact_feedback_rejected", "AH6L_IMPACT_REJECTED"},
    {"impact_metadata_invalid", "AH6L_IMPACT_META_INVALID"},
    {"impact_last_reject", "AH6L_IMPACT_LAST_REJECT"},
    {"impact_compression", "AH6L_IMPACT_COMPRESSION"},
    {"impact_compression_valid", "AH6L_IMPACT_COMPRESSION_VALID"},
    {"impact_left_peak_n", "AH6L_IMPACT_LEFT_PEAK_N"},
    {"impact_right_peak_n", "AH6L_IMPACT_RIGHT_PEAK_N"},
    {"impact_left_impulse_ns", "AH6L_IMPACT_LEFT_IMPULSE_NS"},
    {"impact_right_impulse_ns", "AH6L_IMPACT_RIGHT_IMPULSE_NS"},
    {"impact_body_valid", "AH6L_IMPACT_BODY_VALID"},
    {"impact_body_source", "AH6L_IMPACT_BODY_SOURCE"},
    {"impact_body_events", "AH6L_IMPACT_BODY_EVENTS"},
    {"impact_body_energy_j", "AH6L_IMPACT_BODY_ENERGY_J"},
    {"impact_body_last_energy_j", "AH6L_IMPACT_BODY_LAST_ENERGY_J"},
    {"impact_body_last_delta_v_ms", "AH6L_IMPACT_BODY_LAST_DV"},
    {"impact_body_normal_speed_ms", "AH6L_IMPACT_BODY_NORMAL_SPEED"},
    {"impact_body_height_m", "AH6L_IMPACT_BODY_HEIGHT"},
    {"impact_protected", "AH6L_IMPACT_PROTECTED"},
    {"impact_last_damage_cause", "AH6L_IMPACT_LAST_CAUSE"},
    {"impact_last_damage_time_s", "AH6L_IMPACT_LAST_TIME"},
    {"impact_body_reason", "AH6L_IMPACT_BODY_REASON"},
    {"impact_raw_peak_n", "AH6L_IMPACT_RAW_PEAK_N"},
    -- Revision 5: dimensionless damage-observer response, NOT measured travel.
    {"impact_left_elastic_ratio", "AH6L_IMPACT_LEFT_ELASTIC_RATIO"},
    {"impact_right_elastic_ratio", "AH6L_IMPACT_RIGHT_ELASTIC_RATIO"},
    {"impact_left_load_ratio", "AH6L_IMPACT_LEFT_LOAD_RATIO"},
    {"impact_right_load_ratio", "AH6L_IMPACT_RIGHT_LOAD_RATIO"},
    {"impact_left_stage", "AH6L_IMPACT_LEFT_STAGE"},
    {"impact_right_stage", "AH6L_IMPACT_RIGHT_STAGE"},
    {"impact_left_contact_set", "AH6L_IMPACT_LEFT_CONTACT_SET"},
    {"impact_right_contact_set", "AH6L_IMPACT_RIGHT_CONTACT_SET"},
    {"impact_left_body_side_energy_j", "AH6L_IMPACT_LEFT_BODY_SIDE_ENERGY_J"},
    {"impact_right_body_side_energy_j", "AH6L_IMPACT_RIGHT_BODY_SIDE_ENERGY_J"},
}
-- Revision 6: append a separate observation-only transaction after all 82 fields.
-- These tables mirror GroundContactObservation's published schema, not physics.
local groundGlobals = {
    "schema", "seq", "frame", "time_s", "dt_s", "snapshot_valid", "qualified", "hypothesis", "source_mask", "raw_mask",
    "world_age", "body_age", "surface_age", "world_order", "body_order", "surface_order", "bad_contact_count", "protected",
    "body_vx", "body_vy", "body_vz", "body_ox", "body_oy", "body_oz", "wind_x", "wind_y", "wind_z",
    "world_vx", "world_vy", "world_vz", "world_px", "world_py", "world_pz", "qx", "qy", "qz", "qw",
    "world_ox", "world_oy", "world_oz", "normal_x", "normal_y", "normal_z", "terrain_h", "surface_h", "surface_type", "cg_x", "cg_y", "cg_z",
}
local groundContact = {
    "received", "frame_count", "order", "age", "raw_mask", "raw_fx", "raw_fy", "raw_fz", "raw_px", "raw_py", "raw_pz",
    "raw_compression", "raw_integrity", "raw_wheel_speed", "peak_n", "peak_order", "peak_mask", "peak_fx", "peak_fy", "peak_fz",
    "peak_px", "peak_py", "peak_pz", "candidate_valid", "candidate_reason", "candidate_loaded", "candidate_normal_n",
    "candidate_long_n", "candidate_side_n", "candidate_slip_long_ms", "candidate_slip_side_ms", "candidate_signed_power_w",
    "candidate_work_j", "candidate_distance_m", "candidate_drag_impulse_ns", "candidate_side_impulse_ns",
    "candidate_origin_mx_nm", "candidate_origin_my_nm", "candidate_origin_mz_nm", "negative_power_samples",
}
for _, name in ipairs(groundGlobals) do
    M.fields[#M.fields+1] = {"ground_"..name, "AH6L_GC_"..name:upper()}
end
for contact = 0, 3 do
    for _, name in ipairs(groundContact) do
        M.fields[#M.fields+1] = {"ground_c"..contact.."_"..name, "AH6L_GC_C"..contact.."_"..name:upper()}
    end
end
-- Damage callback schema 1: append after all 291 revision-6 fields.
local callbackGlobals = {
    "schema", "seq", "snapshot_valid", "received", "invalid", "protected", "unchanged", "reduced",
    "last_cell", "last_raw", "last_raw_valid", "last_before", "last_after", "last_result",
    "last_time_s", "last_time_valid", "last_clamped", "battery_available", "dc_bus_v"
}
local callbackCells = {0,3,10,11,12,35,36,39,41,47,48,49,50,55,56,57,58,61,62,63,
    64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,81,86,90,91,100}
for _, name in ipairs(callbackGlobals) do
    M.fields[#M.fields+1] = {"callback_"..name, "AH6L_DCB_"..name:upper()}
end
for _, cell in ipairs(callbackCells) do
    for _, name in ipairs({"count", "reduced", "integrity"}) do
        M.fields[#M.fields+1] = {"callback_c"..cell.."_"..name, "AH6L_DCB_C"..cell.."_"..name:upper()}
    end
end
-- Revision 8: independent fuel transaction; retain all 433 previous columns.
local fuelFields = {
    "schema", "seq", "snapshot_valid", "time_s", "dt_s", "main_kg", "aft_kg",
    "main_level", "aft_level", "main_leak_kg_s", "aft_leak_kg_s",
    "main_lost_kg", "aft_lost_kg", "unlimited", "protected"
}
for _, name in ipairs(fuelFields) do
    M.fields[#M.fields+1] = {"fuel_"..name, "AH6L_FUEL_"..name:upper()}
end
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
        local values, valid, groundFinite, callbackFinite, fuelFinite = {}, finite(now) and now >= 0, true, true, true
        local sequenceHandle = handles[indices.ground_seq]
        local sequenceBefore = sequenceHandle and sequenceHandle:get() or nil
        local callbackSequenceHandle = handles[indices.callback_seq]
        local callbackBefore = callbackSequenceHandle and callbackSequenceHandle:get() or nil
        local fuelSequenceHandle = handles[indices.fuel_seq]
        local fuelBefore = fuelSequenceHandle and fuelSequenceHandle:get() or nil
        for i, field in ipairs(M.fields) do
            local value = 0
            if field[2] then
                local handle = handles[i]
                value = handle and handle:get() or nil
                if not finite(value) then
                    value = 0
                    if i > 433 then fuelFinite = false
                    elseif i > 291 then callbackFinite = false
                    elseif i > 82 then groundFinite = false else valid = false end
                end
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
        for _, name in ipairs({"engine_out", "drive_disconnected", "damage_causes_enabled", "rotor_overspeed_failed",
            "oil_pressure_valid", "oil_pressure_qualified", "oil_pressure_low"}) do
            if v(name) ~= 0 and v(name) ~= 1 then valid = false end
        end
        if v("takeoff_exposure_s") < 0 then valid = false end
        if v("rotor_overspeed_schema") ~= 1 or v("rotor_overspeed_exposure_s") < 0 or
            v("rotor_overspeed_critical_s") < 0 then valid = false end
        if v("oil_pressure_schema") ~= 1 or v("oil_pressure_valid") ~= 1 or
            v("oil_pressure_psi") < 0 or v("oil_pressure_psi") > 1000 or
            v("oil_pressure_minimum_psi") < 50 or v("oil_pressure_minimum_psi") > 115 or
            v("oil_pressure_low") == 1 and v("oil_pressure_qualified") ~= 1 then valid = false end
        if v("impact_schema") ~= 3 or v("impact_contact_mask") < 0 or v("impact_contact_mask") > 15 or
            v("impact_contact_mask") % 1 ~= 0 then valid = false end
        for _, name in ipairs({"impact_left_force_n", "impact_right_force_n"}) do
            if v(name) < 0 or v(name) > 2e9 then valid = false end
        end
        for _, name in ipairs({"impact_left_wear", "impact_right_wear", "impact_tail_wear", "impact_tail_integrity",
            "impact_left_integrity", "impact_right_integrity"}) do
            if v(name) < 0 or v(name) > 1 then valid = false end
        end
        for _, name in ipairs({"impact_feedback_received", "impact_feedback_accepted", "impact_feedback_rejected",
            "impact_metadata_invalid", "impact_body_events"}) do
            if v(name) < 0 or v(name) % 1 ~= 0 then valid = false end
        end
        for _, name in ipairs({"impact_compression_valid", "impact_body_valid", "impact_body_source", "impact_protected"}) do
            if v(name) ~= 0 and v(name) ~= 1 then valid = false end
        end
        for _, name in ipairs({"impact_left_peak_n", "impact_right_peak_n", "impact_raw_peak_n"}) do
            if v(name) < 0 or v(name) > 2e9 then valid = false end
        end
        for _, name in ipairs({"impact_left_impulse_ns", "impact_right_impulse_ns", "impact_body_energy_j",
            "impact_body_last_energy_j", "impact_body_last_delta_v_ms", "impact_last_damage_time_s"}) do
            if v(name) < 0 then valid = false end
        end
        for _, name in ipairs({"impact_last_reject", "impact_body_reason"}) do
            if v(name) < 0 or v(name) > 4 or v(name) % 1 ~= 0 then valid = false end
        end
        if v("impact_last_damage_cause") < 0 or v("impact_last_damage_cause") > 3 or
            v("impact_last_damage_cause") % 1 ~= 0 then valid = false end
        for _, name in ipairs({"impact_left_elastic_ratio", "impact_right_elastic_ratio",
            "impact_left_contact_set", "impact_right_contact_set"}) do
            if v(name) < 0 or v(name) > 1 then valid = false end
        end
        for _, name in ipairs({"impact_left_load_ratio", "impact_right_load_ratio",
            "impact_left_body_side_energy_j", "impact_right_body_side_energy_j"}) do
            if v(name) < 0 then valid = false end
        end
        for _, name in ipairs({"impact_left_stage", "impact_right_stage"}) do
            if v(name) < 0 or v(name) > 3 or v(name) % 1 ~= 0 then valid = false end
        end
        -- Missing DCS parameters read as zero. A published core is positive, or
        -- the producer reports engine-out; an all-zero missing block is invalid.
        if v("core_integrity") <= 0 and v("engine_out") ~= 1 then valid = false end
        local function integer(value, minimum, maximum)
            return finite(value) and value % 1 == 0 and value >= minimum and (not maximum or value <= maximum)
        end
        local groundValid = groundFinite and finite(now) and now >= 0 and v("ground_schema") == 1
            and v("ground_snapshot_valid") == 1 and v("ground_qualified") == 0 and v("ground_hypothesis") == 1
            and integer(v("ground_seq"), 1) and integer(v("ground_frame"), 1)
            and v("ground_time_s") >= 0 and v("ground_dt_s") > 0 and v("ground_dt_s") <= .1
            and integer(v("ground_source_mask"), 0, 7) and integer(v("ground_raw_mask"), 0, 1023)
            and integer(v("ground_surface_type"), 0) and integer(v("ground_bad_contact_count"), 0)
            and (v("ground_protected") == 0 or v("ground_protected") == 1)
        for _, name in ipairs({"world", "body", "surface"}) do
            groundValid = groundValid and integer(v("ground_"..name.."_age"), -1)
                and integer(v("ground_"..name.."_order"), 0)
        end
        for contact = 0, 3 do
            local prefix = "ground_c"..contact.."_"
            for _, name in ipairs({"received", "frame_count", "order", "peak_order", "negative_power_samples"}) do
                groundValid = groundValid and integer(v(prefix..name), 0)
            end
            groundValid = groundValid and integer(v(prefix.."age"), -1)
                and integer(v(prefix.."raw_mask"), 0, 31) and integer(v(prefix.."peak_mask"), 0, 31)
                and integer(v(prefix.."candidate_reason"), 0, 8)
            for _, name in ipairs({"candidate_valid", "candidate_loaded"}) do
                groundValid = groundValid and (v(prefix..name) == 0 or v(prefix..name) == 1)
            end
            for _, name in ipairs({"peak_n", "candidate_normal_n", "candidate_work_j", "candidate_distance_m"}) do
                groundValid = groundValid and v(prefix..name) >= 0
            end
            if v(prefix.."candidate_valid") == 1 then
                groundValid = groundValid and v(prefix.."candidate_reason") == 0 and v("ground_source_mask") == 7
                    and v(prefix.."age") == 0 and v(prefix.."raw_mask") % 4 == 3
            end
            if v(prefix.."candidate_loaded") == 1 then
                groundValid = groundValid and v(prefix.."candidate_valid") == 1 and v(prefix.."candidate_normal_n") > 1
            end
        end
        local sequenceAfter = sequenceHandle and sequenceHandle:get() or nil
        groundValid = groundValid and sequenceBefore == v("ground_seq") and sequenceAfter == sequenceBefore
        set("ground_snapshot_valid", groundValid and 1 or 0)
        local callbackValid = callbackFinite and finite(now) and now >= 0 and v("callback_schema") == 1
            and v("callback_snapshot_valid") == 1 and integer(v("callback_seq"), 1)
            and integer(v("callback_last_cell"), -2147483648, 2147483647)
            and integer(v("callback_last_result"), 0, 5) and v("callback_last_time_s") >= 0
            and v("callback_dc_bus_v") >= 0 and v("callback_dc_bus_v") <= 28
        for _, name in ipairs({"received", "invalid", "protected", "unchanged", "reduced"}) do
            callbackValid = callbackValid and integer(v("callback_"..name), 0)
        end
        callbackValid = callbackValid and v("callback_received") == v("callback_invalid") + v("callback_protected")
            + v("callback_unchanged") + v("callback_reduced")
        for _, name in ipairs({"last_raw_valid", "last_time_valid", "last_clamped", "battery_available"}) do
            callbackValid = callbackValid and (v("callback_"..name) == 0 or v("callback_"..name) == 1)
        end
        for _, name in ipairs({"last_before", "last_after"}) do
            callbackValid = callbackValid and v("callback_"..name) >= 0 and v("callback_"..name) <= 1
        end
        for _, cell in ipairs(callbackCells) do
            local prefix = "callback_c"..cell.."_"
            callbackValid = callbackValid and integer(v(prefix.."count"), 0) and integer(v(prefix.."reduced"), 0)
                and v(prefix.."reduced") <= v(prefix.."count") and v(prefix.."count") <= v("callback_received")
                and v(prefix.."integrity") >= 0 and v(prefix.."integrity") <= 1
        end
        local callbackAfter = callbackSequenceHandle and callbackSequenceHandle:get() or nil
        callbackValid = callbackValid and callbackBefore == v("callback_seq") and callbackAfter == callbackBefore
        set("callback_snapshot_valid", callbackValid and 1 or 0)
        local fuelValid = fuelFinite and finite(now) and now >= 0 and v("fuel_schema") == 1
            and v("fuel_snapshot_valid") == 1 and integer(v("fuel_seq"), 1)
            and v("fuel_time_s") >= 0 and v("fuel_dt_s") > 0 and v("fuel_dt_s") <= 3600
        for _, name in ipairs({"unlimited", "protected"}) do
            fuelValid = fuelValid and (v("fuel_"..name) == 0 or v("fuel_"..name) == 1)
        end
        for _, tank in ipairs({"main", "aft"}) do
            local prefix = "fuel_"..tank.."_"
            fuelValid = fuelValid and integer(v(prefix.."level"), 0, 3)
                and v(prefix.."kg") >= 0 and v(prefix.."leak_kg_s") >= 0 and v(prefix.."lost_kg") >= 0
            if v("fuel_unlimited") == 1 or v("fuel_protected") == 1 or v(prefix.."kg") == 0 or v(prefix.."level") == 0 then
                fuelValid = fuelValid and v(prefix.."leak_kg_s") == 0
            end
        end
        local fuelAfter = fuelSequenceHandle and fuelSequenceHandle:get() or nil
        fuelValid = fuelValid and fuelBefore == v("fuel_seq") and fuelAfter == fuelBefore
        set("fuel_snapshot_valid", fuelValid and 1 or 0)
        set("schema_revision", 8)
        set("sample_time_s", finite(now) and now or 0)
        set("valid", valid and 1 or 0)
        set("effective_power_available_pct", valid and
            v("atmospheric_power_available_pct") * v("power_scale") or 0)
        local pristine = valid and v("engine_out") == 0 and v("drive_disconnected") == 0
            and v("rotor_overspeed_failed") == 0 and v("oil_pressure_low") == 0
        for _, name in ipairs({"core_integrity", "compartment_integrity", "power_scale",
            "oil_fraction", "oil_pressure_scale"}) do
            pristine = pristine and v(name) == 1
        end
        for _, name in ipairs({"drive_wear", "lubrication_wear", "abuse_wear", "thermal_wear", "n1_wear", "rotor_overspeed_wear"}) do
            pristine = pristine and v(name) == 0
        end
        for _, name in ipairs({"impact_left_wear", "impact_right_wear", "impact_tail_wear"}) do
            pristine = pristine and v(name) == 0
        end
        for _, name in ipairs({"impact_left_integrity", "impact_right_integrity", "impact_tail_integrity"}) do
            pristine = pristine and v(name) == 1
        end
        set("pristine", pristine and 1 or 0)
        return values
    end
    return reader
end
return M
