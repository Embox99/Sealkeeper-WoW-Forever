-- Sealkeeper: Forever — small safe wrappers around the client API.

local _, ns = ...

-- Unit checks can return "secret" values on this client in some states,
-- which throw when tested — treat anything unreadable as `fallback`.
function ns.SafeUnitCheck(func, unit, fallback)
    if not func then return fallback end
    local ok, result = pcall(function() return func(unit) and true or false end)
    if ok then return result end
    return fallback
end

-- The client's own way to ask "is this particular value one I'm not allowed
-- to look at" (the anti-automation system) — same thing addons like
-- Formwise and PriestShieldVisual use instead of pcall-catching the error
-- that comes from testing a secret value directly.
function ns.IsSecretValue(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

-- Calls func if it exists, returning its first two results, or nil if it's
-- missing or throws.
function ns.SafeCall(func, ...)
    if not func then return nil end
    local ok, a, b = pcall(func, ...)
    if ok then return a, b end
    return nil
end

function ns.GetSpellNameByID(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and name then return name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and name then return name end
    end
    return nil
end

-- Static spell data (not a live combat read), so readable even when the
-- aura itself can't be — lets an optimistic cast show the right icon
-- immediately instead of whatever was cached from before.
function ns.GetSpellIconByID(spellID)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and icon then return icon end
    end
    if GetSpellTexture then
        local ok, icon = pcall(GetSpellTexture, spellID)
        if ok and icon then return icon end
    end
    return nil
end

-- "PALADIN", "WARRIOR", ... — the locale-independent class token.
function ns.GetUnitClassToken(unit)
    if UnitClassBase then
        return UnitClassBase(unit)
    end
    return select(2, UnitClass(unit))
end

function ns.IsPlayerPaladin()
    return ns.GetUnitClassToken("player") == "PALADIN"
end
