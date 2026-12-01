local self_ID = "AH-6L"
declare_plugin(self_ID,
{
dirName			= current_mod_path,
displayName		= _("AH-6L Little Bird"),
fileMenuName	= _("AH-6L"),
version         = "0.1.0-ah6l",
state			= "installed",
--developerName	= _(" "),
info			= _("AH-6L Little Bird, a community helicopter derived from the AH-6J EFM demo."),
encyclopedia_path = current_mod_path..'/Encyclopedia',

binaries =
{ 
'AH6L',
'AH6LTGP', -- experimental default-off cockpit MFD
},
Skins =
{
	{
		name	= "AH-6L",
		dir		= "Skins/1"
	},
},
Missions =
{
	{
		name	= _("AH-6L"),
		dir		= "Missions",
	},
},
LogBook =
{
	{
		name	= _("AH-6L"),
		type	= "AH-6L",
	},
},
InputProfiles = 
{
	["AH-6L"] = current_mod_path .. '/Input',
},
Options =
{
    {
        name		= _("AH-6L"),
        nameId		= "AH-6L",
        dir			= "Options",
        CLSID		= "{AH-6L options}",
		--allow_in_simulation = true
    },
},
})
-------------------------------------------------------------------------------
mount_vfs_model_path(current_mod_path.."/Shapes")
mount_vfs_model_path(current_mod_path.."/Cockpit/Shapes")
-- Reference installed core AI assets; do not redistribute the Kiowa models.
-- Its plugin declares the OH58D_AGM_114 and OH58D_FIM_92 loadouts.
mount_vfs_model_path("CoreMods/aircraft/OH-58D/Shapes")
mount_vfs_texture_path("CoreMods/aircraft/OH-58D/Textures/OH58D")
-- Fictional cannons reference installed core models/textures, never copy them.
mount_vfs_model_path("CoreMods/aircraft/SA342/Shapes")
mount_vfs_texture_path("CoreMods/aircraft/SA342/Textures/SA342_Weapons")
mount_vfs_liveries_path (current_mod_path.."/Liveries")
mount_vfs_texture_path(current_mod_path.."/Textures")
mount_vfs_texture_path(current_mod_path.."/Textures/AH6L_ExternalTextures")
mount_vfs_texture_path(current_mod_path.."/Cockpit/Textures/AH6L_CockpitTextures")
mount_vfs_texture_path(current_mod_path.."/Cockpit/Textures/Avionics")--for textures used in cockpit systems i.e. digital fonts
mount_vfs_texture_path(current_mod_path.."/Skins/1/ME")

-- User-authorized exterior fit installation: optional chin station/store/icon.
-- Sensor video/laser gating and live pod-local animation are separate work.
mount_vfs_model_path(current_mod_path..'/TGPExteriorRuntimeAssets/Shapes')
mount_vfs_texture_path(current_mod_path..'/TGPExteriorRuntimeAssets/Textures')
local tgpConfig=dofile(current_mod_path..'/TGPExteriorRuntimeAssets/config.lua')
local tgpEquipment=dofile(current_mod_path..'/TGPExteriorRuntimeAssets/equipment.lua')
local tgpLoadout=tgpEquipment.loadout(tgpConfig)
tgpLoadout.Picture=current_mod_path..'/TGPExteriorRuntimeAssets/UI/'..tgpLoadout.Picture
declare_loadout(tgpLoadout)

dofile(current_mod_path..'/AH-6L.lua')
dofile(current_mod_path..'/Weapons/AH6LWeapons.lua')
dofile(current_mod_path..'/Weapons/FictionalCannons.lua') -- unique AH-6L stores; stock Gazelle guns unchanged
dofile(current_mod_path..'/UnitPayloads/AH-6L.lua')
dofile(current_mod_path.."/Views.lua")
make_view_settings('AH-6L', ViewSettings, SnapViews)

local cfg_path = current_mod_path.."/FM_Config.lua"
dofile(cfg_path)
EFM[1] 				= self_ID
EFM[2] 				= 'AH6L'
EFM.config_path 	= cfg_path

make_flyable('AH-6L',current_mod_path..'/Cockpit/Scripts/', EFM, current_mod_path..'/comm.lua')


-- Additional MFD10 cockpit: accepted main mesh and navigation remain intact.
mount_vfs_model_path(current_mod_path..'/MFD10RuntimeAssets/Shapes')
mount_vfs_texture_path(current_mod_path..'/MFD10RuntimeAssets/Textures')
add_plugin_systems('AH6L_MFD10','*',current_mod_path..'/Cockpit/MFD10/',{['AH-6L']={}})

add_plugin_systems('AH6L_AH6LM_COPILOT','*',current_mod_path..'/Cockpit/MFD10Copilot/',{['AH-6L']={}})
mount_vfs_model_path(current_mod_path..'/MFKRuntimeAssets/Shapes')
mount_vfs_texture_path(current_mod_path..'/MFKRuntimeAssets/Textures')
add_plugin_systems('AH6L_MFK','*',current_mod_path..'/Cockpit/MFK/',{['AH-6L']={}})
plugin_done()
