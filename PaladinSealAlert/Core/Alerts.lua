-- Sealkeeper: Forever — firing alerts, and the shared "did it fall off,
-- should we warn" state machine used both for your own buffs (Seal/RF/Aura)
-- and for each party member's Blessing.

local _, ns = ...

function ns.TriggerAlert(message, isGroup)
    local db = PaladinSealAlertDB
    -- Group (party Blessing) tracking is genuinely impossible in a BG/arena
    -- — it needs real aura reads on other units, which stay hidden there
    -- the whole time — so those alerts stay suppressed. Your own Seal/RF/
    -- Aura, though, are tracked the same combat-safe way as mid-fight, so
    -- those alerts are allowed through even while paused.
    if isGroup and ns.IsPvPSuspended() then return end
    if db.enableSound then
        ns.PlayConfiguredSound(isGroup)
    end
    -- An emptied message text means "sound only" for that alert.
    if not db.enablePopup or not message or message == "" then return end

    if isGroup then
        ns.ShowGroupPopup(message, db.groupPopupDuration)
    else
        ns.ShowPopup(message, db.popupDuration)
    end
end

function ns.FormatGroupMessage(template, name)
    return (template:gsub("{name}", name))
end

-- Test alerts, for the slash commands and the options panel's buttons.
local TEST_MESSAGE_KEYS = { seal = "msgExpired", rf = "msgRFExpired", aura = "msgAuraExpired" }

function ns.TriggerTestAlert(kind)
    local db = PaladinSealAlertDB
    if kind == "group" then
        ns.TriggerAlert(ns.FormatGroupMessage(db.msgGroupExpired, UnitName("player")), true)
    else
        ns.TriggerAlert(db[TEST_MESSAGE_KEYS[kind]])
    end
end

-- ---------------------------------------------------------------------------
-- Throttling
-- ---------------------------------------------------------------------------

-- Guards against alert spam when a buff flickers (lag causing the aura scan
-- to briefly see it drop and reappear) — won't fire the same kind of alert
-- for this state twice within alertThrottleSeconds.
local function PassesThrottle(state, fieldKey)
    local db = PaladinSealAlertDB
    local throttle = (db and db.alertThrottleSeconds) or 0
    local now = GetTime()
    if throttle > 0 and state[fieldKey] and (now - state[fieldKey]) < throttle then
        return false
    end
    state[fieldKey] = now
    return true
end
ns.PassesThrottle = PassesThrottle

-- ---------------------------------------------------------------------------
-- Loading-screen grace
-- ---------------------------------------------------------------------------

-- Right after a loading screen (hearthstone, portal, instance, login) the
-- client briefly reports no auras at all — even ones that are up — so a
-- scan in that window would read every buff as "fell off". Until this
-- time passes, a missing buff is ignored instead of alerting; anything
-- that's still missing afterwards gets its alert as usual.
local LOADING_GRACE_SECONDS = 5
local ignoreMissingUntil = 0
local loadingScreenActive = false

function ns.SetLoadingScreenActive(active)
    loadingScreenActive = active
end

function ns.StartLoadingGrace()
    ignoreMissingUntil = GetTime() + LOADING_GRACE_SECONDS
end

local function IsIgnoringMissingAuras()
    return loadingScreenActive or GetTime() < ignoreMissingUntil
end
ns.IsIgnoringMissingAuras = IsIgnoringMissingAuras

-- ---------------------------------------------------------------------------
-- Buff state machine
-- ---------------------------------------------------------------------------

function ns.UpdateBuffState(state, aura, warnBeforeSeconds, onWarning, onExpired)
    if not aura and IsIgnoringMissingAuras() then
        return
    end
    if aura then
        local signature = aura.name .. tostring(aura.expirationTime)
        if signature ~= state.signature then
            state.signature = signature
            state.warned = false
        end
        state.has = true

        if warnBeforeSeconds > 0 and not state.warned
            and aura.expirationTime and aura.expirationTime > 0 then
            local remaining = aura.expirationTime - GetTime()
            if remaining > 0 and remaining <= warnBeforeSeconds then
                state.warned = true
                if PassesThrottle(state, "lastWarnAlert") then
                    onWarning()
                end
            end
        end
    else
        if state.has and PassesThrottle(state, "lastExpireAlert") then
            onExpired()
        end
        state.has = false
        state.signature = nil
        state.warned = false
    end
end

-- Marks a buff as up on the strength of a confirmed cast, before (or
-- instead of) a real aura scan — see the callers for why.
function ns.MarkBuffUpOptimistically(state)
    state.has = true
    state.signature = "optimistic:" .. tostring(GetTime())
    state.warned = false
end

-- Forget a buff without alerting — used when it's gone for a reason that
-- isn't worth an alert (death wipes every buff at once). state.timer, if
-- any (see the recast timers in SelfWatches.lua), is cancelled too so a
-- stale one can't fire a false "fell off" alert afterwards.
function ns.ClearBuffStateSilently(state)
    state.has = false
    state.signature = nil
    state.warned = false
    state.icon = nil
    state.auraInstanceID = nil
    if state.timer then
        state.timer:Cancel()
        state.timer = nil
        state.timerStartedAt = nil
    end
end
