-- Sealkeeper: Forever — shared constants, defaults and saved settings.
--
-- Every file of the addon gets the same private table `ns` as its second
-- vararg; that's how the files talk to each other instead of through
-- globals. Only what the game itself needs stays global: the saved
-- variables (PaladinSealAlertDB), the slash command and the Addon
-- Compartment callbacks named in the TOC.

local _, ns = ...

ns.PREFIX = "|cff3399ffSealkeeper|r: "

function ns.Print(message)
    print(ns.PREFIX .. message)
end

-- ---------------------------------------------------------------------------
-- Blessings a status window row can cast
-- ---------------------------------------------------------------------------

-- Which Blessing each click type on a status window row casts — keyed so
-- both the slash command and the options panel dropdown can validate/label
-- against the same list.
ns.BLESSING_SPELLS = {
    kings  = "Blessing of Kings",
    might  = "Blessing of Might",
    wisdom = "Blessing of Wisdom",
}
ns.BLESSING_ORDER = { "kings", "might", "wisdom" }

-- Rank 1 spell IDs — only used to look up the client's own localized name,
-- so /cast works on non-English clients (the English name above is the
-- fallback if the ID isn't known to this client).
ns.BLESSING_SPELL_IDS = {
    kings = 20217, might = 19740, wisdom = 19742,
}

-- Slash command click type -> saved-variable key.
ns.BLESSING_CLICK_DB_KEYS = {
    click = "blessingPlainKey",
    ctrl  = "blessingCtrlKey",
    shift = "blessingShiftKey",
}

-- The player plus up to four party members — the units the group watch
-- scans and the status window has a row for.
ns.GROUP_UNITS = { "player", "party1", "party2", "party3", "party4" }

-- ---------------------------------------------------------------------------
-- Defaults / saved settings
-- ---------------------------------------------------------------------------

ns.defaults = {
    enablePopup = true,
    enableSound = true,
    soundPreset = "raidwarning",   -- see SOUND_PRESET_ORDER in Sound.lua
    warnBeforeSeconds = 3,         -- seconds of remaining duration to fire an early warning; 0 disables it
    alertThrottleSeconds = 2,      -- minimum gap between repeat alerts for the same buff (guards against lag-flicker spam)
    popupDuration = 3,             -- how long the popup stays on screen
    msgExpired = "SEAL EXPIRED",
    msgWarning = "Seal expiring",
    debug = false,
    soundChannel = "Master",       -- "Master" | "SFX" | "Ambience" | "Music" | "Dialog"
    soundVolume = 100,             -- 0-100, relative to that channel's own volume setting
    textColorR = 1,
    textColorG = 0.15,
    textColorB = 0.15,
    textSize = 20,
    enableGroupBlessingWatch = true,
    msgGroupExpired = "Blessing expired: {name}",
    msgGroupWarning = "Blessing expiring: {name}",
    groupTextColorR = 0.3,
    groupTextColorG = 0.6,
    groupTextColorB = 1,
    groupTextSize = 18,
    groupPopupDuration = 3,
    groupSoundPreset = "readycheck", -- see SOUND_PRESET_ORDER in Sound.lua
    groupSoundChannel = "Master",
    groupSoundVolume = 100,        -- 0-100, relative to that channel's own volume setting
    enableRighteousFuryWatch = true,
    msgRFExpired = "RIGHTEOUS FURY EXPIRED",
    msgRFWarning = "Righteous Fury expiring",
    showStatusWindow = true,
    statusWindowScale = 1.0,
    statusWindowLocked = false,
    statusWindowMinimal = false,   -- hide the title bar and close button
    statusIconLabels = true,       -- show icon textures instead of "RF"/"Au" text on the badges
    blessingPlainKey = "kings",    -- which Blessing each click type casts on a party row — see BLESSING_SPELLS above
    blessingCtrlKey = "might",
    blessingShiftKey = "wisdom",
    groupWarnBeforeSeconds = 10,   -- early warning for party Blessings (they last minutes, so 3s is too late to rebuff); 0 disables it
    disableInPvP = true,           -- pause party Blessing tracking in battlegrounds and arenas, where others' aura data stays hidden
    enableAuraWatch = true,
    msgAuraExpired = "AURA NOT ACTIVE",
    msgAuraWarning = "",
}

-- Bump when saved data needs migrating. New keys don't need a bump —
-- InitDB fills in anything missing from defaults.
local DB_VERSION = 3

function ns.InitDB()
    PaladinSealAlertDB = PaladinSealAlertDB or {}
    -- Pre-v3 layouts used different keys, so those get one clean start.
    -- Anything newer is kept as-is: a version bump must never wipe people's
    -- settings and window position again, only migrate what changed.
    if (PaladinSealAlertDB.dbVersion or 0) < 3 then
        PaladinSealAlertDB = {}
    end
    for key, value in pairs(ns.defaults) do
        if PaladinSealAlertDB[key] == nil then
            PaladinSealAlertDB[key] = value
        end
    end
    PaladinSealAlertDB.dbVersion = DB_VERSION
end
