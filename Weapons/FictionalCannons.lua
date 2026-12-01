-- AH-6L-only stores. Reference installed core shells/models; never execute the
-- donor script or mutate its registered guns/loadouts. One launch request must
-- not commit the whole ammunition supply after the pilot releases the trigger.
-- Native firing/trigger-release behavior still requires an in-game check.
local function effects(giat)
    local result = {
        {name = "FireEffect", arg = 433},
        {name = "HeatEffectExt", shot_heat = 7.823, barrel_k = 0.462 * 2.7, body_k = 0.462 * 14.3},
    }
    if giat then
        result[#result + 1] = {name = "TurretRecoil", recoil_arg = 350, spring_coeff = 0.3, recoil_coeff = 0.5}
    end
    result[#result + 1] = {name = "SmokeEffect"}
    return result
end

local function store(name, label, model, picture, empty, weight, weaponType, mount, count)
    local definition = {
        category = CAT_PODS,
        CLSID = "{" .. name .. "}",
        displayName = _("fictional - " .. label .. " (AH-6L trigger-controlled)"),
        Picture = picture,
        attribute = {wsType_Weapon, wsType_GContainer, wsType_Cannon_Cont, WSTYPE_PLACEHOLDER},
        wsTypeOfWeapon = {wsType_Weapon, wsType_Shell, wsType_Shell_A, weaponType},
        Weight_Empty = empty,
        Weight = weight,
        Cx_pil = 0.001220703125,
        kind_of_shipping = 2,
        gun_mounts = {declare_weapon(mount)},
        shape_table_data = {{name = name, file = model, life = 1, fire = {0, 1}, username = name, index = WSTYPE_PLACEHOLDER}},
        Elements = {{Position = {0, 0, 0}, ShapeName = model}},
    }
    -- Preserve the native HMP reduced-ammunition store metadata.
    if count then definition.count = count end
    declare_loadout(definition)
end

local giatBelts = {
    {"APHE", "Combat mix 4x AP 1x HE", {3, 3, 3, 3, 2}},
    {"HEAP", "combat mix 4x HE 1x AP", {1, 1, 1, 1, 4}},
    {"HE", "HE", {1, 1, 1, 1, 2}},
    {"SAPHEI", "SAPHEI", {5, 5, 5, 5, 4}},
    {"AP", "AP", {3, 3, 3, 3, 4}},
}
for index, belt in ipairs(giatBelts) do
    local name = "AH6L_GIAT_M621_" .. belt[1]
    local mount = {
        category = CAT_GUN_MOUNT, name = name .. "_GUN",
        supply = {shells = {"M61_20_HE_INVIS", "M61_20_HE", "M61_20_AP", "M61_20_TP_T", "M61_20_PGU28"},
            mixes = {belt[3]}, count = 240},
        gun = {max_burst_length = 1, rates = {740}, recoil_coeff = 0.5, barrels_count = 1},
        ejector_pos = {-1.707, -0.322, 0.153}, ejector_dir = {0, -1, 1},
        supply_position = {-1.661, 0.021, -0.045}, aft_gun_mount = false,
        effective_fire_distance = 1200, drop_cartridge = 204,
        -- Keep the donor's per-belt differences rather than normalize its aim.
        muzzle_pos = index == 1 and {1.497, -0.699, 0.636} or {2.244, -0.387, 1.029},
        muzzle_pos_connector = "GUN_POINT", azimuth_initial = 0,
        elevation_initial = index == 1 and -2 or -3,
        effect_arg_number = 433, effects = effects(true),
    }
    store(name, "GIAT M621 (240x " .. belt[2] .. ")", "SA342_GIAT", "oh58brau.png",
        45.5, 45.5 + 240 * 0.349, wsType_Shell_SPPU, mount)
end

for _, count in ipairs({400, 200, 100}) do
    local name = "AH6L_FN_HMP400" .. (count == 400 and "" or "_" .. count)
    local mount = {
        category = CAT_GUN_MOUNT, name = name .. "_GUN",
        supply = {shells = {"M2_12_7", "M2_12_7_T", "M242_25_HE_M792"}, mixes = {{1, 1, 2}}, count = count},
        gun = {max_burst_length = 1, rates = {1025}, recoil_coeff = 1, barrels_count = 1},
        ejector_pos = {0, 0, 0}, ejector_dir = {0, 0, 0}, supply_position = {0, 0.3, -0.3},
        aft_gun_mount = false, effective_fire_distance = 3000, drop_cartridge = 0,
        muzzle_pos = {0, 0, 0}, muzzle_pos_connector = "Point_Gun",
        azimuth_initial = 0, elevation_initial = 0,
        effect_arg_number = 433, effects = effects(false),
    }
    store(name, "FN HMP400 (" .. count .. "rnds)", "HMP400", "l081.png",
        89, 89 + count * 0.117, wsTypeVulkan, mount, count ~= 400 and count or nil)
end
