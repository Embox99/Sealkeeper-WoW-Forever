-- Sealkeeper: Forever — recognising paladin buffs and reading them off units
-- (modern C_UnitAuras API, with a fallback to the legacy UnitAura() call in
-- case it is still exposed).

local _, ns = ...

local GetSpellNameByID = ns.GetSpellNameByID

local GetAuraData
if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    GetAuraData = function(unit, index)
        return C_UnitAuras.GetAuraDataByIndex(unit, index, "HELPFUL")
    end
elseif UnitAura then
    GetAuraData = function(unit, index)
        local name, _, _, _, duration, expirationTime, unitCaster, _, _, spellId = UnitAura(unit, index, "HELPFUL")
        if not name then return nil end
        return { name = name, duration = duration, expirationTime = expirationTime, spellId = spellId, sourceUnit = unitCaster }
    end
end

-- ---------------------------------------------------------------------------
-- Matchers. Each one is: English/Russian name patterns, plus spell IDs whose
-- localized names get resolved at login (so German, French, Spanish,
-- Chinese, etc. clients work too), plus names that must never match.
-- ---------------------------------------------------------------------------

ns.SEAL_MATCHER = {
    patterns = { "^Seal of ", "^Печать " },
    -- Righteousness (both rank-1 IDs seen across versions), Crusader,
    -- Command, Justice, Light, Wisdom
    spellIDs = { 20154, 21084, 21082, 20375, 20164, 20165, 20166 },
}

-- Protection/Freedom/Sacrifice are short emergency buffs, not "your
-- Blessing" on someone — they'd otherwise fire a bogus "Blessing expired"
-- seconds after every BoP.
ns.BLESSING_MATCHER = {
    patterns = { "^Blessing of ", "^Благословение " },
    spellIDs = { 19740, 19742, 20217 },
    excludeNames = { "Blessing of Protection", "Blessing of Freedom", "Blessing of Sacrifice",
                     "Благословение защиты", "Благословение свободы", "Благословение жертвенности" },
    excludeSpellIDs = { 1022, 1044, 6940 },
}

ns.RIGHTEOUS_FURY_MATCHER = {
    patterns = { "^Righteous Fury$", "^Праведная ярость$" },
    spellIDs = { 25780 },
}

-- Devotion Aura, Retribution Aura, resistance auras, etc. These don't expire
-- on their own (only cancelled/replaced/death removes them) — we're just
-- checking whether any of them is up, not which one.
ns.AURA_MATCHER = {
    patterns = { " Aura$", "^Аура " },
    spellIDs = { 465, 7294, 19746, 19876, 19888, 19891, 20218 },
}

local ALL_MATCHERS = { ns.SEAL_MATCHER, ns.BLESSING_MATCHER, ns.RIGHTEOUS_FURY_MATCHER, ns.AURA_MATCHER }

-- Called at login, once spell data is available.
function ns.ResolveLocalizedSpellNames()
    for _, matcher in ipairs(ALL_MATCHERS) do
        matcher.names = {}
        for _, id in ipairs(matcher.spellIDs or {}) do
            local name = GetSpellNameByID(id)
            if name then matcher.names[name] = true end
        end
        matcher.excluded = {}
        for _, name in ipairs(matcher.excludeNames or {}) do
            matcher.excluded[name] = true
        end
        for _, id in ipairs(matcher.excludeSpellIDs or {}) do
            local name = GetSpellNameByID(id)
            if name then matcher.excluded[name] = true end
        end
    end
end

local function MatchesAura(name, matcher)
    if not name then return false end
    if matcher.excluded and matcher.excluded[name] then return false end
    if matcher.names and matcher.names[name] then return true end
    for _, pattern in ipairs(matcher.patterns) do
        if name:find(pattern) then
            return true
        end
    end
    return false
end
ns.MatchesAura = MatchesAura

-- ---------------------------------------------------------------------------
-- Reading auras
-- ---------------------------------------------------------------------------

-- In combat, this client blocks all aura reads from addons (even your own
-- buffs) — a deliberate anti-bot restriction, not something to work around.
-- We just detect it and skip that tick's scan.
local function AurasAreSecret()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        return ok and secret
    end
    return false
end
ns.AurasAreSecret = AurasAreSecret

-- Did sourceUnit cast this aura? Decided by the aura's caster unit only.
-- (isFromPlayerOrPlayerPet is NOT "cast by you" — it's "cast by a player
-- rather than an NPC", true for any other paladin too, which is what made
-- other people's Auras/Blessings show up as yours.)
-- unknownCountsAsMine: a missing caster unit counts as yours. Only used for
-- your own Paladin Aura — a party paladin's aura always names its caster
-- (party1..4), and one from outside your party doesn't reach you, so on
-- you a caster-less paladin aura can only be yours (it happens right
-- after a teleport). Never for Blessings on others, where caster-less means
-- a stranger outside your group buffed them.
local function IsAuraFromUnit(aura, sourceUnit, unknownCountsAsMine)
    if not aura.sourceUnit then
        return unknownCountsAsMine and true or false
    end
    return UnitIsUnit(aura.sourceUnit, sourceUnit) and true or false
end
ns.IsAuraFromUnit = IsAuraFromUnit

-- First helpful aura on unit that matches matcher and passes accept(aura).
local function FindAura(unit, matcher, accept)
    if not GetAuraData then return nil end
    if AurasAreSecret() then return nil end

    local index = 1
    while true do
        local ok, aura = pcall(GetAuraData, unit, index)
        if not ok or not aura then break end
        if MatchesAura(aura.name, matcher) and accept(aura) then
            return aura
        end
        index = index + 1
    end
    return nil
end

-- sourceUnit, if given, only matches auras YOU cast — otherwise any
-- paladin's Blessing on someone reads as "buffed", even if yours fell off.
function ns.FindAuraMatching(unit, matcher, sourceUnit, unknownCountsAsMine)
    return FindAura(unit, matcher, function(aura)
        return not sourceUnit or IsAuraFromUnit(aura, sourceUnit, unknownCountsAsMine)
    end)
end

-- Same scan, but for a Blessing from anyone EXCEPT excludeSourceUnit — lets
-- the status window show "someone else already buffed them" separately.
function ns.FindAuraMatchingOtherSource(unit, matcher, excludeSourceUnit)
    return FindAura(unit, matcher, function(aura)
        return not IsAuraFromUnit(aura, excludeSourceUnit)
    end)
end
