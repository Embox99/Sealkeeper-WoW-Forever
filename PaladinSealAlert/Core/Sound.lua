-- Sealkeeper: Forever — alert sounds (built-in presets, channel, volume).

local _, ns = ...

local SOUND_PRESET_NAMED = {}

local function SafeSoundKit(presetKey, name, fallbackID)
    if SOUNDKIT and SOUNDKIT[name] then
        SOUND_PRESET_NAMED[presetKey] = true
        return SOUNDKIT[name]
    end
    SOUND_PRESET_NAMED[presetKey] = false
    return fallbackID
end

-- All built from the client's own sound library (SOUNDKIT), never an
-- external file — PlaySoundFile on a real external file is the thing
-- that's silently broken on this beta client; PlaySound(kitID) isn't.
local SOUND_PRESETS = {
    raidwarning = SafeSoundKit("raidwarning", "RAID_WARNING", 8959),
    readycheck  = SafeSoundKit("readycheck", "READY_CHECK", 8960),
    alarm       = SafeSoundKit("alarm", "ALARM_CLOCK_WARNING_3", 12867),
    alarm2      = SafeSoundKit("alarm2", "ALARM_CLOCK_WARNING_2", 12866),
    alarm1      = SafeSoundKit("alarm1", "ALARM_CLOCK_WARNING_1", 12865),
    whisper     = SafeSoundKit("whisper", "TELL_MESSAGE", 3081),
    pvpqueue    = SafeSoundKit("pvpqueue", "PVP_THROUGH_QUEUE", 8458),
    epicloot    = SafeSoundKit("epicloot", "UI_EPICLOOT_TOAST", 8960),
}
ns.SOUND_PRESETS = SOUND_PRESETS

ns.SOUND_PRESET_ORDER = {
    "raidwarning", "readycheck", "alarm", "alarm2", "alarm1",
    "whisper", "pvpqueue", "epicloot",
}

-- One entry per sound you can configure separately (seal/RF/Aura alert vs.
-- group blessing alert) — playback and slash commands both read this table.
local SOUND_TARGETS = {
    sound = { presetKey = "soundPreset", channelKey = "soundChannel",
        volumeKey = "soundVolume", tag = "seal", label = "sound" },
    groupsound = { presetKey = "groupSoundPreset", channelKey = "groupSoundChannel",
        volumeKey = "groupSoundVolume", tag = "group", label = "group sound" },
}
ns.SOUND_TARGETS = SOUND_TARGETS

ns.SOUND_CHANNELS = { "Master", "SFX", "Ambience", "Music", "Dialog" }

-- There's no per-call volume on PlaySound/PlaySoundFile — the standard
-- workaround (same one most alert-sound addons use) is to nudge the
-- channel's own volume cvar for the duration of the sound, then put it
-- back. volumePercent 100 skips all of this and just plays normally.
local CHANNEL_CVARS = {
    Master   = "Sound_MasterVolume",
    SFX      = "Sound_SFXVolume",
    Ambience = "Sound_AmbienceVolume",
    Music    = "Sound_MusicVolume",
    Dialog   = "Sound_DialogVolume",
}

local function PlayAtVolume(channel, volumePercent, playFunc)
    volumePercent = volumePercent or 100
    local cvarName = CHANNEL_CVARS[channel]
    if not cvarName or volumePercent >= 100 then
        return playFunc()
    end

    local original = tonumber(GetCVar(cvarName))
    local ok = pcall(SetCVar, cvarName, (original or 1) * (volumePercent / 100))
    local willPlay, handle = playFunc()
    if ok and original then
        C_Timer.After(2.5, function() pcall(SetCVar, cvarName, original) end)
    end
    return willPlay, handle
end

function ns.PlayConfiguredSound(isGroup)
    local db = PaladinSealAlertDB
    local target = isGroup and SOUND_TARGETS.groupsound or SOUND_TARGETS.sound
    local preset = db[target.presetKey]
    local channel = db[target.channelKey]
    local volume = db[target.volumeKey]

    local kitID = SOUND_PRESETS[preset] or SOUND_PRESETS.raidwarning
    local willPlay, handle = PlayAtVolume(channel, volume, function()
        return PlaySound(kitID, channel, true)
    end)
    if db.debug then
        ns.Print("[" .. target.tag .. "] PlaySound preset=" .. preset .. " kitID=" .. tostring(kitID)
            .. " named=" .. tostring(SOUND_PRESET_NAMED[preset])
            .. " -> willPlay=" .. tostring(willPlay) .. " handle=" .. tostring(handle))
    end
end

-- "sfx" -> "SFX", "master" -> "Master"; nil for anything that isn't a real
-- channel (PlaySound with a bogus channel name just plays nothing).
function ns.NormalizeSoundChannel(input)
    if not input then return nil end
    for _, channel in ipairs(ns.SOUND_CHANNELS) do
        if channel:lower() == input:lower() then return channel end
    end
    return nil
end
