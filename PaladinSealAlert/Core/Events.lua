-- Sealkeeper: Forever — lifecycle: the scan ticker and game events.

local _, ns = ...

local function OnTick()
    -- No separate PvP check here on purpose: a BG/arena hides aura data
    -- the whole time, so AurasAreSecret() below already catches it exactly
    -- like combat does — self-watches keep their last known state (or
    -- whatever the optimistic cast path sets), group scanning just doesn't
    -- happen since it can't produce anything real anyway.
    if ns.AurasAreSecret() then
        -- Buff tracking is silently paused for the duration of combat and
        -- resumes on its own once combat ends.
        return
    end

    if ns.SafeUnitCheck(UnitIsDeadOrGhost, "player", false) then
        -- Dead: Seal/RF/Aura are all gone, and alerting about it while you
        -- wait for a rez is just noise.
        ns.ClearSelfWatches()
    else
        ns.ProcessSelfWatches()
    end
    ns.ScanGroupBlessings()
end

-- UNIT_AURA can fire many times in one frame (a whole party buffed at
-- once); batch those into a single scan shortly after.
local scanPending = false
local function RequestScan()
    if scanPending then return end
    scanPending = true
    C_Timer.After(0.1, function()
        scanPending = false
        OnTick()
    end)
end

-- Zone info can still be stale when PLAYER_ENTERING_WORLD fires, so the
-- battleground check is also repeated on every tick (it's cheap).
local function OnWatchTick()
    ns.UpdatePvPSuspension()
    OnTick()
end

local ticker = nil

local function StartWatching()
    if ticker then return end
    ticker = C_Timer.NewTicker(0.5, OnWatchTick)
end

local function StopWatching()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

-- ---------------------------------------------------------------------------
-- Event handlers
-- ---------------------------------------------------------------------------

local handlers = {}

function handlers.LOADING_SCREEN_ENABLED()
    ns.SetLoadingScreenActive(true)
end

function handlers.LOADING_SCREEN_DISABLED()
    ns.SetLoadingScreenActive(false)
    ns.StartLoadingGrace()
end

function handlers.PLAYER_LOGIN()
    ns.InitDB()
    ns.ResolveLocalizedSpellNames()
    if ns.IsPlayerPaladin() then
        ns.Print("loaded. Type /sealalert help for options.")
    end
end

function handlers.ZONE_CHANGED_NEW_AREA()
    ns.UpdatePvPSuspension()
end

function handlers.PLAYER_ENTERING_WORLD()
    ns.StartLoadingGrace()
    ns.UpdatePvPSuspension()
    if ns.IsPlayerPaladin() then
        StartWatching()
    else
        StopWatching()
    end
end

function handlers.UNIT_AURA(unit, updateInfo)
    if not ns.IsPlayerPaladin() then return end
    if unit == "player" then
        -- Combat-safe path: catches your own manual buff cancels (and
        -- casts) immediately, even while the regular scan below is
        -- blocked for the rest of the fight.
        ns.OnPlayerAuraUpdate(updateInfo)
    end
    if unit == "player" or (unit and unit:match("^party%d$")) then
        RequestScan()
    end
end

function handlers.GROUP_ROSTER_UPDATE()
    ns.PruneGroupState()
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, spellID)
    if ns.IsPlayerPaladin() then
        ns.OnPlayerCastSucceeded(spellID)
    end
end

-- Normally OnTick's own dead-check handles this, but that's gated behind
-- AurasAreSecret() — which stays true for the whole length of a BG/arena,
-- not just active combat — so dying there would otherwise never clear the
-- self-watches at all. Death itself needs no aura read to know about, so
-- it's handled directly here instead of waiting on a tick that may never come.
function handlers.PLAYER_DEAD()
    ns.ClearSelfWatches()
end

local eventFrame = CreateFrame("Frame")
for event in pairs(handlers) do
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        eventFrame:RegisterUnitEvent(event, "player")
    else
        eventFrame:RegisterEvent(event)
    end
end
eventFrame:SetScript("OnEvent", function(self, event, ...)
    handlers[event](...)
end)
