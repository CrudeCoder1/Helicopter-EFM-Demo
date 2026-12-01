elements={}
if not dofile(LockOn_Options.script_path..'scope.lua').allowed()then return end
local keys=dofile(LockOn_Options.script_path..'../Scripts/Modern/mfk_keys.lua')
local translate=require('i_18n').translate
cursor_mode={CUMODE_CLICKABLE=0,CUMODE_CLICKABLE_AND_CAMERA=1,CUMODE_CAMERA=2}
clickable_mode_initial_status=cursor_mode.CUMODE_CLICKABLE
use_pointer_name=true;direction=1;cyclic_by_default=true
for _,key in ipairs(keys)do
    elements[key.connector]={class={class_type.BTN},hint=translate('MFK - '..key.label),device=1,
        action={key.press},stop_action={key.release},arg={key.argument},arg_value={1},arg_lim={{0,1}},
        use_release_message={true},animated={false},relative={false},cycle=true,updatable=true,use_OBB=true}
end
