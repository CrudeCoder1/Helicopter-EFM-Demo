-- Generated self-contained MFD input catalogue; no sandbox path dependency.
local mfdBezel=(function()
-- Keyboard/HOTAS entry to the same schema/control path used by the child bridge.
-- Root NAV owns these listeners; device 1 would address the aircraft helper,
-- NOT either MFD's child context. No default keys or direct service calls.
local M={}
function M.profile(translate,layout)
    local rows={}
    for side,name in ipairs({'Pilot','Copilot'})do
        for i,control in ipairs(layout.controls)do
            local directions=control.kind=='button'and{1}or{1,-1}
            for _,direction in ipairs(directions)do
                local suffix=control.kind=='button'and''or(direction==1 and' - Increase'or' - Decrease')
                local command=layout.raw_bases[side]+i
                if direction==-1 then command=3913+(side-1)*5+i-17 end
                rows[#rows+1]={down=command,up=command,cockpit_device_id=23,
                    value_down=1,value_up=0,
                    name=translate(name..' MFD - '..control.key..suffix),
                    category=translate(name..' MFD Bezel')}
            end
        end
    end
    return rows
end
return M

end)()
local mfdLayout={["raw_bases"]={3870,3891},["controls"]={{["key"]="L1",["kind"]="button"},{["key"]="L2",["kind"]="button"},{["key"]="L3",["kind"]="button"},{["key"]="L4",["kind"]="button"},{["key"]="L5",["kind"]="button"},{["key"]="L6",["kind"]="button"},{["key"]="R1",["kind"]="button"},{["key"]="R2",["kind"]="button"},{["key"]="R3",["kind"]="button"},{["key"]="R4",["kind"]="button"},{["key"]="R5",["kind"]="button"},{["key"]="R6",["kind"]="button"},{["key"]="B1",["kind"]="button"},{["key"]="B2",["kind"]="button"},{["key"]="B3",["kind"]="button"},{["key"]="B4",["kind"]="button"},{["key"]="MODE",["kind"]="selector"},{["key"]="SYM",["kind"]="rotary"},{["key"]="BRT",["kind"]="rotary"},{["key"]="PNL",["kind"]="rotary"},{["key"]="CONT",["kind"]="rotary"}}}
-- One native-device control list shared by keyboard and HOTAS profiles.
-- Existing command IDs and saved-profile catalogue slots are not renumbered.
local M={}
function M.profile(translate,keyboard)
    local rows={}
    local function add(command,key,name,hold)
        local row={down=command,cockpit_device_id=20,value_down=1,
            name=translate(name),category=translate('TGP Camera')}
        if hold then row.up=command;row.value_up=0 end
        if keyboard~=false then row.combos={{key=key,reformers={'LCtrl','LAlt'}}}end
        rows[#rows+1]=row
    end
    add(3963,'F12','Pilot MFD - Power On/Off')
    add(3951,'F9','TGP Camera - Zoom In (Hold)',true)
    add(3952,'F10','TGP Camera - Zoom Out (Hold)',true)
    add(3953,'F11','TGP Camera - Zoom Reset')
    add(3955,'Left','TGP Camera - Slew Left',true)
    add(3956,'Right','TGP Camera - Slew Right',true)
    add(3957,'Up','TGP Camera - Slew Up',true)
    add(3958,'Down','TGP Camera - Slew Down',true)
    add(3959,'Home','TGP Camera - Cage / Untarget')
    add(3960,'F7','TGP Laser 1688 - Toggle On/Off')
    add(3961,'F6','TGP Ground Point - Target / Untarget')
    add(3962,'F5','TGP Ground Point - Untarget')
    add(3966,'PageDown','TGP Video - Brightness Decrease')
    add(3967,'PageUp','TGP Video - Brightness Increase')
    -- Never use Insert (even with modifiers): reserved for the user's OptiScaler.
    add(3968,'-','TGP Video - Contrast Decrease')
    add(3969,'=','TGP Video - Contrast Increase')
    add(3970,'End','TGP Video - Brightness / Contrast Reset')
    add(3971,'F8','TGP Video - EO / MWIR / MWIR Inverted')
    -- New head/page controls are intentionally unbound; saved personal keys stay intact.
    for _,row in ipairs({{3972,'Copilot MFD - Power On/Off'},{3973,'Pilot MFD - TGP Page'},
        {3974,'Pilot MFD - MAP Page'},{3975,'Copilot MFD - TGP Page'},{3976,'Copilot MFD - MAP Page'}})do
        rows[#rows+1]={down=row[1],cockpit_device_id=20,value_down=1,name=translate(row[2]),category=translate('MFD Pages')}
    end
    for _,row in ipairs({{3977,'Pilot MFD - FLT Page'},{3978,'Copilot MFD - FLT Page'}})do
        rows[#rows+1]={down=row[1],cockpit_device_id=20,value_down=1,name=translate(row[2]),category=translate('MFD Pages')}
    end
    -- Independent mechanical mounts; no default keys or saved-slot renumbering.
    for _,row in ipairs({{3981,'Pilot MFD - Fold / Unfold'},{3982,'Copilot MFD - Fold / Unfold'}})do
        rows[#rows+1]={down=row[1],up=row[1],cockpit_device_id=20,value_down=1,value_up=0,
            name=translate(row[2]),category=translate('MFD Mounts')}
    end
    -- Dedicated MARK actions, not context-sensitive L4 bezel presses. The
    -- existing NAV-owned store service performs all target validity checks.
    -- Intentionally unassigned for both keyboard and HOTAS; preserve old rows.
    for _,row in ipairs({{3979,'TGP MARK - Store Target (Pilot MFD)'},{3980,'TGP MARK - Store Target (Copilot MFD)'}})do
        rows[#rows+1]={down=row[1],up=row[1],cockpit_device_id=23,value_down=1,value_up=0,
            name=translate(row[2]),category=translate('TGP Camera')}
    end
    for _,row in ipairs(mfdBezel.profile(translate,mfdLayout))do rows[#rows+1]=row end
    return rows
end
function M.axes(translate)
    return {
        {action=3964,cockpit_device_id=20,name=translate('TGP Camera - Slew Horizontal'),category=translate('TGP Camera')},
        {action=3965,cockpit_device_id=20,name=translate('TGP Camera - Slew Vertical'),category=translate('TGP Camera')},
    }
end
return M
