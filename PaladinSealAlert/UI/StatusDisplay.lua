-- Sealkeeper: Forever — what the status window shows: the Seal ring, the
-- Righteous Fury / Aura badges and one click-to-cast row per party member.

local _, ns = ...

local statusWindow = ns.statusWindow
local RunOutOfCombat = ns.RunOutOfCombat
local InCombat = ns.InCombat
local OnRightClickOpenMenu = ns.OnRightClickOpenMenu

-- Status colors shared by the badges and the member bars below.
local COLOR_OK      = { 0.25, 1, 0.25 }
local COLOR_BAD     = { 1, 0.3, 0.3 }
local COLOR_WARN    = { 1, 0.6, 0 }
local COLOR_OFFLINE = { 0.55, 0.55, 0.55 }

-- Muted versions, just for the Seal/RF/Aura icon borders — the full
-- saturated COLOR_OK/COLOR_BAD read as neon at this size.
local BORDER_OK  = { 0.45, 0.7, 0.45 }
local BORDER_BAD = { 0.75, 0.4, 0.4 }

-- Icon borders: one solid colored square 1px larger than the icon, drawn
-- behind it, with a dark square on top filling the inside (for the badges'
-- text mode, where no icon covers it). The visible part is a seamless 1px
-- frame — no separate edges to meet at the corners, which is what made the
-- earlier four-strip border look torn at the corners in game.
-- The 1px is one real screen pixel (see ns.OnPixelSizeChanged), so all
-- four sides come out the same thickness at any scale. Both squares (and
-- the icon itself) are clipped to slightly rounded corners by the same
-- mask, so the border follows the icon's rounded shape.
local ICON_INNER_FILL = { 0.05, 0.06, 0.08, 1 }
local WHITE = "Interface\\Buttons\\WHITE8x8"

local function CreateSoftBorder(frame)
    local outer = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    outer:SetTexture(WHITE)
    ns.AddRoundedMask(frame, outer)
    local function Place(size)
        outer:ClearAllPoints()
        outer:SetPoint("TOPLEFT", frame, "TOPLEFT", -size, size)
        outer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", size, -size)
    end
    Place(1)
    ns.OnPixelSizeChanged(Place)
    local inner = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    inner:SetAllPoints(frame)
    inner:SetTexture(WHITE)
    inner:SetVertexColor(ICON_INNER_FILL[1], ICON_INNER_FILL[2], ICON_INNER_FILL[3], ICON_INNER_FILL[4])
    ns.AddRoundedMask(frame, inner)
    return { outer = outer, inner = inner }
end

local function SetSoftBorderColor(border, c)
    border.outer:SetVertexColor(c[1], c[2], c[3], 0.9)
end

-- ---- Top: one row across the window — Righteous Fury on the left, the
-- Seal (largest, with a cooldown-style swipe/countdown driven by the 30s
-- re-cast reminder timer) in the middle, Aura on the right ----

-- 34 + 10 + 56 + 10 + 34 = 144, filling most of the window's inner width.
local SEAL_RING_SIZE, SMALL_BADGE_SIZE, HEADER_GAP, HEADER_BOTTOM_PAD = 56, 34, 10, 8

local RF_ICON = "Interface\\Icons\\Spell_Holy_SealOfFury"
local DEFAULT_SEAL_ICON = "Interface\\Icons\\Spell_Holy_SealOfWrath"
local DEFAULT_AURA_ICON = "Interface\\Icons\\Spell_Holy_DevotionAura"

-- The Seal gets its own, bigger treatment: a plain icon with Blizzard's
-- own cooldown-swipe overlaid (CooldownFrameTemplate — the same widget
-- action bars use), driven by ns.GetWatchTimerInfo("seal")
-- rather than a real buff duration (which combat usually hides anyway;
-- Seal's 30s is just a re-cast reminder, not a real one). The countdown
-- number is drawn ourselves (see sealCountdownText below) — Blizzard's
-- own built-in number floated above the icon instead of centering on it
-- at this size, so SetHideCountdownNumbers stays true.
local sealIcon = CreateFrame("Frame", nil, statusWindow)
sealIcon:SetSize(SEAL_RING_SIZE, SEAL_RING_SIZE)
local sealTexture = sealIcon:CreateTexture(nil, "ARTWORK")
sealTexture:SetAllPoints()
sealTexture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
ns.AddRoundedMask(sealIcon, sealTexture)
sealIcon.texture = sealTexture
local sealCooldown = CreateFrame("Cooldown", nil, sealIcon, "CooldownFrameTemplate")
sealCooldown:SetAllPoints(sealTexture)
sealCooldown:SetHideCountdownNumbers(true)
sealCooldown:SetDrawEdge(false)
-- Draw the swipe through the same rounded shape, so it doesn't poke out
-- square past the rounded icon.
if sealCooldown.SetSwipeTexture then
    sealCooldown:SetSwipeTexture(ns.ROUNDED_MASK)
end
sealIcon.cooldown = sealCooldown
local sealCountdownText = sealIcon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
ns.SetFontSafe(sealCountdownText, 16)
sealCountdownText:SetPoint("BOTTOM", sealIcon, "BOTTOM", 0, 3)
sealIcon.countdownText = sealCountdownText
-- Thin, muted border (see CreateSoftBorder) instead of the earlier dot —
-- green while the Seal's up, red while it isn't, no neon saturation.
sealIcon.border = CreateSoftBorder(sealIcon)
sealIcon:EnableMouse(true)
sealIcon:SetScript("OnMouseUp", OnRightClickOpenMenu)

-- Righteous Fury / Aura stay as small plain status badges — status-only
-- (clicking to cast never worked reliably on this client — removed).
local function CreateSmallBadge()
    local badge = CreateFrame("Button", nil, statusWindow)
    badge:SetSize(SMALL_BADGE_SIZE, SMALL_BADGE_SIZE)

    local text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("CENTER")
    badge.text = text

    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ns.AddRoundedMask(badge, icon)
    icon:Hide()
    badge.icon = icon

    badge.border = CreateSoftBorder(badge)

    -- A mouse-enabled Button, so a right-click would otherwise never reach
    -- statusWindow's own OnMouseUp — same reasoning as the party rows.
    badge:HookScript("OnMouseUp", OnRightClickOpenMenu)
    return badge
end

local rfBadge = CreateSmallBadge()
rfBadge.text:SetText("RF")
-- Righteous Fury does have a real 30-minute duration on this client, and
-- the recast-reminder/alert logic for it stays (see SelfWatches.lua) — just not
-- the cooldown-swipe visual, which didn't read well at this badge size.
local auraBadge = CreateSmallBadge()
auraBadge.text:SetText("Au")

-- Fixed spots on either side of the Seal, vertically centered on it, so
-- turning one watch off doesn't shift the other.
rfBadge:SetPoint("RIGHT", sealIcon, "LEFT", -HEADER_GAP, 0)
auraBadge:SetPoint("LEFT", sealIcon, "RIGHT", HEADER_GAP, 0)

-- Thin, muted border (see CreateSoftBorder) — status reads from
-- desaturation plus that border, not a Backdrop edge (see the Seal ring's
-- note above for why).
local function SetSmallBadgeStatus(badge, up, iconPath)
    local c = up and COLOR_OK or COLOR_BAD
    SetSoftBorderColor(badge.border, up and BORDER_OK or BORDER_BAD)

    local db = PaladinSealAlertDB
    local showIcon = db and db.statusIconLabels and iconPath
    if showIcon then
        badge.icon:SetTexture(iconPath)
        badge.icon:SetDesaturated(not up)
        badge.icon:Show()
        badge.text:Hide()
    else
        badge.text:SetTextColor(c[1], c[2], c[3])
        badge.text:Show()
        badge.icon:Hide()
    end
    -- The swipe only makes visual sense drawn over the icon, so it tracks
    -- icon-vs-text mode too (only rfBadge has one; see its creation above).
    if badge.cooldown then
        badge.cooldown:SetShown(showIcon)
    end

    badge:Show()
end

-- ---- Below: one row per party member, red/green tinted by status ----
-- Each row casts a Blessing on its own member directly: plain click = Kings,
-- Ctrl = Might, Shift = Wisdom. Rows are built once per possible unit slot
-- (player/party1-4) at load time and never rebound afterward — a secure
-- frame's attributes can't be changed from insecure code during combat, so
-- reusing rows by position (whoever's Nth in the list) would break the
-- first time someone's state changed mid-fight. One fixed row per unit,
-- shown or hidden as that unit comes and goes, avoids that entirely. This
-- mirrors Decursive's own click-cast buttons (SecureUnitButtonTemplate +
-- per-modifier macrotext, see Dcr_DebuffsFrame.lua).

local BAR_HEIGHT, BAR_GAP = 20, 2
-- The window's width is otherwise fixed (only its scale is user-adjustable
-- — see NudgeStatusWindowScale in StatusWindow.lua), so these are the only two widths it ever
-- takes: the normal one, sized for party rows, and a narrower one used
-- only when there are no rows to show (party tracking off, e.g. in a BG).
-- Narrow enough to hug the icons, but still wide enough for the
-- "(buffs hidden)" note hanging below (combatRow) not to overflow it.
local DEFAULT_WINDOW_WIDTH, COMPACT_WINDOW_WIDTH = 170, 160

-- Localized spell name for this client (so the /cast macro works on
-- non-English clients too), falling back to the English name.
local function GetBlessingSpell(dbKey, fallbackKey)
    local db = PaladinSealAlertDB
    local key = (db and db[dbKey]) or fallbackKey
    return ns.GetBlessingSpellName(key)
end

-- (Re)writes a row's click attributes from the current Blessing bindings.
-- Only safe to call out of combat — secure attributes on an existing frame
-- can't be changed from insecure code during a fight.
--
-- "help" and the leading /stopcasting matter: without a condition, casting
-- on an offline or invalid unit falls through to your current target (or
-- yourself) instead of just failing — the same gotcha every mouseover macro
-- has to guard against. "exists" alone isn't enough — an offline party
-- member still "exists" in the roster; "help" requires an actually-valid
-- friendly cast target, which offline members fail.
local function ApplyBlessingAttributes(row, unit)
    local function MacroFor(spell)
        return "/stopcasting\n/cast [@" .. unit .. ",help] " .. spell
    end
    row:SetAttribute("type1", "macro")
    row:SetAttribute("macrotext1", MacroFor(GetBlessingSpell("blessingPlainKey", "kings")))
    row:SetAttribute("ctrl-type1", "macro")
    row:SetAttribute("ctrl-macrotext1", MacroFor(GetBlessingSpell("blessingCtrlKey", "might")))
    row:SetAttribute("shift-type1", "macro")
    row:SetAttribute("shift-macrotext1", MacroFor(GetBlessingSpell("blessingShiftKey", "wisdom")))
end

local function AddBarVisuals(row)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    row.bg = bg

    local accent = row:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT")
    accent:SetPoint("BOTTOMLEFT")
    accent:SetWidth(3)
    row.accent = accent

    -- Shows the Blessing's actual icon next to names that have one.
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 6, 0)
    icon:Hide()
    row.icon = icon

    -- Same, mirrored on the right, for some other paladin's Blessing.
    local otherIcon = row:CreateTexture(nil, "ARTWORK")
    otherIcon:SetSize(14, 14)
    otherIcon:SetPoint("RIGHT", -4, 0)
    otherIcon:Hide()
    row.otherIcon = otherIcon

    local text = row:CreateFontString(nil, "OVERLAY")
    text:SetPoint("LEFT", 26, 0)
    -- WoW's system fonts have no separate bold cut, so OUTLINE at a
    -- larger size is the usual way to get a bolder-reading name.
    ns.SetFontSafe(text, 13, "GameFontHighlightSmall")
    row.text = text

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.12)
    row:SetHighlightTexture(highlight)
end

local function CreateBarRowForUnit(unit)
    local row = CreateFrame("Button", nil, statusWindow, "SecureUnitButtonTemplate")
    row:SetHeight(BAR_HEIGHT)
    row:Hide()
    row:RegisterForClicks("AnyUp")
    row:SetAttribute("unit", unit)
    ApplyBlessingAttributes(row, unit)

    AddBarVisuals(row)

    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(UnitName(unit) or unit)
        GameTooltip:AddLine("Click: " .. GetBlessingSpell("blessingPlainKey", "kings"), 1, 1, 1)
        GameTooltip:AddLine("Ctrl-click: " .. GetBlessingSpell("blessingCtrlKey", "might"), 1, 1, 1)
        GameTooltip:AddLine("Shift-click: " .. GetBlessingSpell("blessingShiftKey", "wisdom"), 1, 1, 1)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The row is a mouse-enabled Button sitting on top of the window, so a
    -- right-click here never reaches statusWindow's own OnMouseUp — hook it
    -- straight onto the row too (see OnRightClickOpenMenu above).
    row:HookScript("OnMouseUp", OnRightClickOpenMenu)

    -- PostClick fires whether or not the macro's cast actually landed (out
    -- of range, say), so it only notes who was targeted — Group.lua marks
    -- it up only once UNIT_SPELLCAST_SUCCEEDED confirms the cast actually
    -- went through, same as it already does for the Seal/RF/Aura watches.
    -- Left-click only: right-click here is the context menu, not a cast.
    -- The held modifier says which Blessing the macro just cast (we built
    -- it), so the status window can show its actual icon right away.
    row:SetScript("PostClick", function(self, button)
        if button ~= "LeftButton" then return end
        local db = PaladinSealAlertDB
        local bindingKey = IsShiftKeyDown() and "blessingShiftKey"
            or IsControlKeyDown() and "blessingCtrlKey"
            or "blessingPlainKey"
        ns.NoteRowClick(unit, db and ns.GetBlessingIcon(db[bindingKey]))
    end)

    return row
end

-- Built once, out of combat, at load time — see the note above.
local barRowsByUnit = {}
for _, unit in ipairs(ns.GROUP_UNITS) do
    barRowsByUnit[unit] = CreateBarRowForUnit(unit)
end

-- Called when the Blessing bindings change in the options panel. Refuses
-- in combat instead of throwing — secure attributes are frozen mid-fight.
function ns.RefreshBlessingBindings()
    local applied = RunOutOfCombat("bindings", function()
        for unit, row in pairs(barRowsByUnit) do
            ApplyBlessingAttributes(row, unit)
        end
    end)
    if not applied then
        ns.Print("click-cast bindings will update as soon as combat ends.")
    end
end

-- Not tied to a real unit, so it's a plain (non-secure) Button — still a
-- Button, not a Frame, since AddBarVisuals' highlight texture needs one.
-- Shorter than a regular row — it's just a placeholder note, not a member.
-- It hangs just below the window instead of inside it: it appears exactly
-- when combat starts, when the (protected) window can no longer be resized
-- to make room — which is what used to leave it sticking out past the border.
local COMBAT_ROW_HEIGHT = 14
local combatRow = CreateFrame("Button", nil, statusWindow)
combatRow:SetHeight(COMBAT_ROW_HEIGHT)
combatRow:SetPoint("TOPLEFT", statusWindow, "BOTTOMLEFT", 4, 1)
combatRow:SetPoint("TOPRIGHT", statusWindow, "BOTTOMRIGHT", -4, 1)
AddBarVisuals(combatRow)
ns.SetFontSafe(combatRow.text, 10)
-- This is a one-off note, not a real member row, so it doesn't need
-- AddBarVisuals' left offset (reserved for a party row's accent bar and
-- Blessing icon) — center it instead, especially needed now that the
-- window itself can be much narrower (see COMPACT_WINDOW_WIDTH).
combatRow.text:ClearAllPoints()
combatRow.text:SetPoint("CENTER")
combatRow:SetScript("OnMouseUp", OnRightClickOpenMenu)
combatRow:Hide()

local function GetClassColor(classToken)
    local c = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- mode: "ok" (green), "bad" (red, the default), "warn" (amber, in-combat
-- note), or "offline" (grey, member can't be clicked right now).
local MODE_COLORS = { ok = COLOR_OK, warn = COLOR_WARN, offline = COLOR_OFFLINE }

-- The bar carries the buff status; classToken colors the name by class.
-- buffIcon/otherBuffIcon show your Blessing and someone else's, if present.
local function SetBarVisuals(row, label, mode, classToken, buffIcon, otherBuffIcon)
    local c = MODE_COLORS[mode] or COLOR_BAD
    row.text:SetText(label)
    row.text:SetTextColor(GetClassColor(classToken))
    row.bg:SetColorTexture(c[1], c[2], c[3], mode == "warn" and 0.2 or 0.18)
    row.accent:SetColorTexture(c[1], c[2], c[3], 1)
    if mode == "ok" and buffIcon then
        row.icon:SetTexture(buffIcon)
        row.icon:Show()
    else
        row.icon:Hide()
    end
    if otherBuffIcon then
        row.otherIcon:SetTexture(otherBuffIcon)
        row.otherIcon:Show()
    else
        row.otherIcon:Hide()
    end
end

-- Drives a Cooldown widget's swipe from a named self-watch's recast timer
-- (see ns.GetWatchTimerInfo) — shared by the Seal ring and
-- the Righteous Fury badge below.
local function UpdateWatchCooldown(cooldownFrame, key)
    if not CooldownFrame_Set then return nil, nil end
    local startTime, duration = ns.GetWatchTimerInfo(key)
    if startTime then
        CooldownFrame_Set(cooldownFrame, startTime, duration, true)
    else
        cooldownFrame:Clear()
    end
    return startTime, duration
end

function ns.RefreshStatusWindow()
    if not statusWindow:IsShown() then return end
    -- The ticker below starts at load time, before PLAYER_LOGIN has
    -- created the saved settings on a fresh install.
    if not PaladinSealAlertDB then return end

    -- Re-fit the 1px borders if the UI or window scale changed.
    ns.UpdatePixelSizes(statusWindow)

    local snapshot = ns.GetStatusSnapshot()

    sealIcon:ClearAllPoints()
    sealIcon:SetPoint("TOP", statusWindow, "TOP", 0, ns.GetBadgeY())
    SetSoftBorderColor(sealIcon.border, snapshot.sealUp and BORDER_OK or BORDER_BAD)
    sealTexture:SetTexture(snapshot.sealIcon or DEFAULT_SEAL_ICON)
    sealTexture:SetDesaturated(not snapshot.sealUp)
    sealIcon:Show()
    local sealStart, sealDuration = UpdateWatchCooldown(sealCooldown, "seal")
    if sealStart then
        local remaining = math.max(0, math.ceil(sealDuration - (GetTime() - sealStart)))
        sealCountdownText:SetText(remaining > 0 and remaining or "")
        sealCountdownText:Show()
    else
        sealCountdownText:Hide()
    end

    if snapshot.rfEnabled then
        SetSmallBadgeStatus(rfBadge, snapshot.rfUp, RF_ICON)
    else
        rfBadge:Hide()
    end

    if snapshot.auraEnabled then
        SetSmallBadgeStatus(auraBadge, snapshot.auraUp, snapshot.auraIcon or DEFAULT_AURA_ICON)
    else
        auraBadge:Hide()
    end

    local headerHeight = SEAL_RING_SIZE + HEADER_BOTTOM_PAD
    local barTop = ns.GetBadgeY() - headerHeight
    local barWidth = DEFAULT_WINDOW_WIDTH - 16
    local rowIndex = 0
    -- In combat the rows (and the window) are frozen in place — see
    -- RunOutOfCombat. Rows already showing still get their colors/icons
    -- updated; joins, leaves and resizing catch up once combat ends.
    local layoutFrozen = InCombat()

    local function PlaceRow(row)
        rowIndex = rowIndex + 1
        if not layoutFrozen then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, barTop - (rowIndex - 1) * (BAR_HEIGHT + BAR_GAP))
            row:SetWidth(barWidth)
            row:Show()
        end
        return row
    end

    local shownUnits = {}
    for _, member in ipairs(snapshot.members) do
        local row = barRowsByUnit[member.unit]
        if row and (not layoutFrozen or row:IsShown()) then
            shownUnits[member.unit] = true
            local label, mode
            if not member.online then
                label = member.name:sub(1, 8) .. " (offline)"
                mode = "offline"
            elseif member.dead then
                label = member.name:sub(1, 10) .. " (dead)"
                mode = "offline"
            elseif member.outOfRange then
                label = member.name:sub(1, 8) .. " (out of range)"
                mode = "offline"
            else
                label = member.name:sub(1, 14)
                mode = member.hasBuff and "ok" or "bad"
            end
            SetBarVisuals(PlaceRow(row), label, mode, member.class, member.buffIcon, member.otherBuffIcon)
        end
    end

    if not layoutFrozen then
        for unit, row in pairs(barRowsByUnit) do
            if not shownUnits[unit] then row:Hide() end
        end
    end

    -- Not a secure frame, so it can come and go freely mid-fight.
    if snapshot.locked then
        -- Buff data can also be hidden outside combat (some zones keep it
        -- hidden the whole time) — say so instead of a misleading "(combat)".
        SetBarVisuals(combatRow, InCombat() and "(combat)" or "(buffs hidden)", "warn")
        combatRow:Show()
    else
        combatRow:Hide()
    end

    if layoutFrozen then return end

    -- The window's fill and border are anchored textures, so they follow
    -- this resize on their own. With no rows at
    -- all (party tracking off, e.g. in a BG — see PvP.lua) the window
    -- hugs the Seal/RF/Aura icons closely instead of using the row
    -- layout's own bottom padding, which left a lot of empty space below
    -- them with nothing to fill it.
    local totalHeight, windowWidth
    if rowIndex == 0 then
        totalHeight = (barTop * -1) + 8
        windowWidth = COMPACT_WINDOW_WIDTH
    else
        totalHeight = (barTop * -1) + rowIndex * (BAR_HEIGHT + BAR_GAP) + 22
        windowWidth = DEFAULT_WINDOW_WIDTH
    end
    statusWindow:SetSize(windowWidth, math.max(70, totalHeight))
end

C_Timer.NewTicker(0.5, ns.RefreshStatusWindow)
