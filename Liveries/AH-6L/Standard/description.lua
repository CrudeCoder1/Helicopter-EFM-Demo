livery = {

	{"AH6L_EXT_01", 0 , "AH6L_EXT_01", true};
	{"AH6L_EXT_02", 0 , "AH6L_EXT_02", true};
	{"AH6L_EXT_03", 0 , "AH6L_EXT_03", true};
	{"AH6L_EXT_INTERNAL", 0 , "AH6L_EXT_INTERNAL", true};
	{"AH6L_EXT_STORES", 0 , "AH6L_EXT_STORES", true};
	{"AH6L_EXT_DOORS", 0 , "AH6L_EXT_DOORS", true};

	{"AH6L_EXT_CPT_1", 0 , "AH6L_EXT_Cockpit_1", true};
	{"AH6L_EXT_CPT_2", 0 , "AH6L_EXT_Cockpit_2", true};

}
name = "USA standard"
countries = {"USA"}

-- Repaintable pod materials, shared by both LODs.
livery[#livery+1]={"AH6LTGP_Housing", 0, "AH6LTGP_Housing_Albedo", true};
livery[#livery+1]={"AH6LTGP_Housing", ROUGHNESS_METALLIC, "AH6LTGP_Housing_RoughMet", true};
livery[#livery+1]={"AH6LTGP_Mount", 0, "AH6LTGP_Mount_Albedo", true};
livery[#livery+1]={"AH6LTGP_Mount", ROUGHNESS_METALLIC, "AH6LTGP_Mount_RoughMet", true};
