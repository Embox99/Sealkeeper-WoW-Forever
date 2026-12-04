-- Sealkeeper: Forever — popup banners. Two separate ones (Seal/RF/Aura vs.
-- party Blessing), each with its own color/size/position, so they're easy
-- to tell apart at a glance.

local _, ns = ...

local function CreatePopup(frameName, yOffset, colorKey, sizeKey, defaultColor, defaultSize)
    local popup = CreateFrame("Frame", frameName, UIParent)
    popup:SetSize(320, 50)
    popup:SetPoint("TOP", UIParent, "TOP", 0, yOffset)
    popup:SetFrameStrata("HIGH")
    popup:Hide()

    local text = popup:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER")
    popup.text = text

    local function ApplyTextStyle()
        local db = PaladinSealAlertDB
        local size = (db and db[sizeKey]) or defaultSize
        local r = (db and db[colorKey .. "R"]) or defaultColor.r
        local g = (db and db[colorKey .. "G"]) or defaultColor.g
        local b = (db and db[colorKey .. "B"]) or defaultColor.b

        ns.SetFontSafe(text, size, "GameFontNormalLarge")
        text:SetTextColor(r, g, b)
    end
    ApplyTextStyle()
    popup.ApplyTextStyle = ApplyTextStyle

    local pop = popup:CreateAnimationGroup()
    local scaleUp = pop:CreateAnimation("Scale")
    scaleUp:SetScale(1.25, 1.25)
    scaleUp:SetDuration(0.12)
    scaleUp:SetOrder(1)
    local scaleDown = pop:CreateAnimation("Scale")
    scaleDown:SetScale(0.8, 0.8)
    scaleDown:SetDuration(0.12)
    scaleDown:SetOrder(2)

    local hideTimer = nil

    function popup.ShowMessage(message, duration)
        ApplyTextStyle()
        popup.text:SetText(message)
        popup:SetAlpha(1)
        popup:Show()
        pop:Stop()
        pop:Play()

        if hideTimer then
            hideTimer:Cancel()
        end
        hideTimer = C_Timer.NewTimer(duration or 3, function()
            UIFrameFadeOut(popup, 0.6, popup:GetAlpha(), 0)
            C_Timer.After(0.6, function() popup:Hide() end)
        end)
    end

    return popup
end

local sealPopup = CreatePopup("PaladinSealAlertPopup", -150, "textColor", "textSize", { r = 1, g = 0.15, b = 0.15 }, 20)
local groupPopup = CreatePopup("PaladinSealAlertGroupPopup", -220, "groupTextColor", "groupTextSize", { r = 0.3, g = 0.6, b = 1 }, 18)

function ns.ShowPopup(message, duration)
    sealPopup.ShowMessage(message, duration)
end

function ns.ShowGroupPopup(message, duration)
    groupPopup.ShowMessage(message, duration)
end

function ns.ApplyTextStyle()
    sealPopup.ApplyTextStyle()
    groupPopup.ApplyTextStyle()
end
