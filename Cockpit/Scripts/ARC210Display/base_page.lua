-- SPDX-License-Identifier: GPL-3.0-only
dofile(LockOn_Options.common_script_path..'elements_defs.lua')
SetScale(METERS)
local font=MakeFont({used_DXUnicodeFontData='AH6L_LED_MATRIX_FONT'},{80,255,90,255})
local base=CreateElement('ceSimple')
base.name='AH6L_ARC210_BASE';base.init_rot={0,0,80.77}
base.element_params={'ARC210_DISPLAY_ON'};base.controllers={{'parameter_in_range',0,.5,1.5}}
Add(base)
for i=1,2 do
    local line=CreateElement('ceStringPoly')
    line.name='AH6L_ARC210_LINE'..i;line.material=font;line.alignment='CenterCenter'
    line.init_pos={0,i==1 and .002 or -.004,0};line.stringdefs={.0035,.0024,0,0}
    line.formats={'%s'};line.element_params={'ARC210_LINE'..i}
    line.controllers={{'text_using_parameter',0,0}};line.parent_element=base.name
    Add(line)
end
