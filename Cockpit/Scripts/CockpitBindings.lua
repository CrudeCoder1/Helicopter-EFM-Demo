-- Shared keyboard/HOTAS catalogue. Slots and offsets are saved-profile IDs:
-- append new slots, never renumber/reuse them. No native/EFM command ID changes.
local M = {}
local function control(slot, command, device, argument, name, category, kind, options)
    local c = options or {}
    c.slot, c.command, c.device, c.argument = slot, command, device, argument
    c.name, c.category, c.kind = name, category, kind
    return c
end
M.controls = {
    control(1, 'batterySwitch', 'EFM_HELPER', 17, 'Power Selector', 'Electrical', 'selector',
        {values={-1,0,1}, labels={'EXT','OFF','BATT'}, efm=true}),
    control(2, 'generatorSwitch', 'EFM_HELPER', 18, 'Generator', 'Electrical', 'binary', {efm=true}),
    control(3, 'inverterSwitch', 'EFM_HELPER', 19, 'Inverter', 'Electrical', 'binary', {efm=true}),
    control(4, 'MasterRadioSw', 'EFM_HELPER', 21, 'Master Radio', 'Electrical', 'binary', {efm=true}),
    control(5, 'AuxHandle', 'FUEL_SYSTEM', 152, 'Aux Fuel Valve', 'Fuel', 'selector',
        {values={1,0,-1}, labels={'AFT','OFF','FWD'}}), -- Native arg152: +1 aft, -1 forward. Keep named binding IDs.
    control(6, 'FuelShutoffSw', 'FUEL_SYSTEM', 150, 'Fuel Shutoff Valve', 'Fuel', 'binary',
        {labels={'OPEN','CLOSED'}}),
    control(7, 'FQIbrtKnob', 'FUEL_SYSTEM', 31, 'Fuel Quantity Brightness', 'Fuel', 'knob'),
    control(8, 'FQIdayNhtSw', 'FUEL_SYSTEM', 34, 'Fuel Quantity Day/Night', 'Fuel', 'binary', {labels={'NIGHT','DAY'}}),
    control(9, 'FQIselectSw', 'FUEL_SYSTEM', 16, 'Fuel Quantity Selector', 'Fuel', 'selector',
        {values={0,.25,.5,.75}, labels={'MAIN','AFT','BIT','FTI'}, cycle=true}),
    -- The existing throttle Up/Down/axis and cutoff/brake toggles remain intact.
    control(10, 'throttle', 'EFM_HELPER', 154, 'Throttle', 'Systems', 'existing'),
    control(11, 'throttleIdleCutoff', 'EFM_HELPER', 155, 'Throttle Idle Stop', 'Systems', 'binary',
        {labels={'LOCKED (idle)','RELEASED (cutoff)'}, legacyToggle='ThrottleCutoff', efm=true}),
    control(12, 'rotorBrake', 'EFM_HELPER', 151, 'AH6L_Rotor Brake', 'Systems', 'binary', {legacyToggle='RotorBrakeToggle', efm=true}),
    control(13, 'AMSPwrSw', 'WEAPON_SYSTEM', 59, 'AMS Power', 'Weapons Panel', 'binary'),
    control(14, 'MasterArm', 'WEAPON_SYSTEM', 61, 'Master Arm', 'Weapons Panel', 'binary',
        {labels={'SAFE','ARM'}, legacyToggle='MasterArmToggle'}),
    control(15, 'RippleSw', 'WEAPON_SYSTEM', 66, 'Rocket/Missile Release Mode', 'Weapons Panel', 'binary', {labels={'SINGLE','RIPPLE'}}),
    control(16, 'PairSw', 'WEAPON_SYSTEM', 65, 'Rocket/Missile Quantity', 'Weapons Panel', 'binary', {labels={'PAIR','SINGLE'}}),
    control(17, 'JettSw', 'WEAPON_SYSTEM', 68, 'Pylon Jettison', 'Weapons Panel', 'binary',
        {labels={'SAFE','JETTISON (cover OPEN)'}, guard=67}),
    control(18, 'JettSwCover', 'WEAPON_SYSTEM', 67, 'Pylon Jettison Cover', 'Weapons Panel', 'binary', {labels={'CLOSED','OPEN'}}),
    control(19, 'RocketSelector', 'WEAPON_SYSTEM', 63, 'Rocket/Missile Side', 'Weapons Panel', 'selector',
        {values={-1,0,1}, labels={'LEFT','BOTH','RIGHT'}}),
    control(20, 'AMSbuttonBrght', 'WEAPON_SYSTEM', 60, 'AMS Button Brightness', 'Weapons Panel', 'knob'),
    control(21, 'LftGunPwr', 'WEAPON_SYSTEM', 113, 'Left Station Power', 'Weapons Panel', 'binary', {labels={'OFF','PWR'}}),
    control(22, 'LftGunArm', 'WEAPON_SYSTEM', 114, 'Left Station Arm', 'Weapons Panel', 'binary', {labels={'OFF','ARM'}}),
    control(23, 'LftGunMode', 'WEAPON_SYSTEM', 115, 'Left Gun Mode', 'Weapons Panel', 'binary', {labels={'CLEAR','NORM'}}),
    control(24, 'RhtGunPwr', 'WEAPON_SYSTEM', 116, 'Right Station Power', 'Weapons Panel', 'binary', {labels={'OFF','PWR'}}),
    control(25, 'RhtGunArm', 'WEAPON_SYSTEM', 117, 'Right Station Arm', 'Weapons Panel', 'binary', {labels={'OFF','ARM'}}),
    control(26, 'RhtGunMode', 'WEAPON_SYSTEM', 118, 'Right Gun Mode', 'Weapons Panel', 'binary', {labels={'CLEAR','NORM'}}),
    control(27, 'RocketFireButton', 'WEAPON_SYSTEM', 170, 'Rocket/Missile Fire', 'Weapons', 'existing'),
    control(28, 'GunTrigger', 'WEAPON_SYSTEM', 171, 'Gun Trigger', 'Weapons', 'existing'),
    control(29, 'RWRpower', 'RWR', 144, 'RWR Power', 'RWR', 'binary'),
    control(30, 'RWRBrightness', 'RWR', 47, 'RWR Display Brightness', 'RWR', 'knob'),
    control(31, 'PositionLights', 'LIGHTING', 23, 'Position Lights', 'Lighting Panel', 'selector',
        {values={-1,0,1}, labels={'NORM','OFF','POS CVRT'}}),
    control(32, 'P_LandingLightSw', 'LIGHTING', 159, 'Pilot Landing Light', 'Lighting Panel', 'binary', {legacyToggle='LandingLight'}),
    control(33, 'CP_LandingLightSw', 'LIGHTING', 165, 'Copilot Landing Light', 'Lighting Panel', 'binary'),
    control(34, 'LightKillSw', 'LIGHTING', 167, 'Lighting Kill Button', 'Lighting Panel', 'hold'),
    control(35, 'RadioLightKnob', 'LIGHTING', 28, 'Radio Backlighting', 'Lighting Panel', 'knob'),
    control(36, 'PanelLightKnob', 'LIGHTING', 29, 'Post Lights', 'Lighting Panel', 'knob'),
    control(37, 'AMSBacklightKnob', 'LIGHTING', 33, 'AMS Backlighting', 'Lighting Panel', 'knob'),
    control(38, 'CautionTest', 'LIGHTING', 69, 'Caution Lights Test', 'Lighting Panel', 'hold', {efm=true}),
    -- AltimeterSet consumes a relative delta; LO/HI consume absolute draw args.
    control(39, 'AltimeterSet', 'AVIONICS', 45, 'Altimeter Pressure Setting', 'Instruments', 'delta', {step=.1}),
    control(40, 'LOset', 'AVIONICS', 43, 'Radar Altitude LO Flag Setting', 'Instruments', 'knob', {step=.01}),
    control(41, 'HIset', 'AVIONICS', 44, 'Radar Altitude HI Flag Setting', 'Instruments', 'knob', {step=.01}),
    control(42, 'DHItest', 'AVIONICS', 37, 'DHI Digit Test', 'Instruments', 'hold'),
    control(43, 'DHIbrightness', 'AVIONICS', 30, 'DHI Brightness', 'Instruments', 'knob'),
    control(44, 'RadAltBrightness', 'AVIONICS', 32, 'Radar Altitude Brightness', 'Instruments', 'knob'),
    control(45, 'AttIndPwrSw', 'AVIONICS', 20, 'Attitude Indicator Power', 'Instruments', 'binary'),
    control(46, 'M880Select', 'DIGITAL_CLOCK', 50, 'Clock Select', 'Clock', 'hold'),
    control(47, 'M880Control', 'DIGITAL_CLOCK', 49, 'Clock Control', 'Clock', 'hold'),
    control(48, 'M880Brightness', 'DIGITAL_CLOCK', 48, 'Clock Brightness', 'Clock', 'knob'),
    control(49, 'P_CLKreset', 'DIGITAL_CLOCK', 157, 'Pilot Clock Reset', 'Clock', 'hold'),
    control(50, 'CP_CLKreset', 'DIGITAL_CLOCK', 163, 'Copilot Clock Reset', 'Clock', 'hold'),
    control(51, 'VIDSdigitSw', 'VIDS', 26, 'VIDS Digit Switch', 'VIDS', 'testSwitch', {labels={'OFF','NORM'}}),
    control(52, 'VIDSbrtKnob', 'VIDS', 27, 'VIDS Brightness', 'VIDS', 'knob'),
    control(53, 'ARC186_mode', 'RADIO_1', 90, 'ARC-186 Power', 'Radio ARC-186', 'binary', {labels={'OFF','TR'}}),
    control(54, 'ARC186_FreqMode', 'RADIO_1', 87, 'ARC-186 Frequency Mode', 'Radio ARC-186', 'selector',
        {values={0,1/3,2/3,1}, labels={'PRE','MAN','EMER AM','EMER FM'}}),
    control(55, 'ARC186_10MHz', 'RADIO_1', 91, 'ARC-186 10 MHz', 'Radio ARC-186', 'dial', {count=13, step=1/13}),
    control(56, 'ARC186_1MHz', 'RADIO_1', 92, 'ARC-186 1 MHz', 'Radio ARC-186', 'dial', {count=10, step=.1}),
    control(57, 'ARC186_tenthMHz', 'RADIO_1', 93, 'ARC-186 0.1 MHz', 'Radio ARC-186', 'dial', {count=10, step=.1}),
    control(58, 'ARC186_quartMHz', 'RADIO_1', 94, 'ARC-186 0.025 MHz', 'Radio ARC-186', 'dial', {count=4, step=.25}),
    control(59, 'ARC186_chan', 'RADIO_1', 89, 'ARC-186 Preset Channel', 'Radio ARC-186', 'dial', {count=20, step=.05}),
    control(60, 'ARC186_vol', 'RADIO_1', 85, 'ARC-186 Volume', 'Radio ARC-186', 'knob'),
    control(61, 'ARC186_SquelchToneSw', 'RADIO_1', 86, 'ARC-186 Squelch/Tone', 'Radio ARC-186', 'testSwitch',
        {labels={'SQ DIS','NORM'}, testLabel='TONE'}),
    control(62, 'ARC182_squelch', 'RADIO_2', 105, 'ARC-182 Squelch', 'Radio ARC-182', 'binary', {labels={'OFF','SQUELCH'}}),
    control(63, 'ARC182_freqTens', 'RADIO_2', 104, 'ARC-182 Frequency Tens', 'Radio ARC-182', 'spring'),
    control(64, 'ARC182_freqOnes', 'RADIO_2', 103, 'ARC-182 Frequency Ones', 'Radio ARC-182', 'spring'),
    control(65, 'ARC182_freqTenths', 'RADIO_2', 102, 'ARC-182 Frequency Tenths', 'Radio ARC-182', 'spring'),
    control(66, 'ARC182_freqHundredths', 'RADIO_2', 101, 'ARC-182 Frequency Hundredths', 'Radio ARC-182', 'spring'),
    control(67, 'ARC182_AMFM', 'RADIO_2', 100, 'ARC-182 Modulation', 'Radio ARC-182', 'binary', {labels={'FM','AM'}}),
    control(68, 'ARC182_vol', 'RADIO_2', 95, 'ARC-182 Volume', 'Radio ARC-182', 'knob'),
    control(69, 'ARC182_mode', 'RADIO_2', 98, 'ARC-182 Mode', 'Radio ARC-182', 'selector',
        {values={0,.25,.5,.75,1}, labels={'OFF','T+R','T+R&G','DF','TEST'}}),
    control(70, 'ARC182_brightness', 'RADIO_2', 99, 'ARC-182 Display Brightness', 'Radio ARC-182', 'knob'),
    control(71, 'ARC182_FreqSelType', 'RADIO_2', 96, 'ARC-182 Frequency Mode', 'Radio ARC-182', 'selector',
        {values={.2,.4,.6,.8}, labels={'MAN','GUARD','PRE','READ'}}),
    control(72, 'ARC182_ChannelSel', 'RADIO_2', 97, 'ARC-182 Preset Channel', 'Radio ARC-182', 'dial', {count=30, step=1/30}),
    control(73, 'P_ICS_MastVol', 'P_INTERCOM_PANEL', 128, 'Pilot ICS Master Volume', 'Intercom', 'knob'),
    control(74, 'P_ICS_MON1', 'P_INTERCOM_PANEL', 129, 'Pilot Monitor 1 Volume (ARC-186)', 'Intercom', 'knob'),
    control(75, 'P_ICS_MON2', 'P_INTERCOM_PANEL', 130, 'Pilot Monitor 2 Volume (ARC-182)', 'Intercom', 'knob'),
    -- Pilot MON 3 is the DCS-adapted Stinger audio dial; retain its saved IDs.
    control(76, 'P_ICS_MON3', 'P_INTERCOM_PANEL', 131, 'Pilot Monitor 3 Volume (ARC-210)', 'Intercom Panel', 'knob'),
    control(77, 'P_ICS_Mode', 'P_INTERCOM_PANEL', 125, 'Pilot ICS Mode', 'Intercom', 'selector',
        {values={0,1/7,2/7,3/7,4/7,5/7,6/7,1}, labels={'PVT','ICS','1','2','3','4','5','RMT'}}),
    control(78, 'ArgusDEPbutton', 'ARGUS7000', 42, 'ARGUS Departure', 'ARGUS', 'hold'),
    control(79, 'ArgusENRbutton', 'ARGUS7000', 41, 'ARGUS Enroute', 'ARGUS', 'hold'),
    control(80, 'ArgusARRbutton', 'ARGUS7000', 40, 'ARGUS Arrival', 'ARGUS', 'hold'),
    control(81, 'ArgusBrightness', 'ARGUS7000', 38, 'ARGUS Brightness', 'ARGUS', 'knob'),
    control(82, 'TNL_PWR', 'TNL3100', 73, 'Trimble Power', 'Trimble', 'binary'),
    control(83, 'TACAN10s', 'TACAN', 121, 'TACAN Channel Tens', 'TACAN', 'dial', {count=20, step=.05}),
    control(84, 'TACAN1s', 'TACAN', 122, 'TACAN Channel Ones', 'TACAN', 'dial', {count=10, step=.1}),
    control(85, 'TACANPwrVol', 'TACAN', 123, 'TACAN Power/Volume', 'TACAN', 'knob'),
    -- Append only. AUX now has real menu/chord behaviour; no default shortcut.
    control(86, 'ArgusAUXbutton', 'ARGUS7000', 39, 'ARGUS Auxiliary', 'ARGUS', 'hold'),
    -- Append-only receiver controls. Same native IDs/arguments; no default keys.
    control(87, 'TNL_OutKnob', 'TNL3100', 74, 'Trimble Outer Selector', 'Trimble', 'dial', {count=20,step=.05}),
    control(88, 'TNL_InnKnob', 'TNL3100', 75, 'Trimble Inner Selector', 'Trimble', 'dial', {count=20,step=.05}),
    control(89, 'TNL_ENT', 'TNL3100', 76, 'Trimble Enter', 'Trimble', 'hold'),
    control(90, 'TNL_NAV', 'TNL3100', 77, 'Trimble Navigation', 'Trimble', 'hold'),
    control(91, 'TNL_WPT', 'TNL3100', 78, 'Trimble Waypoints', 'Trimble', 'hold'),
    control(92, 'TNL_APT', 'TNL3100', 79, 'Trimble Nearest APT/VOR', 'Trimble', 'hold'),
    control(93, 'TNL_DCT', 'TNL3100', 80, 'Trimble Direct-To', 'Trimble', 'hold'),
    control(94, 'TNL_FPL', 'TNL3100', 81, 'Trimble Flight Plans', 'Trimble', 'hold'),
    control(95, 'TNL_CALC', 'TNL3100', 82, 'Trimble Save Position / Calc Status', 'Trimble', 'hold'),
    control(96, 'TNL_AUX', 'TNL3100', 83, 'Trimble Setup / Status', 'Trimble', 'hold'),
    control(97, 'TNL_MSG', 'TNL3100', 84, 'Trimble Messages', 'Trimble', 'hold'),
    control(98, 'ARC210_volume', 'RADIO_3', 106, 'ARC-210 Volume', 'Radio ARC-210', 'knob'),
    -- Physical detents are sorted; explicit named binding slots retain their old IDs.
    control(99, 'ARC210_function', 'RADIO_3', 107, 'ARC-210 Function', 'Radio ARC-210', 'selector', {values={1/6,2/6,3/6,4/6,5/6,1},labels={'OFF','TEST','TR+G','TR','ADF','CHNG PRST'},bindingSlots={1,6,2,3,4,5}}),
    control(100, 'ARC210_freqMode', 'RADIO_3', 110, 'ARC-210 Frequency Mode', 'Radio ARC-210', 'selector', {values={0,1/6,2/6,3/6,4/6,5/6,1},labels={'AJ/M (unsupported)','AJ (unsupported)','MAR','PRST','MAN','243','121'}}),
    control(101, 'ARC210_tune', 'RADIO_3', 111, 'ARC-210 Channel/Frequency', 'Radio ARC-210', 'dial', {count=20,step=.05}),
    control(102, 'ARC210_cursor', 'RADIO_3', 109, 'ARC-210 Cursor', 'Radio ARC-210', 'hold'),
    control(103, 'ARC210_page', 'RADIO_3', 108, 'ARC-210 Display Page', 'Radio ARC-210', 'hold'),
    control(104, 'ARC210_load', 'RADIO_3', 112, 'ARC-210 Load', 'Radio ARC-210', 'hold'),
    control(105, 'P_N2GovTrim', 'EFM_HELPER', 158, 'Pilot N2 Governor', 'Systems', 'spring', {efm=true, combineHolds=true}),
    control(106, 'CP_N2GovTrim', 'EFM_HELPER', 164, 'Copilot N2 Governor', 'Systems', 'spring', {efm=true, combineHolds=true}),
    control(107, 'FuelPumpSw', 'FUEL_SYSTEM', 12, 'Start Fuel Pump', 'Fuel', 'binary', {labels={'OFF','ON'}}),
}

-- Clickable animation alone is not an implemented system. Keep these visible
-- in the audit, not in the binding list as falsely functional actions.
M.excluded = {
    ADIadjust='ADI adjustment: animated, but no instrument consumer in this build.',
    PitotHeatSw='Explicitly marked No function in clickabledata.lua.',
    AuxPowerSw='Explicitly marked No function in clickabledata.lua.',
    AntiIceSw='Explicitly marked No function in clickabledata.lua.',
    ScavAirSw='Explicitly marked No function in clickabledata.lua.',
}

function M.actions()
    local actions = {}
    local function add(c, offset, suffix, operation, value, release, axis)
        actions[#actions+1] = {id=11000+c.slot*16+offset, control=c,
            name=c.name..' - '..suffix, operation=operation, value=value, release=release, axis=axis}
    end
    for _,c in ipairs(M.controls) do
        if c.kind=='binary' or c.kind=='testSwitch' then
            local low = c.kind=='testSwitch' and -1 or 0
            local high = c.kind=='testSwitch' and 0 or 1
            local labels = c.labels or {'OFF','ON'}
            -- Legacy toggles already have saved-profile IDs and listeners.
            -- Their profile rows use the same panel/name convention; never add
            -- a second synthetic-ID alias for the same toggle.
            if not c.legacyToggle then add(c,0,'Toggle','toggle') end
            add(c,1,labels[1],'set',low)
            add(c,2,labels[2],'set',high)
            if c.kind=='testSwitch' then
                add(c,3,(c.testLabel or 'TEST')..' (hold)','hold',1,0)
                add(c,4,labels[2]..' / '..labels[1]..' (2-position switch)','hold',high,low)
            else
                add(c,3,labels[2]..' / '..labels[1]..' (2-position switch)','hold',high,low)
            end
        elseif c.kind=='selector' then
            add(c,0,'Previous Position','select',-1)
            add(c,1,'Next Position','select',1)
            for i,value in ipairs(c.values) do add(c,2+(c.bindingSlots and c.bindingSlots[i]or i),c.labels[i],'set',value) end
        elseif c.kind=='knob' then
            add(c,0,'Decrease','step',-1)
            add(c,1,'Increase','step',1)
            add(c,2,'Axis','axis',nil,nil,true)
        elseif c.kind=='dial' then
            add(c,0,'Decrease','dial',-1)
            add(c,1,'Increase','dial',1)
        elseif c.kind=='delta' then
            add(c,0,'Decrease','delta',-c.step)
            add(c,1,'Increase','delta',c.step)
        elseif c.kind=='spring' then
            add(c,0,'Decrease (hold)','hold',-1,0)
            add(c,1,'Increase (hold)','hold',1,0)
        elseif c.kind=='hold' then
            add(c,0,'Press / Release','hold',1,0)
        else
            assert(c.kind=='existing','Unknown cockpit control kind')
        end
    end
    return actions
end

function M.profile(translate)
    local keys, axes = {}, {}
    for _,a in ipairs(M.actions()) do
        local row = {name=translate(a.name), category=translate(a.control.category)}
        if a.axis then
            row.action=a.id
            axes[#axes+1]=row
        else
            row.down, row.value_down=a.id,1
            if a.release~=nil then row.up, row.value_up=a.id,0 end
            keys[#keys+1]=row
        end
    end
    return keys, axes
end
return M
