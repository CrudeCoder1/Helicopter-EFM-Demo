-- Dedicated per-head non-sensor display. No navigation controller or camera.
dofile(LockOn_Options.common_script_path..'devices_defs.lua')
indicator_type=indicator_types.COMMON
-- Match the sensor indicator: let DCS obscure the entire cockpit naturally.
purposes={render_purpose.GENERAL}
page_subsets={LockOn_Options.script_path..'TGP/screen_page.lua'}
pages={{1}}
init_pageID=1
need_to_be_closed=true
