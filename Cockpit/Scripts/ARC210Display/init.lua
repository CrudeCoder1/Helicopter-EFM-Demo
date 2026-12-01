-- SPDX-License-Identifier: GPL-3.0-only
dofile(LockOn_Options.common_script_path..'devices_defs.lua')
indicator_type=indicator_types.COMMON
init_pageID=1
purposes={render_purpose.GENERAL}
page_subsets={[1]=LockOn_Options.script_path..'ARC210Display/base_page.lua'}
pages={{1}}
