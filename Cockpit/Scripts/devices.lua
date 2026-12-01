-------DEVICE IDs, Do not change unless updated in EFM
devices = {
-- 0 reserved for mainpanel
ELECTRIC_SYSTEM = 1,
WEAPON_SYSTEM 	= 2,
RWR		 		= 3,
LIGHTING		= 4,
NVGs			= 5,
AVIONICS		= 6,
DIGITAL_CLOCK 	= 7,
KNEEBOARD 		= 8,
EFM_HELPER 		= 9,
VIDS	 		= 10,
FUEL_SYSTEM		= 11,
Flight_Control	= 12,
ARGUS7000		= 13,
TACAN			= 14,
TNL3100		    = 15,
INTERCOM		= 16,
RADIO_1         = 17,
RADIO_2         = 18,
P_INTERCOM_PANEL= 19,
YAW_RECORDER     = 22, -- read-only; 20/21 remain reserved by TGP/register.lua
RADIO_3          = 24, -- ARC-210; 23 belongs to the modern NAV device
}
