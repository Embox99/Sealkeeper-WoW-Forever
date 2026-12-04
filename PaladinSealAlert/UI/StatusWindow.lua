-- Sealkeeper: Forever — the status window frame itself: position, title,
-- close button, right-click menu, visibility and scale. What it shows is
-- built in StatusDisplay.lua.

local _, ns = ...

local RunOutOfCombat = ns.RunOutOfCombat
local InCombat = ns.InCombat

local statusWindow = CreateFrame("Frame", "PaladinSealAlertStatusWindow", UIParent)
statusWindow:SetSize(170, 100)
statusWindow:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -220)
statusWindow:SetFrameStrata("MEDIUM")
statusWindow:SetMovable(true)
statusWindow:EnableMouse(true)
statusWindow:RegisterForDrag("LeftButton")
statusWindow:SetClampedToScreen(true)
ns.statusWindow = statusWindow

-- "Dark slate" look: a flat, nearly opaque dark blue-grey fill with a thin
-- 1px slate border and slightly rounded corners, plus a hairline under the
-- title. All plain textures anchored to the window's edges, so unlike the
-- old tooltip Backdrop they follow every resize on their own.
local WINDOW_FILL      = { 0.071, 0.086, 0.114, 0.91 } -- #12161d
local WINDOW_BORDER    = { 0.224, 0.251, 0.298 }       -- #39404c
local WINDOW_SEPARATOR = { 0.173, 0.2, 0.251 }         -- #2c3340

-- Corner radius in UI units. The corner textures (Media folder) are drawn
-- for this size: a quarter disk for the fill, a quarter ring about one
-- unit thick for the border. Each is the top-left corner; the other three
-- are the same texture mirrored.
local CORNER_RADIUS = 6
local CORNERS = {
    { point = "TOPLEFT",     coords = { 0, 1, 0, 1 } },
    { point = "TOPRIGHT",    coords = { 1, 0, 0, 1 } },
    { point = "BOTTOMLEFT",  coords = { 0, 1, 1, 0 } },
    { point = "BOTTOMRIGHT", coords = { 1, 0, 1, 0 } },
}

local function AddCorners(file, layer, color, alpha)
    for _, corner in ipairs(CORNERS) do
        local tex = statusWindow:CreateTexture(nil, layer)
        tex:SetTexture(ns.MEDIA .. file)
        tex:SetTexCoord(unpack(corner.coords))
        tex:SetVertexColor(color[1], color[2], color[3], alpha)
        tex:SetSize(CORNER_RADIUS, CORNER_RADIUS)
        tex:SetPoint(corner.point)
    end
end

-- A fill rectangle from its top-left to its bottom-right corner, each
-- given as a point on the window plus an offset.
local function AddFillRect(topLeftOn, x1, y1, bottomRightOn, x2, y2)
    local tex = statusWindow:CreateTexture(nil, "BACKGROUND")
    tex:SetColorTexture(WINDOW_FILL[1], WINDOW_FILL[2], WINDOW_FILL[3], WINDOW_FILL[4])
    tex:SetPoint("TOPLEFT", statusWindow, topLeftOn, x1, y1)
    tex:SetPoint("BOTTOMRIGHT", statusWindow, bottomRightOn, x2, y2)
    return tex
end

-- Fill: a full-width middle band plus top and bottom strips between the
-- corners (no overlaps, so the see-through alpha stays even), and the
-- four rounded corner pieces.
local r = CORNER_RADIUS
AddFillRect("TOPLEFT", 0, -r, "BOTTOMRIGHT", 0, r)       -- middle band
AddFillRect("TOPLEFT", r, 0, "TOPRIGHT", -r, -r)          -- top strip
AddFillRect("BOTTOMLEFT", r, r, "BOTTOMRIGHT", -r, 0)     -- bottom strip
AddCorners("CornerFill", "BACKGROUND", WINDOW_FILL, WINDOW_FILL[4])

-- Border: the straight 1px edges stop where the corners start, and the
-- rounded ring pieces close the gaps.
ns.SetThinBorderColor(ns.CreateThinBorder(statusWindow, CORNER_RADIUS, "BORDER"), WINDOW_BORDER, 1)
AddCorners("CornerRing", "BORDER", WINDOW_BORDER, 1)

local function SaveStatusWindowPosition()
    local db = PaladinSealAlertDB
    if not db then return end
    local point, _, relPoint, x, y = statusWindow:GetPoint()
    db.statusWindowPoint = point
    db.statusWindowRelPoint = relPoint
    db.statusWindowX = x
    db.statusWindowY = y
end

statusWindow:SetScript("OnDragStart", function(self)
    local db = PaladinSealAlertDB
    if db and db.statusWindowLocked then return end
    if InCombat() then return end
    self:StartMoving()
end)
statusWindow:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SaveStatusWindowPosition()
end)

local statusTitle = statusWindow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
statusTitle:SetPoint("TOP", 0, -8)
statusTitle:SetText("Sealkeeper")

local titleSeparator = statusWindow:CreateTexture(nil, "BORDER")
titleSeparator:SetPoint("TOPLEFT", 6, -24)
titleSeparator:SetPoint("TOPRIGHT", -6, -24)
titleSeparator:SetHeight(1)
titleSeparator:SetColorTexture(WINDOW_SEPARATOR[1], WINDOW_SEPARATOR[2], WINDOW_SEPARATOR[3], 1)
ns.OnPixelSizeChanged(function(onePixel) titleSeparator:SetHeight(onePixel) end)

local function HideStatusWindow()
    PaladinSealAlertDB.showStatusWindow = false
    if not RunOutOfCombat("visibility", function() statusWindow:Hide() end) then
        ns.Print("the status window will hide after combat.")
    end
end

local closeButton = CreateFrame("Button", nil, statusWindow, "UIPanelCloseButton")
closeButton:SetPoint("TOPRIGHT", -2, -2)
closeButton:SetSize(20, 20)
closeButton:SetScript("OnClick", HideStatusWindow)

-- Minimal mode hides the title/close button entirely (toggled in Settings
-- or from the right-click menu's "Hide" item, since the close button won't
-- be there to click).
function ns.ApplyStatusWindowChrome()
    local db = PaladinSealAlertDB
    local minimal = db and db.statusWindowMinimal
    statusTitle:SetShown(not minimal)
    titleSeparator:SetShown(not minimal)
    closeButton:SetShown(not minimal)
end

-- Badges sit right under the title's separator normally, but climb up to
-- fill the gap when the title's hidden.
function ns.GetBadgeY()
    local db = PaladinSealAlertDB
    return (db and db.statusWindowMinimal) and -14 or -30
end

-- ---- Right-click context menu: size, lock/unlock, advanced settings ----

local SCALE_STEP = 0.1

local function NudgeStatusWindowScale(delta)
    local db = PaladinSealAlertDB
    if not db then return end
    db.statusWindowScale = math.max(0.6, math.min(1.6, db.statusWindowScale + delta))
    ns.ApplyStatusWindowScale()
end

local contextMenu = CreateFrame("Frame", nil, statusWindow, "BackdropTemplate")
contextMenu:SetSize(130, 140)
contextMenu:SetFrameStrata("TOOLTIP")
contextMenu:SetClampedToScreen(true)
if contextMenu.SetBackdrop then
    contextMenu:SetBackdrop(ns.TOOLTIP_BACKDROP)
    contextMenu:SetBackdropColor(0, 0, 0, 0.95)
end
contextMenu:Hide()

-- Catches a click anywhere else on screen to close the menu, since it's a
-- plain Frame (not Blizzard's menu system — see the dropdown note in the
-- options panel above for why).
local menuCatcher = CreateFrame("Button", nil, UIParent)
menuCatcher:SetAllPoints(UIParent)
menuCatcher:SetFrameStrata("TOOLTIP")
menuCatcher:Hide()
contextMenu:SetFrameLevel(menuCatcher:GetFrameLevel() + 1)

local function HideStatusContextMenu()
    contextMenu:Hide()
    menuCatcher:Hide()
end
menuCatcher:SetScript("OnClick", HideStatusContextMenu)

local function AddMenuButton(index)
    local btn = CreateFrame("Button", nil, contextMenu)
    btn:SetSize(122, 20)
    btn:SetPoint("TOP", 0, -4 - (index - 1) * 22)

    local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.15)
    btn:SetHighlightTexture(highlight)

    local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 4, 0)
    btn.text = text
    return btn
end

local smallerMenuItem = AddMenuButton(1)
smallerMenuItem.text:SetText("Smaller")
smallerMenuItem:SetScript("OnClick", function() NudgeStatusWindowScale(-SCALE_STEP) end)

local largerMenuItem = AddMenuButton(2)
largerMenuItem.text:SetText("Larger")
largerMenuItem:SetScript("OnClick", function() NudgeStatusWindowScale(SCALE_STEP) end)

local lockMenuItem = AddMenuButton(3)
lockMenuItem:SetScript("OnClick", function()
    local db = PaladinSealAlertDB
    if db then db.statusWindowLocked = not db.statusWindowLocked end
    HideStatusContextMenu()
end)

local settingsMenuItem = AddMenuButton(4)
settingsMenuItem.text:SetText("Advanced settings...")
settingsMenuItem:SetScript("OnClick", function()
    ns.OpenOptions()
    HideStatusContextMenu()
end)

local hideMenuItem = AddMenuButton(5)
hideMenuItem.text:SetText("Hide")
hideMenuItem:SetScript("OnClick", function()
    HideStatusContextMenu()
    HideStatusWindow()
end)

local minimalMenuItem = AddMenuButton(6)
minimalMenuItem:SetScript("OnClick", function()
    local db = PaladinSealAlertDB
    if db then db.statusWindowMinimal = not db.statusWindowMinimal end
    ns.ApplyStatusWindowChrome()
    HideStatusContextMenu()
end)

local function ShowStatusContextMenu()
    local db = PaladinSealAlertDB
    lockMenuItem.text:SetText(db and db.statusWindowLocked and "Unlock position" or "Lock position")
    minimalMenuItem.text:SetText(db and db.statusWindowMinimal and "Normal look" or "Minimal look")

    -- Anchored to the window itself (which is already clamped to the
    -- screen) instead of the cursor, so it can't end up off-screen when the
    -- window sits near a screen edge.
    contextMenu:ClearAllPoints()
    contextMenu:SetPoint("TOP", statusWindow, "TOP", 0, -4)
    contextMenu:Show()
    menuCatcher:Show()
end

-- Right-click anywhere on the window opens the context menu above. Shared
-- by the window background, the party rows, and the combat row below —
-- they're separate mouse-enabled frames, so each needs its own hookup.
function ns.OnRightClickOpenMenu(self, button)
    if button == "RightButton" then
        ShowStatusContextMenu()
    end
end
statusWindow:SetScript("OnMouseUp", ns.OnRightClickOpenMenu)

function ns.RefreshStatusWindowVisibility()
    local db = PaladinSealAlertDB
    if not db then return end
    -- Party Blessing tracking means nothing on other classes — keep the
    -- window out of the way on alts even though the addon is enabled.
    local isPaladin = ns.IsPlayerPaladin()
    -- In a BG/arena, only party Blessing tracking is paused (see PvP.lua)
    -- — Seal/RF/Aura keep going, so the window stays up for those instead
    -- of disappearing outright.
    RunOutOfCombat("visibility", function()
        if db.showStatusWindow and isPaladin then
            statusWindow:Show()
            ns.RefreshStatusWindow()
        else
            statusWindow:Hide()
        end
    end)
end

function ns.ApplyStatusWindowScale()
    local db = PaladinSealAlertDB
    if not db then return end
    RunOutOfCombat("scale", function()
        statusWindow:SetScale(db.statusWindowScale or 1.0)
    end)
end

local statusWindowInit = CreateFrame("Frame")
statusWindowInit:RegisterEvent("PLAYER_LOGIN")
statusWindowInit:SetScript("OnEvent", function()
    local db = PaladinSealAlertDB
    if not db then return end
    RunOutOfCombat("position", function()
        if db.statusWindowPoint and db.statusWindowX and db.statusWindowY then
            statusWindow:ClearAllPoints()
            statusWindow:SetPoint(db.statusWindowPoint, UIParent, db.statusWindowRelPoint or db.statusWindowPoint, db.statusWindowX, db.statusWindowY)
        end
    end)
    ns.ApplyStatusWindowScale()
    ns.ApplyStatusWindowChrome()
    ns.RefreshStatusWindowVisibility()
    -- The rows were built at load time (StatusDisplay.lua), before saved settings existed, so
    -- they still carry the default Kings/Might/Wisdom bindings — apply the
    -- player's own choices now.
    ns.RefreshBlessingBindings()
end)
