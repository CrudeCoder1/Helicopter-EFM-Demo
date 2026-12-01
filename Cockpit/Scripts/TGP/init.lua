dofile(LockOn_Options.common_script_path..'devices_defs.lua')
indicator_type=indicator_types.COMMON
-- Normal cockpit pass: DCS blackout/death/fire effects must
-- obscure both sensor video and symbology, not leave an after-effects overlay.
purposes={render_purpose.GENERAL}
page_subsets={LockOn_Options.script_path..'TGP/dual_page.lua'}
pages={{1}}
init_pageID=1
render_target=0
render_target_always=false
-- No dedicated_viewport, screenspace mode, monitor export or main-view changes.
