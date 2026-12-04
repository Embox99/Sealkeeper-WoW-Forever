-- Sealkeeper: Forever — Addon Compartment (the addon menu button by the
-- minimap), wired up through the AddonCompartmentFunc* lines in the TOC,
-- no library needed. These three have to stay global: the TOC names them.
-- Left click opens the settings, right click shows/hides the status window.

local _, ns = ...

function PaladinSealAlert_OnAddonCompartmentClick(addonName, mouseButton)
    local db = PaladinSealAlertDB
    if mouseButton == "RightButton" and db then
        db.showStatusWindow = not db.showStatusWindow
        ns.RefreshStatusWindowVisibility()
    else
        ns.OpenOptions()
    end
end

function PaladinSealAlert_OnAddonCompartmentEnter(addonName, menuButtonFrame)
    GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
    GameTooltip:SetText("Sealkeeper: Forever")
    GameTooltip:AddLine("Left-click: open settings", 1, 1, 1)
    GameTooltip:AddLine("Right-click: show/hide status window", 1, 1, 1)
    GameTooltip:Show()
end

function PaladinSealAlert_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
