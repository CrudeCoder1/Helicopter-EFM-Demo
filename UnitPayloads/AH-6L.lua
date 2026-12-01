local unitPayloads = {
	["name"] = "AH-6L",
	["payloads"] = {
		[1] = {
			["name"] = "01 - M134 minigun *2, Hydra 70 *14",
			["pylons"] = {
				[1] = {
					["CLSID"] = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}",
					["num"] = 1,
				},
				[2] = {
					["CLSID"] = "{AH6L_M134}",
					["num"] = 2,
				},
				[5] = {
					["CLSID"] = "{AH6L_M134}",
					["num"] = 5,
				},
				[6] = {
					["CLSID"] = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}",
					["num"] = 6,
				},
			},
			["tasks"] = {
				[1] = 31,
				[2] = 32,
			},
		},

		[2] = {
			["name"] = "02 - M134 minigun, Hydra 70 *7, GAU-19 .50 Cal",
			["pylons"] = {
				[1] = {
					["CLSID"] = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}",
					["num"] = 1,
				},
				[2] = {
					["CLSID"] = "{AH6L_M134}",
					["num"] = 2,
				},
				[6] = {
					["CLSID"] = "{AH6LGAU-19}",
					["num"] = 6,
				},
			},
			["tasks"] = {
				[1] = 31,
				[2] = 32,
			},
		},

		[3] = {
			["name"] = "03 - M134 minigun *2, FIM-92 Stinger *4",
			["pylons"] = {
				{["CLSID"] = "OH58D_FIM_92_L", ["num"] = 1},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 2},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 5},
				{["CLSID"] = "OH58D_FIM_92_R", ["num"] = 6},
			},
			["tasks"] = {31, 32},
		},
		-- Per-pylon code configuration is pilot-tested; each new code and MP need separate checks.
		[4] = {
			["name"] = "04 - M134 minigun *2, AGM-114K *4 - Laser 1688",
			["pylons"] = {
				{["CLSID"] = "OH58D_AGM_114_L", ["num"] = 1, ["settings"] = {["laser_code"] = 1688}},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 2},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 5},
				{["CLSID"] = "OH58D_AGM_114_R", ["num"] = 6, ["settings"] = {["laser_code"] = 1688}},
			},
			["tasks"] = {31, 32},
		},
		[5] = {
			["name"] = "05 - M134 minigun *2, AGM-114K *4 - Laser 1113",
			["pylons"] = {
				{["CLSID"] = "OH58D_AGM_114_L", ["num"] = 1, ["settings"] = {["laser_code"] = 1113}},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 2},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 5},
				{["CLSID"] = "OH58D_AGM_114_R", ["num"] = 6, ["settings"] = {["laser_code"] = 1113}},
			},
			["tasks"] = {31, 32},
		},
		[6] = {
			["name"] = "06 - M134 minigun *2, AGM-114K *4 - Laser 1511",
			["pylons"] = {
				{["CLSID"] = "OH58D_AGM_114_L", ["num"] = 1, ["settings"] = {["laser_code"] = 1511}},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 2},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 5},
				{["CLSID"] = "OH58D_AGM_114_R", ["num"] = 6, ["settings"] = {["laser_code"] = 1511}},
			},
			["tasks"] = {31, 32},
		},
		[7] = {
			["name"] = "07 - M134 minigun *2, AGM-114K *4 - Laser 1711",
			["pylons"] = {
				{["CLSID"] = "OH58D_AGM_114_L", ["num"] = 1, ["settings"] = {["laser_code"] = 1711}},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 2},
				{["CLSID"] = "{AH6L_M134}", ["num"] = 5},
				{["CLSID"] = "OH58D_AGM_114_R", ["num"] = 6, ["settings"] = {["laser_code"] = 1711}},
			},
			["tasks"] = {31, 32},
		},
		-- Intentionally non-historical; store geometry and live firing need pilot checks.
		[8] = {
			["name"] = "fictional - GIAT M621 (right inner, 20 mm, 240 rounds)",
			["pylons"] = {
				{["CLSID"] = "{AH6L_GIAT_M621_APHE}", ["num"] = 5},
			},
			["tasks"] = {31, 32},
		},
		[9] = {
			["name"] = "fictional - FN HMP400 *2 (outer pylons, 12.7 mm, 400 rounds/pod)",
			["pylons"] = {
				{["CLSID"] = "{AH6L_FN_HMP400}", ["num"] = 1},
				{["CLSID"] = "{AH6L_FN_HMP400}", ["num"] = 6},
			},
			["tasks"] = {31, 32},
		},
		[10] = {
			["name"] = "fictional - APKWS M151 *14 (M260 outer pods)",
			["pylons"] = {
				{["CLSID"] = "{M260_APKWS_M151}", ["num"] = 1},
				{["CLSID"] = "{M260_APKWS_M151}", ["num"] = 6},
			},
			["tasks"] = {31, 32},
		},
	},
	["tasks"] = {
	},
	["unitType"] = "AH-6L",
}
return unitPayloads
