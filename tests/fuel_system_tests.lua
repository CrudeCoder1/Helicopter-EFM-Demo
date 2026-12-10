-- Actual fuel device, binding router and shared MFD logic; no simulator/files.
local root=AH6L_TEST_ROOT or'./'
LockOn_Options={script_path=root..'Cockpit/Scripts/',init_conditions={birth_place='GROUND_COLD'}}
package.preload.i_18n=function()return {translate=function(s)return s end}end
class_type={BTN=1,TUMB=2,LEV=3,MOVABLE_LEV=4}
dofile(LockOn_Options.script_path..'clickabledata.lua')
local handle=elements.PNT_152
assert(handle.arg[1]==152 and handle.arg[2]==152)
assert(handle.arg_value[1]==-1 and handle.arg_value[2]==1)
assert(handle.arg_lim[1][1]==-1 and handle.arg_lim[1][2]==1)
local values,args,packets,listeners={},{},{},{}
get_param_handle=function(name)return{
    get=function()return values[name]or 0 end,set=function(_,v)values[name]=v end}end
make_default_activity=function()end
local fuelCommand
local fuel={performClickableAction=function(_,id,v)
    if id==device_commands.FuelPumpSw then args[12]=v end
    if id==device_commands.AuxHandle then args[152]=v end
    fuelCommand(id,v)
end}
GetSelf=function()return fuel end
dispatch_action=function(device,id,v)
    assert(device==nil);packets[#packets+1]={id,v}
end
dofile(LockOn_Options.script_path..'Systems/FuelSystem.lua')
fuelCommand=SetCommand
local function sent(id,value)
    local before=#packets;fuelCommand(id,value)
    assert(#packets==before+1)
    assert(packets[#packets][1]==id and packets[#packets][2]==devices.FUEL_SYSTEM+(value+2)/8)
end
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'})do
    packets={};LockOn_Options.init_conditions.birth_place=birth;post_initialize()
    assert(#packets==1)
    assert(args[12]==(birth=='GROUND_COLD'and 0 or 1))
end
for _,v in ipairs({0,1})do
    sent(device_commands.FuelPumpSw,v);sent(device_commands.FuelShutoffSw,v)
end
for _,v in ipairs({-1,0,1})do sent(device_commands.AuxHandle,v)end
local count=#packets
for _,id in ipairs({device_commands.FuelPumpSw,device_commands.FuelShutoffSw,device_commands.AuxHandle})do
    for _,v in ipairs({0/0,math.huge,-math.huge,.5,-.5,2,'1'})do fuelCommand(id,v)end
end
assert(#packets==count)
local catalogue=dofile(LockOn_Options.script_path..'CockpitBindings.lua')
assert(not catalogue.excluded.FuelPumpSw)
get_cockpit_draw_argument_value=function(arg)return args[arg]or 0 end
GetDevice=function(id)assert(id==devices.FUEL_SYSTEM);return fuel end
local helper={listen_command=function(_,id)listeners[id]=true end}
local route=dofile(LockOn_Options.script_path..'Systems/CockpitInput.lua')(catalogue,devices,device_commands,helper)
local actions=0
for _,a in ipairs(catalogue.actions())do
    if a.control.command=='FuelPumpSw'then
        assert(a.control.slot==107 and not a.control.efm and listeners[a.id])
        local before=#packets;assert(route(a.id,1));assert(#packets==before+1)
        actions=actions+1
        if a.release~=nil then before=#packets;route(a.id,0);assert(#packets==before+1)end
    end
end
assert(actions==4)
-- Named IDs stay unchanged even though their animation signs are corrected.
local detents={AFT={id=11000+5*16+3,value=1},OFF={id=11000+5*16+4,value=0},FWD={id=11000+5*16+5,value=-1}}
local named=0
for _,a in ipairs(catalogue.actions())do
    if a.control.command=='AuxHandle'and a.operation=='set'then
        local label=a.control.labels[a.id-(11000+5*16+2)]
        local expected=detents[label]
        assert(expected and a.id==expected.id and a.value==expected.value)
        local before=#packets;assert(route(a.id,1));assert(#packets==before+1)
        assert(args[152]==expected.value)
        assert(packets[#packets][1]==device_commands.AuxHandle)
        assert(packets[#packets][2]==devices.FUEL_SYSTEM+(expected.value+2)/8)
        named=named+1
    end
end
assert(named==3)
-- Transfer recognition needs measured AFT depletion AND physically AFT (+1).
local scratch=dofile(LockOn_Options.script_path..'Modern/scratchpad.lua').new()
local model=dofile(LockOn_Options.script_path..'Modern/systems.lua')
local function indication(detent,depleting)
    local params={FM_PHYSICS_REVISION=20,MainFuelTank_lb=200,AftFuelTank_lb=100,DBG_FUEL_FLOW=200}
    local sys=model.new({scratch=scratch,get=function(k)return params[k]or 0 end,
        set=function(k,v)params[k]=v end,draw=function(arg)return arg==152 and detent or 0 end})
    for i=0,30 do
        if depleting then params.AftFuelTank_lb=100-197*2.20462262185*i*.1/3600 end
        sys:update(i*.1)
    end
    return params.AH6LSYS_FUEL_BASIS
end
assert(indication(1,true)=='MAIN + AFT / AUX OPEN')
assert(indication(1,false)=='MAIN ONLY / CHECK XFER')
assert(indication(-1,true)=='MAIN ONLY / AUX CLOSED')
assert(indication(0,true)=='MAIN ONLY / AUX CLOSED')
print('PASS: fuel device packed routing, append-only pump bindings, hot/cold initialization, invalid inputs and measured AFT-only MFD transfer')
