-- Actual registry, clickable definitions, binding catalogue/router and full helper.
local root=AH6L_TEST_ROOT or './'
LockOn_Options={script_path=root..'Cockpit/Scripts/', init_conditions={birth_place='GROUND_HOT'}}
package.preload.i_18n=function() return {translate=function(s) return s end} end
class_type={BTN=1,TUMB=2,LEV=3,MOVABLE_LEV=4}
dofile(LockOn_Options.script_path..'clickabledata.lua')
local catalogue=dofile(LockOn_Options.script_path..'CockpitBindings.lua')
assert(device_commands.ARC210_squelch==3145)
assert(device_commands.P_N2GovTrim==3146 and device_commands.CP_N2GovTrim==3147)
local args, calls, dispatched, listeners, updates, params={},{},{},{},{},{}
local helper={
    listen_command=function(_, id) listeners[id]=true end,
    listen_event=function() end,
    performClickableAction=function(_, id, value)
        calls[#calls+1]={id,value}
        for _,c in ipairs(catalogue.controls) do
            if device_commands[c.command]==id then args[c.argument]=value end
        end
    end,
}
GetSelf=function() return helper end
GetDevice=function() error('Unexpected device') end
get_cockpit_draw_argument_value=function(arg) return args[arg] or 0 end
get_param_handle=function(name)
    return {get=function() return params[name] or 0 end, set=function(_,v) params[name]=v end}
end
get_plugin_option_value=function() return 0 end
make_default_activity=function() end
set_aircraft_draw_argument_value=function() end
get_clickable_element_reference=function(name)
    return {update=function() updates[name]=(updates[name] or 0)+1 end}
end
dispatch_action=function(device, id, value)
    assert(device==nil); dispatched[#dispatched+1]={id,value}
end
dofile(LockOn_Options.script_path..'Systems/EFM_Helper.lua')
post_initialize()
assert(args[158]==0 and args[164]==0)
assert(#dispatched==0, 'Initialization must not trim the governor')
local actions=catalogue.actions()
local all={}
for _,a in ipairs(actions) do assert(not all[a.id]); all[a.id]=true end
for _,side in ipairs({{'P_N2GovTrim',158,105}, {'CP_N2GovTrim',164,106}}) do
    local name,arg,slot=unpack(side)
    local command=device_commands[name]
    local element=elements['PNT_'..arg]
    assert(element.device==devices.EFM_HELPER)
    for i,value in ipairs({-1,1}) do
        assert(element.action[i]==command and element.stop_action[i]==command)
        assert(element.arg[i]==arg and element.arg_value[i]==value)
        assert(element.stop_value[i]==0 and element.use_release_message[i])
    end
    local holds={}
    for _,a in ipairs(actions) do
        if a.control.command==name then
            assert(a.control.slot==slot and a.control.efm and a.operation=='hold')
            assert(listeners[a.id] and a.release==0)
            holds[a.value]=a.id
        end
    end
    assert(holds[-1] and holds[1])
    local function send(id, input, expected)
        local before=#dispatched
        SetCommand(id,input)
        assert(#dispatched==before+1, 'Must dispatch exactly once')
        local last=dispatched[#dispatched]
        assert(last[1]==command and last[2]==expected)
        assert(calls[#calls][1]==command and calls[#calls][2]==expected)
        assert(args[arg]==expected)
    end
    send(holds[1],1,1); send(holds[1],0,0)
    send(holds[-1],1,-1); send(holds[1],1,0)
    send(holds[-1],0,1); send(holds[1],0,0)
    send(holds[1],1,1); send(holds[-1],1,0)
    send(holds[1],0,-1); send(holds[-1],0,0)
    send(holds[1],1,1); send(holds[1],0/0,0)
end
update()
assert(updates.PNT_158==1 and updates.PNT_164==1)
LockOn_Options.init_conditions.birth_place='GROUND_COLD'; post_initialize()
assert(args[158]==0 and args[164]==0)
-- Both real profile generators expose these actions without personal assignments.
local realDofile=dofile
for _,kind in ipairs({'keyboard','joystick'}) do
    folder=root..'Input/'..kind..'/'
    external_profile=function() return {keyCommands={},axisCommands={}} end
    defaultDeviceAssignmentFor=function() return {} end
    join=function(target, values) for _,v in ipairs(values) do target[#target+1]=v end end
    _=function(s) return s end
    local profile=realDofile(folder..'default.lua')
    local count=0
    for _,row in ipairs(profile.keyCommands) do
        if row.name:find('N2 Governor',1,true) then
            assert(not row.combos and row.up==row.down and row.value_up==0)
            count=count+1
        end
    end
    assert(count==4)
end
print('PASS: governor registry, clickables, bindings, overlap/release and helper initialization/connectors')
