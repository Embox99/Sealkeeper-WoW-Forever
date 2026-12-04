-- Sealkeeper: Forever — party Blessing watch (player + party1-4). Keyed by
-- GUID, not unit token, so someone leaving/joining mid-session doesn't get
-- mixed up with whoever was in that slot before.

local _, ns = ...

local SafeUnitCheck = ns.SafeUnitCheck
local GetSpellIconByID = ns.GetSpellIconByID
local BLESSING_MATCHER = ns.BLESSING_MATCHER
local GROUP_UNITS = ns.GROUP_UNITS

local groupState = {}

local function GetOrCreateGroupState(guid)
    local state = groupState[guid]
    if not state then
        state = { has = false, signature = nil, warned = false }
        groupState[guid] = state
    end
    return state
end

function ns.GetGroupState(guid)
    return guid and groupState[guid]
end

-- Forgets everyone's state (used when party tracking pauses in a BG/arena).
function ns.ResetGroupState()
    wipe(groupState)
end

-- ---------------------------------------------------------------------------
-- Blessing spell lookups
-- ---------------------------------------------------------------------------

-- The client's localized name for a Blessing key ("kings" etc.), falling
-- back to the English name.
function ns.GetBlessingSpellName(key)
    local id = ns.BLESSING_SPELL_IDS[key]
    return (id and ns.GetSpellNameByID(id)) or ns.BLESSING_SPELLS[key] or ns.BLESSING_SPELLS.kings
end

-- Icon for a Blessing picked from the status window's own binding keys.
function ns.GetBlessingIcon(blessingKey)
    local spellID = blessingKey and ns.BLESSING_SPELL_IDS[blessingKey]
    return spellID and GetSpellIconByID(spellID)
end

-- ---------------------------------------------------------------------------
-- Grouped alerts
-- ---------------------------------------------------------------------------

-- The party usually gets buffed back-to-back, one GCD apart, so the
-- Blessings also run out back-to-back. Alerts are held for a moment and
-- fired as one ("Blessing expired: A, B, C") instead of a banner and a
-- sound per person. Each new name extends the wait by GROUP_ALERT_DEBOUNCE,
-- but never past GROUP_ALERT_MAX_WAIT from the first one.
local GROUP_ALERT_DEBOUNCE = 2
local GROUP_ALERT_MAX_WAIT = 6
local groupAlertBatches = {
    expired = { templateKey = "msgGroupExpired", names = {}, seen = {} },
    warning = { templateKey = "msgGroupWarning", names = {}, seen = {} },
}

local function FlushGroupAlerts(kind)
    local batch = groupAlertBatches[kind]
    local names = batch.names
    batch.names, batch.seen, batch.firstAt, batch.timer = {}, {}, nil, nil
    if #names > 0 then
        ns.TriggerAlert(ns.FormatGroupMessage(PaladinSealAlertDB[batch.templateKey], table.concat(names, ", ")), true)
    end
end

local function QueueGroupAlert(kind, name)
    local batch = groupAlertBatches[kind]
    if not batch.seen[name] then
        batch.seen[name] = true
        table.insert(batch.names, name)
    end

    local now = GetTime()
    batch.firstAt = batch.firstAt or now
    if batch.timer then batch.timer:Cancel() end
    local delay = math.max(0, math.min(GROUP_ALERT_DEBOUNCE, batch.firstAt + GROUP_ALERT_MAX_WAIT - now))
    batch.timer = C_Timer.NewTimer(delay, function() FlushGroupAlerts(kind) end)
end

-- ---------------------------------------------------------------------------
-- Scanning
-- ---------------------------------------------------------------------------

function ns.ScanGroupBlessings()
    local db = PaladinSealAlertDB
    if not db.enableGroupBlessingWatch then return end

    for _, unit in ipairs(GROUP_UNITS) do
        local guid = UnitExists(unit) and UnitGUID(unit)
        if guid then
            local name = UnitName(unit) or unit
            local state = GetOrCreateGroupState(guid)

            if SafeUnitCheck(UnitIsDeadOrGhost, unit, false) then
                -- Dying wipes every buff — that's not a missed Blessing.
                ns.ClearBuffStateSilently(state)
                state.otherIcon = nil
            elseif SafeUnitCheck(UnitIsConnected, unit, true)
                and SafeUnitCheck(UnitIsVisible, unit, true) then
                -- Offline or too far away to be visible: the client returns
                -- no auras at all, which would read as "Blessing fell off".
                -- Those are skipped, keeping the last known state.
                local aura = ns.FindAuraMatching(unit, BLESSING_MATCHER, "player")
                -- Same for an empty read right after a loading screen: keep
                -- this member's last known icons as well as their state.
                if aura or not ns.IsIgnoringMissingAuras() then
                    state.icon = aura and aura.icon or nil

                    local otherAura = ns.FindAuraMatchingOtherSource(unit, BLESSING_MATCHER, "player")
                    state.otherIcon = otherAura and otherAura.icon or nil

                    ns.UpdateBuffState(state, aura, db.groupWarnBeforeSeconds or db.warnBeforeSeconds,
                        function() QueueGroupAlert("warning", name) end,
                        function() QueueGroupAlert("expired", name) end)
                end
            end
        end
    end
end

-- Drops state for people who've left the group, so someone rejoining later
-- doesn't fire an "expired" alert for a Blessing from an hour ago.
function ns.PruneGroupState()
    local present = {}
    for _, unit in ipairs(GROUP_UNITS) do
        local guid = UnitExists(unit) and UnitGUID(unit)
        if guid then present[guid] = true end
    end
    for guid in pairs(groupState) do
        if not present[guid] then groupState[guid] = nil end
    end
end

-- ---------------------------------------------------------------------------
-- Combat-safe tracking of your own Blessing casts
-- ---------------------------------------------------------------------------

-- A click-cast row's PostClick fires whenever the row is clicked, whether
-- or not the macro's cast actually landed — clicking a row for someone out
-- of range (or any other reason [@unit,help] fails) still fires PostClick,
-- with nothing to say the cast itself didn't go through. So a row click
-- only *notes* who was targeted here; the actual "mark it up" below only
-- happens once UNIT_SPELLCAST_SUCCEEDED confirms a real cast landed (see
-- ns.OnBlessingCastSucceeded), which never fires for a failed/out-of-range cast.
local pendingRowClick = nil
local PENDING_ROW_CLICK_WINDOW = 1.5

function ns.NoteRowClick(unit, icon)
    pendingRowClick = { unit = unit, icon = icon, time = GetTime() }
end

-- A real aura scan can't confirm the Blessing landed while the client is
-- hiding aura data (combat), so this marks it as up on the strength of a
-- confirmed cast instead — the same "assume it from the cast, let the next
-- readable scan correct it" trick PriestShieldVisual uses for Power Word:
-- Shield. A guid we don't know yet (first cast on them this session) gets a
-- fresh state; ScanGroupBlessings reconciles it as soon as a scan can run.
-- unit: any real unit token (party1, target, player, ...) — resolved to a
-- GUID right away, so it doesn't matter which token named them.
-- icon (optional): the Blessing's own texture, when the caller already
-- knows which one was cast, instead of leaving whatever was there before.
local function OptimisticBlessingCast(unit, icon)
    local guid = UnitExists(unit) and UnitGUID(unit)
    if not guid then return end
    local state = GetOrCreateGroupState(guid)
    ns.MarkBuffUpOptimistically(state)
    if icon then
        state.icon = icon
    end
end

-- Called for every Blessing you successfully cast (UNIT_SPELLCAST_SUCCEEDED).
function ns.OnBlessingCastSucceeded(spellID)
    -- A click-cast row firing *and actually succeeding* beats guessing
    -- from target — it names the exact unit, no ambiguity. Stale
    -- beyond the window, it's not this cast's click; fall through to
    -- the target-based guess below instead.
    if pendingRowClick and (GetTime() - pendingRowClick.time) <= PENDING_ROW_CLICK_WINDOW then
        OptimisticBlessingCast(pendingRowClick.unit, pendingRowClick.icon or GetSpellIconByID(spellID))
        pendingRowClick = nil
        return
    end
    pendingRowClick = nil

    -- Otherwise this was cast the normal way (action bar, keybind,
    -- macro). Whoever's currently targeted, if that's you or a party
    -- member, is who it landed on. No target, or one you can't buff
    -- (an enemy), means it went on you. A friendly target outside your
    -- party means it landed on them — not on you — so nothing in your
    -- party changed.
    local unit
    local hasTarget = UnitExists("target")
    local canBuffTarget = hasTarget
        and SafeUnitCheck(function(u) return UnitCanAssist("player", u) end, "target", true)
    if not hasTarget or not canBuffTarget then
        unit = "player"
    elseif UnitIsUnit("target", "player") or UnitInParty("target") then
        unit = "target"
    else
        return
    end
    OptimisticBlessingCast(unit, GetSpellIconByID(spellID))
end
