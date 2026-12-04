-- Sealkeeper: Forever — partial pause in battlegrounds and arenas.
--
-- BGs and arenas keep aura data hidden from addons the whole time, not just
-- in combat. Party Blessing tracking genuinely needs aura reads on other
-- people, so with disableInPvP on it pauses there (state cleared on the way
-- in, so leaving the BG doesn't fire "expired" for Blessings dropped
-- inside). Your own Seal/RF/Aura keep tracking the combat-safe way.

local _, ns = ...

local SafeCall = ns.SafeCall

-- True while paused in a battleground/arena.
local pvpSuspended = false
local pvpNoticeShown = false
local lastDebugZoneInfo = nil

function ns.IsPvPSuspended()
    return pvpSuspended
end

-- Several independent checks, since which of them this client answers
-- correctly isn't guaranteed — any one saying "battleground/arena" counts.
local function IsInPvPInstance()
    local _, instanceType = SafeCall(IsInInstance)
    if instanceType == "pvp" or instanceType == "arena" then return true, instanceType end
    if SafeCall(UnitInBattleground, "player") then return true, "UnitInBattleground" end
    if C_PvP then
        if SafeCall(C_PvP.IsBattleground) then return true, "C_PvP.IsBattleground" end
        if SafeCall(C_PvP.IsArena) then return true, "C_PvP.IsArena" end
    end
    return false, tostring(instanceType)
end

function ns.UpdatePvPSuspension()
    local db = PaladinSealAlertDB
    local inPvP, detectedBy = IsInPvPInstance()
    if db and db.debug and detectedBy ~= lastDebugZoneInfo then
        lastDebugZoneInfo = detectedBy
        ns.Print("[pvp] in battleground/arena: " .. tostring(inPvP) .. " (" .. detectedBy .. ")")
    end
    local shouldSuspend = (db and db.disableInPvP and inPvP) or false
    if shouldSuspend == pvpSuspended then return end
    pvpSuspended = shouldSuspend

    if shouldSuspend then
        -- Party Blessing tracking is dropped entirely — it needs real
        -- aura reads on other units, which BGs/arenas hide the whole
        -- time. Your own Seal/RF/Aura are left alone: they keep tracking
        -- via the same combat-safe cast-based path combat already uses.
        ns.ResetGroupState()
        if not pvpNoticeShown then
            pvpNoticeShown = true
            ns.Print("party Blessing tracking paused in battlegrounds and arenas (buff data for others is hidden there); your own Seal/Righteous Fury/Aura keep tracking. "
                .. "Type /sealalert pvp off to keep it all running.")
        end
    end
    ns.RefreshStatusWindowVisibility()
end
