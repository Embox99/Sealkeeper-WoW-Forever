-- Sealkeeper: Forever — everything the status window needs, in one table.

local _, ns = ...

local SafeUnitCheck = ns.SafeUnitCheck
local IsSecretValue = ns.IsSecretValue
local NO_UNITS = {}

-- Remember the last real icon each watch had, and fall back to it while
-- the buff is still up but its icon isn't known right now (aura data
-- hidden) — instead of the window's generic default (Devotion Aura /
-- Seal of Wrath), which looks like a different buff than the one you have.
local function DisplayIcon(watch)
    if not watch then return nil end
    if watch.icon then watch.lastIcon = watch.icon end
    return watch.icon or (watch.has and watch.lastIcon) or nil
end

-- UnitInRange's results are "secret" values on this client (same
-- anti-automation system as aura reads). If either came back secret, we
-- just can't tell — assume in-range rather than block casts on a guess.
local function IsOutOfRange(unit)
    local inRange, rangeChecked = UnitInRange(unit)
    return not IsSecretValue(inRange) and not IsSecretValue(rangeChecked)
        and rangeChecked and not inRange and true or false
end

local function GetMembers()
    local members = {}
    -- Party Blessing tracking is off in a BG/arena (see PvP.lua) — showing
    -- rows here would just be stale/misleading "unbuffed" guesses for
    -- people we've deliberately stopped watching, not real data.
    local units = ns.IsPvPSuspended() and NO_UNITS or ns.GROUP_UNITS
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            local state = ns.GetGroupState(UnitGUID(unit))
            table.insert(members, {
                unit = unit,
                name = UnitName(unit) or unit,
                hasBuff = state and state.has or false,
                buffIcon = state and state.icon or nil,
                otherBuffIcon = state and state.otherIcon or nil,
                class = ns.GetUnitClassToken(unit),
                online = SafeUnitCheck(UnitIsConnected, unit, true),
                dead = SafeUnitCheck(UnitIsDeadOrGhost, unit, false),
                outOfRange = IsOutOfRange(unit),
            })
        end
    end
    return members
end

-- `locked` means aura data is hidden right now (combat, BG), so the
-- numbers are last-known rather than live.
function ns.GetStatusSnapshot()
    local db = PaladinSealAlertDB
    local sealWatch = ns.GetSelfWatch("seal")
    local rfWatch = ns.GetSelfWatch("rf")
    local auraWatch = ns.GetSelfWatch("aura")

    return {
        locked = ns.AurasAreSecret(),
        sealUp = sealWatch and sealWatch.has or false,
        sealIcon = DisplayIcon(sealWatch),
        auraEnabled = db.enableAuraWatch,
        auraUp = auraWatch and auraWatch.has or false,
        auraIcon = DisplayIcon(auraWatch),
        rfEnabled = db.enableRighteousFuryWatch,
        rfUp = rfWatch and rfWatch.has or false,
        members = GetMembers(),
    }
end
