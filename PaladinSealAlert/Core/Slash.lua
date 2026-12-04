-- Sealkeeper: Forever — /sealalert (alias /pechat).

local _, ns = ...

local Print = ns.Print

local function SetChannel(dbKey, label, input)
    local channel = ns.NormalizeSoundChannel(input)
    if channel then
        PaladinSealAlertDB[dbKey] = channel
        Print(label .. " channel: " .. channel)
    else
        Print("unknown channel. Available: " .. table.concat(ns.SOUND_CHANNELS, ", "))
    end
end

local function PrintHelp()
    Print("commands:")
    print("  /sealalert sound on|off — toggle sound")
    print("  /sealalert popup on|off — toggle popup text")
    print("  /sealalert sound preset <name> — pick a built-in sound: " .. table.concat(ns.SOUND_PRESET_ORDER, ", "))
    print("  /sealalert warn <seconds> — warn N seconds before the seal expires (0 disables it)")
    print("  /sealalert groupwarn <seconds> — warn N seconds before a party member's Blessing expires (0 disables it)")
    print("  /sealalert throttle <seconds> — minimum gap between repeat alerts for the same buff (0 disables it)")
    print("  /sealalert duration <seconds> — how long the popup stays on screen")
    print("  /sealalert text expired <text> — message shown when the seal is gone")
    print("  /sealalert text warning <text> — early-warning message")
    print("  /sealalert channel <Master|SFX|Ambience|Music|Dialog> — change the sound channel")
    print("  /sealalert sound volume <0-100> — seal/RF/Aura alert volume")
    print("  /sealalert groupsound preset <name> — same list, for group blessing alerts")
    print("  /sealalert groupsound channel <Master|SFX|Ambience|Music|Dialog> — channel for group blessing alerts")
    print("  /sealalert groupsound volume <0-100> — group blessing alert volume")
    print("  /sealalert debug on|off — print diagnostic info when playing sounds")
    print("  /sealalert rf on|off — toggle watching Righteous Fury")
    print("  /sealalert rftext expired|warning <text> — Righteous Fury alert text")
    print("  /sealalert testrf — test the Righteous Fury alert")
    print("  /sealalert aura on|off — toggle watching your Paladin Aura (Devotion, etc.)")
    print("  /sealalert auratext expired|warning <text> — Aura alert text")
    print("  /sealalert testaura — test the Aura alert")
    print("  /sealalert group on|off — toggle watching party members' Blessings")
    print("  /sealalert pvp on|off — pause the addon in battlegrounds and arenas (on by default)")
    print("  /sealalert statuswindow on|off — toggle the status window (who lacks a Blessing, Righteous Fury up?)")
    print("  /sealalert scale <0.6-1.6> — resize the status window")
    print("  /sealalert icons on|off — show icons instead of text labels on the status window badges")
    print("  /sealalert lock on|off — lock the status window in place (stops accidental dragging)")
    print("  /sealalert minimal on|off — hide the status window's title and close button")
    print("  /sealalert blessing click|ctrl|shift kings|might|wisdom — set which Blessing each click type casts on a party row")
    print("  /sealalert status — show current settings")
    print("  /sealalert test — test the seal alert")
    print("  /sealalert testgroup — test the group blessing alert")
    print("  /sealalert reset — reset to defaults")
    print("  /sealalert options — open the settings panel")
end

local function OnOff(value)
    return value and "on" or "off"
end

local function PrintStatus()
    local db = PaladinSealAlertDB
    Print("current settings:")
    print("  sound: " .. OnOff(db.enableSound) .. ", channel: " .. db.soundChannel ..
        ", volume: " .. db.soundVolume .. "%" ..
        ", preset: " .. db.soundPreset)
    print("  popup: " .. OnOff(db.enablePopup) .. ", duration: " .. db.popupDuration .. "s")
    print("  early warning: " .. db.warnBeforeSeconds .. "s before expiry (party Blessings: " .. db.groupWarnBeforeSeconds .. "s)")
    print("  alert throttle: " .. db.alertThrottleSeconds .. "s")
    print("  text (expired): " .. db.msgExpired)
    print("  text (warning): " .. db.msgWarning)
    print("  status window: " .. OnOff(db.showStatusWindow) ..
        ", icons: " .. OnOff(db.statusIconLabels) ..
        ", locked: " .. OnOff(db.statusWindowLocked))
    print("  party row clicks: click=" .. db.blessingPlainKey .. ", ctrl=" .. db.blessingCtrlKey .. ", shift=" .. db.blessingShiftKey)
    print("  Righteous Fury watch: " .. OnOff(db.enableRighteousFuryWatch))
    print("  Aura watch: " .. OnOff(db.enableAuraWatch))
    print("  pause in battlegrounds/arenas: " .. OnOff(db.disableInPvP)
        .. (ns.IsPvPSuspended() and " (paused now)" or ""))
    print("  group blessing watch: " .. OnOff(db.enableGroupBlessingWatch) ..
        ", channel: " .. db.groupSoundChannel .. ", volume: " .. db.groupSoundVolume .. "%" ..
        ", preset: " .. db.groupSoundPreset)
end

-- ---------------------------------------------------------------------------
-- Command tables — most commands are an on/off toggle, an expired/warning
-- text pair or a single number, so the dispatcher handles each kind with
-- one branch instead of one branch per command.
-- ---------------------------------------------------------------------------

local TOGGLE_COMMANDS = {
    sound = { dbKey = "enableSound", label = "sound" },
    popup = { dbKey = "enablePopup", label = "popup" },
    debug = { dbKey = "debug", label = "debug" },
    rf = { dbKey = "enableRighteousFuryWatch", label = "Righteous Fury watch" },
    aura = { dbKey = "enableAuraWatch", label = "Aura watch" },
    group = { dbKey = "enableGroupBlessingWatch", label = "group blessing watch" },
    pvp = { dbKey = "disableInPvP", label = "pause in battlegrounds/arenas",
        onChange = function() ns.UpdatePvPSuspension() end },
    statuswindow = { dbKey = "showStatusWindow", label = "status window",
        onChange = function() ns.RefreshStatusWindowVisibility() end },
    icons = { dbKey = "statusIconLabels", label = "status window icon labels" },
    lock = { dbKey = "statusWindowLocked", label = "status window lock" },
    minimal = { dbKey = "statusWindowMinimal", label = "status window minimal look",
        onChange = function() ns.ApplyStatusWindowChrome() end },
}

local TEXT_COMMANDS = {
    text = { expiredKey = "msgExpired", warningKey = "msgWarning", label = "" },
    rftext = { expiredKey = "msgRFExpired", warningKey = "msgRFWarning", label = "Righteous Fury " },
    auratext = { expiredKey = "msgAuraExpired", warningKey = "msgAuraWarning", label = "Aura " },
}

-- clamp (optional) adjusts the typed number before it's saved.
local NUMBER_COMMANDS = {
    warn = { dbKey = "warnBeforeSeconds", label = "early warning", suffix = "s" },
    groupwarn = { dbKey = "groupWarnBeforeSeconds", label = "party Blessing early warning", suffix = "s",
        clamp = function(v) return math.max(0, v) end },
    duration = { dbKey = "popupDuration", label = "popup duration", suffix = "s" },
    throttle = { dbKey = "alertThrottleSeconds", label = "alert throttle", suffix = "s" },
    scale = { dbKey = "statusWindowScale", label = "status window scale", suffix = "",
        onChange = function() ns.ApplyStatusWindowScale() end },
}

local TEST_COMMANDS = {
    test = "seal",
    testrf = "rf",
    testaura = "aura",
    testgroup = "group",
}

local function SetBlessingBinding(clickKey, blessingKey)
    local dbKey = ns.BLESSING_CLICK_DB_KEYS[clickKey]
    if not dbKey then
        Print("unknown click type. Available: click, ctrl, shift")
    elseif not ns.BLESSING_SPELLS[blessingKey] then
        Print("unknown blessing. Available: " .. table.concat(ns.BLESSING_ORDER, ", "))
    else
        PaladinSealAlertDB[dbKey] = blessingKey
        ns.RefreshBlessingBindings()
        Print(clickKey .. "-click now casts " .. ns.GetBlessingSpellName(blessingKey))
    end
end

local function ResetSettings()
    local db = PaladinSealAlertDB
    for key, value in pairs(ns.defaults) do
        db[key] = value
    end
    -- Push the restored values out to the popups, status window and
    -- click bindings right away instead of only after a /reload.
    ns.ApplyAllSettings()
    Print("settings reset")
end

SLASH_PALADINSEALALERT1 = "/sealalert"
SLASH_PALADINSEALALERT2 = "/pechat"

SlashCmdList["PALADINSEALALERT"] = function(input)
    local db = PaladinSealAlertDB
    input = input or ""
    local args = {}
    for word in input:gmatch("%S+") do
        table.insert(args, word)
    end
    local cmd = (args[1] or ""):lower()
    local sub = (args[2] or ""):lower()

    local toggle = TOGGLE_COMMANDS[cmd]
    local soundTarget = ns.SOUND_TARGETS[cmd]
    local textCmd = TEXT_COMMANDS[cmd]
    local numberCmd = NUMBER_COMMANDS[cmd]

    if toggle and (sub == "on" or sub == "off") then
        db[toggle.dbKey] = (sub == "on")
        if toggle.onChange then toggle.onChange() end
        Print(toggle.label .. " " .. sub)
    elseif soundTarget and sub == "preset" and args[3] then
        local preset = args[3]:lower()
        if ns.SOUND_PRESETS[preset] then
            db[soundTarget.presetKey] = preset
            Print(soundTarget.label .. " preset: " .. preset)
        else
            Print("unknown preset. Available: " .. table.concat(ns.SOUND_PRESET_ORDER, ", "))
        end
    elseif soundTarget and sub == "channel" and args[3] then
        SetChannel(soundTarget.channelKey, soundTarget.label, args[3])
    elseif soundTarget and sub == "volume" and args[3] then
        local volume = tonumber(args[3])
        if volume then
            db[soundTarget.volumeKey] = math.max(0, math.min(100, volume))
            Print(soundTarget.label .. " volume: " .. db[soundTarget.volumeKey] .. "%")
        end
    elseif textCmd and (sub == "expired" or sub == "warning") and args[3] then
        local dbKey = (sub == "expired") and textCmd.expiredKey or textCmd.warningKey
        db[dbKey] = table.concat(args, " ", 3)
        Print(textCmd.label .. sub .. " text updated")
    elseif cmd == "channel" and args[2] then
        -- Backward-compatible alias for "sound channel <x>".
        SetChannel("soundChannel", "sound", args[2])
    elseif numberCmd and args[2] then
        local value = tonumber(args[2])
        if value then
            db[numberCmd.dbKey] = numberCmd.clamp and numberCmd.clamp(value) or value
            if numberCmd.onChange then numberCmd.onChange() end
            Print(numberCmd.label .. ": " .. db[numberCmd.dbKey] .. numberCmd.suffix)
        end
    elseif cmd == "blessing" and args[2] and args[3] then
        SetBlessingBinding(args[2]:lower(), args[3]:lower())
    elseif cmd == "status" then
        PrintStatus()
    elseif TEST_COMMANDS[cmd] then
        ns.TriggerTestAlert(TEST_COMMANDS[cmd])
    elseif cmd == "reset" then
        ResetSettings()
    elseif cmd == "options" then
        ns.OpenOptions()
    else
        PrintHelp()
    end
end
