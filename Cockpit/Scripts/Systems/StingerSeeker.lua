-- Generic avSimpleWeaponSystem IR interface, not a replacement missile seeker.
-- Only one native seeker readout is exposed; never pretend it is a per-rack lock.
local StingerSeeker = {}
local stingerStores = {OH58D_FIM_92_L=true, OH58D_FIM_92_R=true}
local leftStation, rightStation = 0, 5
local neutralStation = 2 -- existing Aux station: only fuel tanks, never an IR store

function StingerSeeker.isStore(info)
    local weapon = info and info.weapon or {}
    return info ~= nil and stingerStores[info.CLSID] == true
        and weapon.level2 == wsType_Missile and weapon.level3 == wsType_AA_Missile
end

local function loaded(info)
    return StingerSeeker.isStore(info) and type(info.count) == "number"
        and info.count > 0 and info.count < math.huge
end

function StingerSeeker.new(dev, updateStep)
    local self = {station=nil, count=nil, tone=nil, diagnosticElapsed=1, diagnosticLines=0}
    local nativeLock = get_param_handle("WS_IR_MISSILE_LOCK") -- read-only DCS result
    local targetAz = get_param_handle("WS_IR_MISSILE_TARGET_AZIMUTH")
    local targetEl = get_param_handle("WS_IR_MISSILE_TARGET_ELEVATION")
    local desiredAz = get_param_handle("WS_IR_MISSILE_SEEKER_DESIRED_AZIMUTH")
    local desiredEl = get_param_handle("WS_IR_MISSILE_SEEKER_DESIRED_ELEVATION")
    local active = get_param_handle("AH6L_STINGER_SEEKER_ACTIVE")
    local station = get_param_handle("AH6L_STINGER_SEEKER_STATION")
    local lock = get_param_handle("AH6L_STINGER_LOCK")
    -- Independent of radio MON 3. Seeker availability/weapon ARM owns tone mute.
    local toneVolume = 0.9

    function self:diagnose(left, right, leftEnabled, rightEnabled, selected, changed, rawLock, locked)
        -- Temporary acquisition-trial telemetry: at most one line/second,
        -- 120 lines per device lifetime. Never touch the flight-model CSV.
        self.diagnosticElapsed = math.min(1, self.diagnosticElapsed + updateStep)
        if self.diagnosticLines >= 120 or self.diagnosticElapsed < 1 then return end
        local function relevant(info)
            return info and (stingerStores[info.CLSID]
                or (info.weapon or {}).level3 == wsType_AA_Missile)
        end
        if not (relevant(left) or relevant(right) or self.station ~= nil) then return end
        -- One initial inventory sample is enough while disarmed; reserve the
        -- remaining budget for the armed test instead of cockpit preparation.
        if not (leftEnabled or rightEnabled or self.station ~= nil or self.diagnosticLines == 0) then return end
        if not (log and log.write) then return end
        local function store(info)
            local weapon = info and info.weapon or {}
            return string.format("%s count=%s type=%s/%s/%s/%s",
                tostring(info and info.CLSID), tostring(info and info.count),
                tostring(weapon.level1), tostring(weapon.level2),
                tostring(weapon.level3), tostring(weapon.level4))
        end
        self.diagnosticElapsed = 0
        self.diagnosticLines = self.diagnosticLines + 1
        log.write("AH6L_STINGER", log.INFO, string.format(
            "sample=%d/120 selection_policy=on_change enabled_L=%s enabled_R=%s requested_native=%s changed=%s raw_lock=%s cue=%s target_rad=%s/%s desired_rad=%s/%s L=[%s] R=[%s]",
            self.diagnosticLines, tostring(leftEnabled), tostring(rightEnabled),
            tostring(selected or neutralStation), tostring(changed), tostring(rawLock),
            tostring(locked), tostring(targetAz:get()), tostring(targetEl:get()),
            tostring(desiredAz:get()), tostring(desiredEl:get()), store(left), store(right)))
    end

    function self:setTone(tone)
        local volume = toneVolume
        if type(volume) ~= "number" or volume ~= volume or math.abs(volume) == math.huge then volume = 0.9 end
        volume = math.max(0, math.min(1, volume))
        -- Update gain even when search/lock state is unchanged. Never reselect
        -- the missile or invalidate its lock just to adjust or mute its audio.
        if self.searchSound and self.soundVolume ~= volume then
            self.searchSound:update(nil, volume, 0.0)
            self.lockSound:update(nil, volume, 0.0)
            self.soundVolume = volume
        end
        if volume == 0 then tone = "off" end -- stop both loops, not just low gain
        if self.tone == tone then return end
        if self.searchSound then self.searchSound:stop() end
        if self.lockSound then self.lockSound:stop() end
        if tone == "search" and self.searchSound then self.searchSound:play_continue() end
        if tone == "lock" and self.lockSound then self.lockSound:play_continue() end
        self.tone = tone
    end

    function self:reset()
        -- Use a real, inert station instead of an undocumented -1 index.
        dev:select_station(neutralStation)
        self.station, self.count = nil, nil
        self:setTone("off")
        active:set(0); station:set(0); lock:set(0)
    end

    function self:ensureSounds()
        if self.soundHost then return end
        self.soundHost = create_sound_host("AH6L_STINGER", "HEADPHONES", 0, 0, 0)
        self.searchSound = self.soundHost:create_sound("Aircrafts/Cockpits/AIM9")
        self.lockSound = self.soundHost:create_sound("Aircrafts/Cockpits/SidewinderHigh")
    end

    function self:initialize()
        self:reset()
    end

    function self:invalidateAfterLaunch()
        -- Invalidate our cue now, but do not change native selection inside
        -- the launch impulse. Resolve remaining inventory on the next update.
        self.count = nil
        self:setTone("off")
        active:set(0); station:set(0); lock:set(0)
    end

    function self:update(leftEnabled, rightEnabled, preferLeft)
        local left = dev:get_station_info(leftStation)
        local right = dev:get_station_info(rightStation)
        local haveLeft = leftEnabled and loaded(left)
        local haveRight = rightEnabled and loaded(right)
        local selected, info
        if haveLeft and (preferLeft or not haveRight) then
            selected, info = leftStation, left
        elseif haveRight then
            selected, info = rightStation, right
        end
        if not selected then
            self:diagnose(left, right, leftEnabled, rightEnabled, nil, false, nativeLock:get(), false)
            if self.station ~= nil then self:reset() else self:setTone("off") end
            return
        end

        local changed = self.station ~= selected or self.count ~= info.count
        -- Pilot-accepted after A/B testing: change-only selection gave better
        -- reported lock retention while applying lead than per-update refresh.
        if changed then
            dev:select_station(selected)
            self.station, self.count = selected, info.count
        end
        self:ensureSounds() -- no new tone assets are opened on ordinary gun/rocket loads
        -- Desired aim stays straight ahead; native tracking is left to DCS.
        desiredAz:set(0); desiredEl:set(0)
        -- Do not attribute an old station's lock to a newly selected missile.
        local rawLock = nativeLock:get()
        local locked = not changed and rawLock > 0 and rawLock < math.huge
        active:set(1); station:set(selected + 1); lock:set(locked and 1 or 0)
        self:setTone(locked and "lock" or "search")
        self:diagnose(left, right, leftEnabled, rightEnabled, selected, changed, rawLock, locked)
    end
    return self
end

return StingerSeeker
