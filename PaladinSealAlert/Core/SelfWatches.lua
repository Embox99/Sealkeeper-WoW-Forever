-- Sealkeeper: Forever — your own buffs (Seal, Righteous Fury, Aura). Same
-- fall-off/early-warning state machine as party Blessings, parameterized so
-- adding another watched self-buff is just another entry in SELF_WATCHES.

local _, ns = ...

local IsSecretValue = ns.IsSecretValue
local GetSpellNameByID = ns.GetSpellNameByID
local GetSpellIconByID = ns.GetSpellIconByID
local MatchesAura = ns.MatchesAura
local FindAuraMatching = ns.FindAuraMatching
local PassesThrottle = ns.PassesThrottle

local function FindActiveSeal()
    return FindAuraMatching("player", ns.SEAL_MATCHER)
end

local function FindActiveRighteousFury()
    return FindAuraMatching("player", ns.RIGHTEOUS_FURY_MATCHER)
end

-- Only YOUR aura counts — otherwise another paladin's Devotion Aura (or a
-- hunter's Trueshot Aura, which also ends in " Aura") hides that yours is off.
local function FindActiveAura()
    return FindAuraMatching("player", ns.AURA_MATCHER, "player", true)
end

-- recastTimeoutSeconds: a plain re-cast reminder, independent of aura
-- scanning entirely — every cast of that watch restarts a countdown of
-- that length; if no further cast refreshes it in time, alert, same as
-- if a real scan had seen it fall off. Seal's 30s is a guess (it doesn't
-- have a real duration here, this is just "remind me"); Righteous Fury's
-- 1800s (30 min) is its actual buff duration on this client, so that one
-- doubles as a real expiry warning, not just a reminder. Aura has neither
-- — it doesn't expire on its own at all. Runs always (combat or not) —
-- it's tracking casts, not waiting on a read that's often unavailable.
local SELF_WATCHES = {
    { key = "seal", find = FindActiveSeal, enabledKey = nil, matcher = ns.SEAL_MATCHER,
      msgExpiredKey = "msgExpired", msgWarningKey = "msgWarning",
      has = false, signature = nil, warned = false, auraInstanceID = nil,
      recastTimeoutSeconds = 30, timer = nil, timerStartedAt = nil },
    { key = "rf", find = FindActiveRighteousFury, enabledKey = "enableRighteousFuryWatch", matcher = ns.RIGHTEOUS_FURY_MATCHER,
      msgExpiredKey = "msgRFExpired", msgWarningKey = "msgRFWarning",
      has = false, signature = nil, warned = false, auraInstanceID = nil,
      recastTimeoutSeconds = 1800, timer = nil, timerStartedAt = nil },
    { key = "aura", find = FindActiveAura, enabledKey = "enableAuraWatch", matcher = ns.AURA_MATCHER, ownOnly = true,
      msgExpiredKey = "msgAuraExpired", msgWarningKey = "msgAuraWarning",
      has = false, signature = nil, warned = false, auraInstanceID = nil },
}

function ns.GetSelfWatch(key)
    for _, watch in ipairs(SELF_WATCHES) do
        if watch.key == key then return watch end
    end
    return nil
end

local function IsWatchEnabled(watch, db)
    return not watch.enabledKey or db[watch.enabledKey]
end

-- ---------------------------------------------------------------------------
-- Recast timers
-- ---------------------------------------------------------------------------

local function CancelRecastTimer(watch)
    if watch.timer then
        watch.timer:Cancel()
        watch.timer = nil
        watch.timerStartedAt = nil
    end
end

-- The buff is gone: alert (if we thought it was up) and forget it.
local function ExpireWatch(watch)
    if watch.has and PassesThrottle(watch, "lastExpireAlert") then
        ns.TriggerAlert(PaladinSealAlertDB[watch.msgExpiredKey])
    end
    watch.has = false
    watch.signature = nil
    watch.warned = false
    watch.icon = nil
    watch.auraInstanceID = nil
    CancelRecastTimer(watch)
end

local function OnRecastTimeout(watch)
    watch.timer = nil
    watch.timerStartedAt = nil
    ExpireWatch(watch)
end

local function RestartRecastTimer(watch)
    CancelRecastTimer(watch)
    watch.timerStartedAt = GetTime()
    watch.timer = C_Timer.NewTimer(watch.recastTimeoutSeconds, function() OnRecastTimeout(watch) end)
end

-- Drives the Seal icon's cooldown-style swipe in the status window.
function ns.GetWatchTimerInfo(key)
    local watch = ns.GetSelfWatch(key)
    if not watch then return nil, nil end
    return watch.timerStartedAt, watch.recastTimeoutSeconds
end

-- A confirmed cast (or a newly added aura) of spellID: mark it up right
-- away and restart its recast reminder.
local function MarkWatchUp(watch, spellID)
    ns.MarkBuffUpOptimistically(watch)
    watch.icon = GetSpellIconByID(spellID) or watch.icon
    if watch.recastTimeoutSeconds then
        RestartRecastTimer(watch)
    end
end

-- ---------------------------------------------------------------------------
-- Combat-safe tracking
-- ---------------------------------------------------------------------------

-- A manual cancel (right-click your own buff icon to remove it) during
-- combat used to go completely unnoticed: the regular scan is blocked by
-- AurasAreSecret, and nothing else told us it happened. UNIT_AURA's own
-- event payload turns out to still carry plain (non-secret) instance IDs
-- for your own added/removed auras even then — this is the same trick
-- PriestShieldVisual uses — so instead of scanning, we diff that payload
-- directly: remember the auraInstanceID of each watched buff while we can
-- still scan normally, then watch for that exact ID showing up in a later
-- removedAuraInstanceIDs list, combat or not.
function ns.OnPlayerAuraUpdate(updateInfo)
    local db = PaladinSealAlertDB
    if IsSecretValue(updateInfo) or type(updateInfo) ~= "table" then return end

    -- Added auras are processed first, on purpose: swapping Seals replaces
    -- the old one with the new one in the very same UNIT_AURA batch (the
    -- old instance ID shows up in removedAuraInstanceIDs right alongside
    -- the new one in addedAuras). Updating watch.auraInstanceID to the new
    -- ID here before the removed-check below means that check no longer
    -- matches the old (just-replaced) ID, so a Seal swap stops being
    -- mistaken for the Seal falling off.
    local added = updateInfo.addedAuras
    if not IsSecretValue(added) and type(added) == "table" then
        for _, aura in ipairs(added) do
            if not IsSecretValue(aura) then
                local spellID, auraInstanceID = aura.spellId, aura.auraInstanceID
                if not IsSecretValue(spellID) and not IsSecretValue(auraInstanceID) then
                    local name = GetSpellNameByID(spellID)
                    -- Whether you cast it; nil when the caster can't be read
                    -- (secret in combat). An ownOnly watch (your Aura) skips
                    -- those — another paladin's Devotion Aura reaching you
                    -- arrives here too, and must not count as yours. Your own
                    -- Aura cast is still caught by OnPlayerCastSucceeded.
                    local isMine = nil
                    if not IsSecretValue(aura.sourceUnit) then
                        isMine = ns.IsAuraFromUnit(aura, "player", true)
                    end
                    if name then
                        for _, watch in ipairs(SELF_WATCHES) do
                            if IsWatchEnabled(watch, db) and MatchesAura(name, watch.matcher)
                                and (not watch.ownOnly or isMine == true) then
                                watch.auraInstanceID = auraInstanceID
                                MarkWatchUp(watch, spellID)
                            end
                        end
                    end
                end
            end
        end
    end

    local removed = updateInfo.removedAuraInstanceIDs
    if not IsSecretValue(removed) and type(removed) == "table" then
        for _, id in ipairs(removed) do
            if not IsSecretValue(id) then
                for _, watch in ipairs(SELF_WATCHES) do
                    if watch.auraInstanceID and watch.auraInstanceID == id then
                        ExpireWatch(watch)
                    end
                end
            end
        end
    end
end

-- A manual cancel (clicking your own buff to remove it) mid-fight turned
-- out to be undetectable on this client by any safe means: UNIT_AURA
-- simply never fires for it, a direct per-ID re-check afterwards
-- (C_UnitAuras.GetAuraDataByAuraInstanceID) is itself a protected call
-- here and throws "Interface action failed because of an AddOn", and even
-- just hooking CancelUnitBuff via hooksecurefunc — normally guaranteed
-- taint-free on retail — triggers the same error on this client. All
-- three were tried and ruled out; there's no remaining safe way to catch
-- this specific action while still in combat. It still gets caught
-- immediately once combat ends, via the normal scan a tick later.

-- A successful cast of a Seal/RF/Aura marks it up immediately, rather than
-- waiting for a scan that's blocked for the rest of the fight. spellID is
-- resolved to a name and matched the same way aura names are (GetSpellName
-- is static spell data, not a live combat read, so it stays readable in
-- combat; the spellID itself is what gets secret-wrapped, hence the
-- IsSecretValue guard). Blessings are handed over to the party watch.
function ns.OnPlayerCastSucceeded(spellID)
    if IsSecretValue(spellID) or type(spellID) ~= "number" then return end
    local name = GetSpellNameByID(spellID)
    if not name then return end
    local db = PaladinSealAlertDB
    for _, watch in ipairs(SELF_WATCHES) do
        if IsWatchEnabled(watch, db) and MatchesAura(name, watch.matcher) then
            MarkWatchUp(watch, spellID)
        end
    end

    if MatchesAura(name, ns.BLESSING_MATCHER) then
        ns.OnBlessingCastSucceeded(spellID)
    end
end

-- ---------------------------------------------------------------------------
-- Regular scan
-- ---------------------------------------------------------------------------

local function ProcessSelfWatch(watch)
    local db = PaladinSealAlertDB
    if not IsWatchEnabled(watch, db) then
        watch.has = false
        watch.signature = nil
        watch.warned = false
        watch.icon = nil
        return
    end

    -- Cache the aura's own icon so the status window can show it instead of
    -- a plain text label (each Seal/Aura variant has a different icon).
    -- Also cache its auraInstanceID — the only thing that still reliably
    -- identifies "this exact buff" once combat starts and a real scan is
    -- no longer possible (see ns.OnPlayerAuraUpdate above).
    local aura = watch.find()
    -- An empty read right after a loading screen isn't real (see
    -- ns.StartLoadingGrace) — keep the last known icon and instance ID too,
    -- not just the up/down state. Wiping them here is what made a BG show
    -- the default Devotion Aura icon: the grace read cleared your real
    -- Aura's icon, and the BG then hides aura data for the rest of the match,
    -- so no later scan ever put it back.
    if not aura and ns.IsIgnoringMissingAuras() then return end
    watch.icon = aura and aura.icon or nil
    watch.auraInstanceID = aura and aura.auraInstanceID or nil

    ns.UpdateBuffState(watch, aura, db.warnBeforeSeconds,
        function() ns.TriggerAlert(db[watch.msgWarningKey]) end,
        function() ns.TriggerAlert(db[watch.msgExpiredKey]) end)
end

function ns.ProcessSelfWatches()
    for _, watch in ipairs(SELF_WATCHES) do
        ProcessSelfWatch(watch)
    end
end

-- Death wipes Seal/RF/Aura at once — forget them without alerting.
function ns.ClearSelfWatches()
    for _, watch in ipairs(SELF_WATCHES) do
        ns.ClearBuffStateSilently(watch)
    end
end
