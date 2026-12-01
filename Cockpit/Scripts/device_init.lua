dofile(LockOn_Options.script_path.."devices.lua")
dofile(LockOn_Options.common_script_path.."tools.lua")
	
MainPanel = {"ccMainPanel",LockOn_Options.script_path.."mainpanel_init.lua"}
	
creators = {}
creators[devices.ELECTRIC_SYSTEM]	= {"avSimpleElectricSystem"} -- needed for simpleRWR to work
creators[devices.WEAPON_SYSTEM]		= {"avSimpleWeaponSystem"	,LockOn_Options.script_path.."Systems/Weapons.lua"}
creators[devices.RWR]	 			= {"avSimpleRWR"			,LockOn_Options.script_path.."RWR/device/RWR_device.lua"}	
creators[devices.LIGHTING]			= {"avLuaDevice"			,LockOn_Options.script_path.."Systems/Lighting.lua"}
creators[devices.AVIONICS]    		= {"avLuaDevice"            ,LockOn_Options.script_path.."Systems/Avionics.lua"}
creators[devices.YAW_RECORDER]       = {"avLuaDevice"            ,LockOn_Options.script_path.."Systems/YawRecorder.lua"}
creators[devices.DIGITAL_CLOCK]    	= {"avLuaDevice"            ,LockOn_Options.script_path.."M880A_digitalClock/M880A_device.lua"}
creators[devices.EFM_HELPER]    	= {"avLuaDevice"            ,LockOn_Options.script_path.."Systems/EFM_Helper.lua"} 
creators[devices.VIDS]    			= {"avLuaDevice"            ,LockOn_Options.script_path.."VIDS/VIDS_device.lua"}
creators[devices.FUEL_SYSTEM]    	= {"avLuaDevice"            ,LockOn_Options.script_path.."Systems/FuelSystem.lua"}
creators[devices.ARGUS7000]        	= {"avLuaDevice"            ,LockOn_Options.script_path.."ARGUS7000/device/ARGUS7000_Device.lua"}
creators[devices.TACAN]        		= {"avLuaDevice"            ,LockOn_Options.script_path.."Systems/TACAN.lua"}
creators[devices.TNL3100]        	= {"avLuaDevice"            ,LockOn_Options.script_path.."TNL3100/device/TNL3100_Device.lua"}
creators[devices.NVGs] 				= {"avNightVisionGoggles"}

-- Engine-owned stock devices; original panel/radio controllers remain the owners.
creators[devices.RADIO_1] = {"avDefaultLuaRadio",LockOn_Options.script_path.."Radios/Stock/radio1.lua"}
creators[devices.RADIO_2] = {"avDefaultLuaRadio",LockOn_Options.script_path.."Radios/Stock/radio2.lua"}
creators[devices.RADIO_3] = {"avDefaultLuaRadio",LockOn_Options.script_path.."Radios/Stock/radio3.lua"}
creators[devices.INTERCOM] = {"avIntercom",LockOn_Options.script_path.."Radios/Stock/intercom.lua"}
creators[devices.P_INTERCOM_PANEL] = {"avLuaDevice",LockOn_Options.script_path.."Radios/Stock/panel.lua"}

indicators = {}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."FuelIndicator/init.lua",			nil,{{"FG_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."DigitalHeadingIndicator/init.lua",nil,{{"DHI_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."RadarAltitude/init.lua",			nil,{{"RADALT_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."VIDS/RightDisplay/init.lua", 		nil,{{"VIDS2_PTR_CENTER",nil,nil}}} 
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."VIDS/LeftDisplay/init.lua", 		nil,{{"VIDS_PTR_CENTER",nil,nil}, {nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."RWR/Indicator/init.lua",			nil,{{"RWR_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."M880A_digitalClock/init.lua",		nil,{{"CLOCK_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."ARC182Display/init.lua",			nil,{{"ARC182_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."ARC210Display/init.lua",nil,{{"ARC210_PTR_CENTER",nil,nil}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."ARGUS7000/indicator/init.lua",	nil,{{"ARGUS_PTR_CENTER","ARGUS_PTR_BOTTOM","ARGUS_PTR_RIGHT"}}}
indicators[#indicators + 1] = {"ccIndicator",LockOn_Options.script_path.."TNL3100/indicator/init.lua",	    nil,{{"TRIMBLE_PTR_CENTER","TRIMBLE_PTR_BOTTOM","TRIMBLE_PTR_RIGHT"}}}
indicators[#indicators + 1] = {"ccControlsIndicatorBase", LockOn_Options.script_path.."ControlsIndicator/ControlsIndicator.lua", nil}


dofile(LockOn_Options.common_script_path.."KNEEBOARD/declare_kneeboard_device.lua")

-- Independent model-free TGP screen; ARGUS and main viewport unchanged.
dofile(LockOn_Options.script_path.."TGP/register.lua")
