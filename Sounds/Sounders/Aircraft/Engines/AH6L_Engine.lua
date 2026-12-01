dofile("AH6L_SoundTools.lua")

-- World sound layers: edit gain/pitch here to tune each contribution.
-- Gains include the former master, engine boost and fixed per-layer factors,
-- preserving the existing mix. Runtime RPM/airspeed/cue envelopes still apply;
-- SDEF gains and DCS listener settings are separate and unchanged.
local SOUND_LAYERS = {
    rotor         = {gain = 0.0,    pitch = 1.0}, -- Disabled synthesized rotor.
    thump         = {gain = 1.5,    pitch = 1.0}, -- Original Rotor.wav.
    engine_l      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InL.
    engine_r      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InR.
    turbine_l     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117L.
    turbine_r     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117R.
    start         = {gain = 4.0,    pitch = 1.0},
    slap          = {gain = 15.0,   pitch = 1.0},
    wash          = {gain = 20.0,   pitch = 1.0},
    whistle       = {gain = 0.1,    pitch = 1.15},
    cyclic_buffet = {gain = 5.0,    pitch = 5.0},
    regime_buffet = {gain = 5.1,    pitch = 5.0},
}
-- Startup pitch envelope before its layer multiplier (not volume controls).
local START_PITCH_BASE = 0.5
local START_PITCH_RPM_MULT = 0.5
-- Presentation-only phase detection from normalized gas-producer RPM. The
-- engine model becomes self-sustaining at 58% N1 (Systems/Engine.h), not 75%.
local START_RUNNING_RPM = 0.58
local START_FADE_RPM = 0.45
local START_STOPPED_RPM = 0.01

-- Audio carrier reserved in the FM thrust outputs; not physical thrust.
-- Wire format shared with Systems/BuffetAudio.h. No cockpit API dependency.
local BUFFET_LEVEL_COUNT=1024
local BUFFET_PAYLOAD_COUNT=BUFFET_LEVEL_COUNT*BUFFET_LEVEL_COUNT
local BUFFET_CARRIER_TAG=5
local BUFFET_CARRIER_SCALE=8*BUFFET_PAYLOAD_COUNT
local function decodeBuffetCarrier(value)
    local minimum=BUFFET_CARRIER_TAG*BUFFET_PAYLOAD_COUNT/BUFFET_CARRIER_SCALE
    local maximum=(BUFFET_CARRIER_TAG+1)*BUFFET_PAYLOAD_COUNT/BUFFET_CARRIER_SCALE
    if type(value)~='number' or value~=value or value<minimum or value>=maximum then return 0,0,false end
    local word=math.floor(value*BUFFET_CARRIER_SCALE+.5)
    if math.floor(word/BUFFET_PAYLOAD_COUNT)~=BUFFET_CARRIER_TAG then return 0,0,false end
    word=word-BUFFET_CARRIER_TAG*BUFFET_PAYLOAD_COUNT
    return (word%BUFFET_LEVEL_COUNT)/(BUFFET_LEVEL_COUNT-1),math.floor(word/BUFFET_LEVEL_COUNT)/(BUFFET_LEVEL_COUNT-1),true
end

engine = {number = 0, EXT_ROTOR_IN_CPT = 0.9}

function engine:new()
    local o = {exterior = {}, cockpit = {}}
    setmetatable(o, self)
    self.__index = self
    return o
end

function engine:initNames()
    self.rotor_name = "AH6L_RotorExt"
    self.rotor_cpt_name = "AH6L_RotorInt"
    self.thump_name = "AH6L_RotorThumpExt"
    self.thump_cpt_name = "AH6L_RotorThumpInt"
    self.slap_cpt_name = "AH6L_RotorSlapInt"
    self.wash_cpt_name = "AH6L_BladeWashInt"
    self.whistle_cpt_name = "AH6L_RotorWhistleInt"
    self.engine_name = "AH6L_EngineTV3117L"
    self.engine_r_name = "AH6L_EngineTV3117R"
    self.start_name = "AH6L_EngineTV3117Start"
end

function engine:initCptNames()
    self.engine_l_cpt_name = "AH6L_EngineTV3117InL"
    self.engine_r_cpt_name = "AH6L_EngineTV3117InR"
end

function engine:init(number, host)
    self.number = number
    self.startPhase = 'waiting'
    self.startPreviousCore = nil
    self:initNames()
    self:initCptNames()
    self:createSounds(host)
end

function engine:createSounds(host)
    self.exterior.rotor = ED_AudioAPI.createSource(host, self.rotor_name)
    -- Retain the existing SDEFs and WAVs on the world host.
    self.exterior.thump = ED_AudioAPI.createSource(host, self.thump_cpt_name)
    self.exterior.engine_l = ED_AudioAPI.createSource(host, self.engine_l_cpt_name)
    self.exterior.engine_r = ED_AudioAPI.createSource(host, self.engine_r_cpt_name)
    self.exterior.slap = ED_AudioAPI.createSource(host, self.slap_cpt_name)
    self.exterior.wash = ED_AudioAPI.createSource(host, self.wash_cpt_name)
    self.exterior.whistle = ED_AudioAPI.createSource(host, self.whistle_cpt_name)
    self.exterior.cyclic_buffet = ED_AudioAPI.createSource(host, "AH6L_CyclicBuffet")
    self.exterior.regime_buffet = ED_AudioAPI.createSource(host, "AH6L_RegimeBuffet")
    self.exterior.turbine_l = ED_AudioAPI.createSource(host, self.engine_name)
    self.exterior.turbine_r = ED_AudioAPI.createSource(host, self.engine_r_name)
    self.exterior.start = ED_AudioAPI.createSource(host, self.start_name)
end

function engine:createSoundsCpt(hostCpt)
    -- Engine and continuous rotor layers use the world host; no duplicates.
end

function engine:destroySoundsCpt()
    for key, source in pairs(self.cockpit) do
        ED_AudioAPI.destroySource(source)
        self.cockpit[key] = nil
    end
end

function engine:DBGstop()
    for _, sources in ipairs({self.exterior, self.cockpit}) do
        for _, source in pairs(sources) do
            ED_AudioAPI.stopSource(source)
        end
    end
end

function engine:controlSound(source, pitch, gain)
    if source == nil then return end
    if gain < 0.01 then
        ED_AudioAPI.stopSource(source)
        return
    end
    ED_AudioAPI.setSourcePitch(source, math.max(0.05, pitch))
    ED_AudioAPI.setSourceGain(source, gain)
    if not ED_AudioAPI.isSourcePlaying(source) then
        ED_AudioAPI.playSourceLooped(source)
    end
end

function engine:controlBuffetSound(source, pitch, level, gain, enabled)
    if source == nil then return end
    local playing=ED_AudioAPI.isSourcePlaying(source)
    if not enabled or level<.005 then ED_AudioAPI.stopSource(source)
    elseif playing or level>.015 then
        ED_AudioAPI.setSourcePitch(source,pitch)
        ED_AudioAPI.setSourceGain(source,level*gain)
        if not playing then ED_AudioAPI.playSourceLooped(source) end
    end
end

function engine:startupGain(core)
    -- Missing/invalid samples must not masquerade as a stopped engine and
    -- rearm the startup sound. No torque/pressure or cockpit API is involved.
    if type(core)~='number' or core~=core or core<0 or core==math.huge then return 0 end
    local previous = self.startPreviousCore
    self.startPreviousCore = core
    if core >= START_RUNNING_RPM then
        self.startPhase = 'running'
    elseif core <= START_STOPPED_RPM then
        self.startPhase = 'ready'
    elseif self.startPhase~='running' and self.startPhase~='inhibited' then
        if previous and core < previous then
            -- Aborted starts / shutdown are not another spool-up. Wait for
            -- the core to stop before allowing a fresh start attempt.
            self.startPhase = 'inhibited'
        elseif previous and core > previous then
            self.startPhase = 'starting'
        end
    end
    if self.startPhase~='starting' then return 0 end
    local fade = math.min(1, math.max(0, (core - START_FADE_RPM) / (START_RUNNING_RPM - START_FADE_RPM)))
    return math.min(1, core / 0.25) * (1 - fade)
end

function engine:update(coreRPM, fanRPM, turbPower, thrust, flame, vTrue)
    local core = math.max(0, coreRPM or 0)
    local rotor = math.max(0, fanRPM or 0)
    -- The EFM exports N1 as core-related RPM and main-rotor speed as
    -- engine-related RPM. DCS's mapping to these sounder parameters is not
    -- independently verified here; don't assume fanRPM is geared N2.
    local rotorGain = math.min(1.2, math.sqrt(rotor))
    -- Blade slap emerges in translational flight and remains absent in hover.
    local speed = type(vTrue)=='number' and vTrue==vTrue and math.abs(vTrue)<10000 and math.abs(vTrue) or 0
    local slapMix = math.min(1.0, math.max(0.0, (speed - 20.0) / 40.0))
	local washMix = math.min(1.0, math.max(0.0, (speed - 12.0) / 43.0))
    local running = math.min(1, math.max(0, (core - 0.45) / 0.30))
    local engineGain = math.min(1.2, core) * running
    local startGain = self:startupGain(coreRPM)

    self:controlSound(self.exterior.rotor, rotor * SOUND_LAYERS.rotor.pitch, rotorGain * SOUND_LAYERS.rotor.gain)
    self:controlSound(self.exterior.thump, rotor * SOUND_LAYERS.thump.pitch, rotorGain * SOUND_LAYERS.thump.gain)
    self:controlSound(self.exterior.engine_l, core * SOUND_LAYERS.engine_l.pitch, engineGain * SOUND_LAYERS.engine_l.gain)
    self:controlSound(self.exterior.engine_r, core * SOUND_LAYERS.engine_r.pitch, engineGain * SOUND_LAYERS.engine_r.gain)
    self:controlSound(self.exterior.slap, rotor * SOUND_LAYERS.slap.pitch, rotorGain * slapMix * SOUND_LAYERS.slap.gain)
    self:controlSound(self.exterior.wash, rotor * SOUND_LAYERS.wash.pitch, rotorGain * washMix * SOUND_LAYERS.wash.gain)
    self:controlSound(self.exterior.whistle, rotor * SOUND_LAYERS.whistle.pitch, rotorGain * SOUND_LAYERS.whistle.gain)
    local cyclic,regime,valid=decodeBuffetCarrier(thrust)
    local buffetPitch=math.max(.5,math.min(1.3,rotor))
    -- Preserve start/stop hysteresis; no per-update layer-table allocations.
    self:controlBuffetSound(self.exterior.cyclic_buffet,buffetPitch * SOUND_LAYERS.cyclic_buffet.pitch,cyclic,SOUND_LAYERS.cyclic_buffet.gain,valid and rotor>=.1)
    self:controlBuffetSound(self.exterior.regime_buffet,buffetPitch * SOUND_LAYERS.regime_buffet.pitch,regime,SOUND_LAYERS.regime_buffet.gain,valid and rotor>=.1)
    self:controlSound(self.exterior.turbine_l, core * SOUND_LAYERS.turbine_l.pitch, engineGain * SOUND_LAYERS.turbine_l.gain)
    self:controlSound(self.exterior.turbine_r, core * SOUND_LAYERS.turbine_r.pitch, engineGain * SOUND_LAYERS.turbine_r.gain)
    self:controlSound(self.exterior.start, (START_PITCH_BASE + START_PITCH_RPM_MULT * core) * SOUND_LAYERS.start.pitch, startGain * SOUND_LAYERS.start.gain)
end
