-- Route only the new, private input IDs through the existing clickable devices.
-- Nothing runs per frame; startup options and legacy inputs are not changed.
return function(catalogue, devices, commands, helper)
    local actions, held = {}, {}
    for _,a in ipairs(catalogue.actions()) do
        assert(not actions[a.id], 'Duplicate cockpit input ID')
        assert(devices[a.control.device] and commands[a.control.command], 'Unknown cockpit input target')
        actions[a.id]=a
        helper:listen_command(a.id)
    end
    local function finite(n)
        return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
    end
    local function clamp(n, low, high) return math.max(low, math.min(high, n)) end
    local function read(c) return get_cockpit_draw_argument_value(c.argument) end
    return function(command, input)
        local a=actions[command]
        if not a then return false end
        if not finite(input) then
            if a.control.combineHolds then input=0 else return true end
        end
        if not a.axis and a.operation~='hold' and input<=0 then return true end
        local c, value=a.control,a.value
        if a.operation=='axis' then
            value=(clamp(input,-1,1)+1)/2
        elseif a.operation=='hold' then
            value=input>0 and a.value or a.release
            if c.combineHolds then
                -- Opposite bindings cancel; releasing one must not release the other.
                held[a.id]=input>0 and a.value or nil
                value=0
                for id,direction in pairs(held) do
                    if actions[id].control==c then value=value+direction end
                end
                value=clamp(value,-1,1)
            end
        elseif a.operation=='toggle' then
            local current=read(c)
            if not finite(current) then return true end
            local low=c.kind=='testSwitch' and -1 or 0
            local high=c.kind=='testSwitch' and 0 or 1
            value=current>(low+high)/2 and low or high
        elseif a.operation=='step' then
            local current=read(c)
            if not finite(current) then return true end
            value=clamp(current+(c.step or .05)*a.value,0,1)
        elseif a.operation=='dial' then
            local current=read(c)
            if not finite(current) then return true end
            local index=math.floor(current/c.step+.5)
            value=((index+a.value)%c.count)*c.step
        elseif a.operation=='select' then
            local current=read(c)
            if not finite(current) then return true end
            local nearest, distance=1,math.huge
            for i,v in ipairs(c.values) do
                if math.abs(current-v)<distance then nearest,distance=i,math.abs(current-v) end
            end
            local index=nearest+a.value
            index=c.cycle and ((index-1)%#c.values+1) or clamp(index,1,#c.values)
            value=c.values[index]
        end
        -- A hardware binding cannot bypass the model's physical jettison cover.
        if c.guard and value>0 then
            local cover=get_cockpit_draw_argument_value(c.guard)
            if not finite(cover) or cover<.99 then return true end
        end
        local target=devices[c.device]==devices.EFM_HELPER and helper or GetDevice(devices[c.device])
        target:performClickableAction(commands[c.command],value)
        -- As in the existing throttle/battery helper, clickable animation does
        -- not deliver EFM-only system inputs: send that native command once.
        if c.efm then dispatch_action(nil,commands[c.command],value) end
        return true
    end
end
