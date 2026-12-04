-- Sealkeeper: Forever — bits shared by every UI file.

local addonName, ns = ...

-- Textures shipped with the addon (Media folder).
ns.MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
ns.ROUNDED_MASK = ns.MEDIA .. "RoundedMask"

-- Clips region to a rounded square (corners scale with its size). frame
-- is the region's owner; the mask follows the region's own bounds.
function ns.AddRoundedMask(frame, region)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(ns.ROUNDED_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(region)
    region:AddMaskTexture(mask)
    return mask
end

-- The tooltip-style backdrop used by the status window, its context menu
-- and the options panel dropdowns.
ns.TOOLTIP_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Pin a known-good Blizzard font file directly. Grabbing whatever font the
-- default template resolves to (via GetFont) can return a face that is
-- missing glyphs on some client builds, which renders as tofu boxes.
-- fallbackFontObject (optional) is used if the font can't be set.
function ns.SetFontSafe(fontString, size, fallbackFontObject)
    local ok = pcall(function()
        fontString:SetFont("Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end)
    if not ok and fallbackFontObject then
        fontString:SetFontObject(fallbackFontObject)
    end
end

-- ---------------------------------------------------------------------------
-- Pixel-exact lines
-- ---------------------------------------------------------------------------

-- One UI unit is rarely one screen pixel (UI scale x window scale), so a
-- "1-unit" line lands between pixels and draws 1px on some sides and 2px on
-- others. These sizes are kept in real screen pixels instead, re-applied
-- whenever the effective scale changes.

-- The size of one physical screen pixel in frame's own coordinates.
function ns.GetOnePixel(frame)
    local factor
    if PixelUtil and PixelUtil.GetPixelToUIUnitFactor then
        factor = PixelUtil.GetPixelToUIUnitFactor()
    elseif GetPhysicalScreenSize then
        local _, height = GetPhysicalScreenSize()
        factor = height and height > 0 and (768 / height)
    end
    local scale = frame.GetEffectiveScale and frame:GetEffectiveScale()
    if not factor or not scale or scale <= 0 then return 1 end
    return factor / scale
end

local pixelSizedCallbacks = {}
local lastOnePixel = nil

-- func(onePixel) is called now-ish (on the next ns.UpdatePixelSizes) and
-- whenever the pixel size changes.
function ns.OnPixelSizeChanged(func)
    table.insert(pixelSizedCallbacks, func)
    lastOnePixel = nil
end

-- Call with the status window; cheap when nothing changed. Skipped in
-- combat (the window is protected then) and caught up afterwards.
function ns.UpdatePixelSizes(frame)
    if ns.InCombat() then return end
    local onePixel = ns.GetOnePixel(frame)
    if onePixel == lastOnePixel then return end
    lastOnePixel = onePixel
    for _, func in ipairs(pixelSizedCallbacks) do
        func(onePixel)
    end
end

-- A thin 1px border built from 4 plain textures instead of a Backdrop edge
-- — WHITE8x8 (a flat 1x1 texture never meant to be tiled) rendered as
-- broken corner brackets when used as an edgeFile on this client, so this
-- sidesteps that entirely and gives a clean, reliably flat line regardless
-- of size. cornerInset: how far each edge stops short of the corners
-- (0 = square corners). layer: draw layer for the edges.
function ns.CreateThinBorder(frame, cornerInset, layer)
    local inset = cornerInset or 0
    local top = frame:CreateTexture(nil, layer)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, 0)
    top:SetHeight(1)
    local bottom = frame:CreateTexture(nil, layer)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, 0)
    bottom:SetHeight(1)
    local left = frame:CreateTexture(nil, layer)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -inset)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, inset)
    left:SetWidth(1)
    local right = frame:CreateTexture(nil, layer)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -inset)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, inset)
    right:SetWidth(1)
    ns.OnPixelSizeChanged(function(onePixel)
        top:SetHeight(onePixel)
        bottom:SetHeight(onePixel)
        left:SetWidth(onePixel)
        right:SetWidth(onePixel)
    end)
    return { top = top, bottom = bottom, left = left, right = right }
end

function ns.SetThinBorderColor(border, c, alpha)
    border.top:SetColorTexture(c[1], c[2], c[3], alpha)
    border.bottom:SetColorTexture(c[1], c[2], c[3], alpha)
    border.left:SetColorTexture(c[1], c[2], c[3], alpha)
    border.right:SetColorTexture(c[1], c[2], c[3], alpha)
end

-- ---------------------------------------------------------------------------
-- Combat lockdown queue
-- ---------------------------------------------------------------------------

-- The status window's party rows are secure buttons, which makes the window
-- (their parent and anchor) protected in combat too: moving, resizing,
-- rescaling, showing or hiding it from addon code is blocked mid-fight
-- ("Interface action failed because of an AddOn"). Anything like that goes
-- through here and, in combat, waits for PLAYER_REGEN_ENABLED instead.
-- Only the latest call per key is kept.
local pendingAfterCombat = {}

function ns.InCombat()
    return InCombatLockdown and InCombatLockdown()
end

function ns.RunOutOfCombat(key, func)
    if ns.InCombat() then
        pendingAfterCombat[key] = func
        return false
    end
    func()
    return true
end

local combatQueueFrame = CreateFrame("Frame")
combatQueueFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatQueueFrame:SetScript("OnEvent", function()
    local queued = pendingAfterCombat
    pendingAfterCombat = {}
    for _, func in pairs(queued) do
        func()
    end
end)
