-- Sealkeeper: Forever — the options panel (Settings > AddOns).

local _, ns = ...

local panel = CreateFrame("Frame", "PaladinSealAlertOptionsPanel", UIParent)
panel.name = "Sealkeeper: Forever"
panel:SetSize(760, 600)
panel:Hide()

-- There's more here than fits the Options window, so it scrolls.
local scrollFrame = CreateFrame("ScrollFrame", "PaladinSealAlertScrollFrame", panel, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", 0, -4)
scrollFrame:SetPoint("BOTTOMRIGHT", -28, 4)

local content = CreateFrame("Frame", "PaladinSealAlertScrollContent", scrollFrame)
content:SetSize(700, 1)
scrollFrame:SetScrollChild(content)

-- If something outside the panel changes a setting (e.g. the status window's
-- own Close button), a widget can go stale and show the wrong value. Every
-- Add* helper below registers a re-sync closure here, replayed on each show.
local refreshCallbacks = {}

local function RefreshAllWidgets()
    for _, refresh in ipairs(refreshCallbacks) do
        refresh()
    end
end

local function AddCheckbox(parent, labelText, x, y, getFunc, setFunc)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    cb.Text:SetText(labelText)
    cb:SetChecked(getFunc())
    cb:SetScript("OnClick", function(self)
        setFunc(self:GetChecked() and true or false)
    end)
    table.insert(refreshCallbacks, function() cb:SetChecked(getFunc()) end)
    return cb
end

local function AddEditBox(parent, labelText, x, y, width, getFunc, setFunc)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(labelText)

    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetPoint("TOPLEFT", x + 10, y - 18)
    box:SetAutoFocus(false)
    box:SetText(tostring(getFunc()))
    box:SetScript("OnEnterPressed", function(self)
        setFunc(self:GetText())
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(getFunc()))
        self:ClearFocus()
    end)
    -- Also commit on losing focus — otherwise clicking away loses the edit.
    box:SetScript("OnEditFocusLost", function(self)
        setFunc(self:GetText())
    end)
    table.insert(refreshCallbacks, function()
        if not box:HasFocus() then box:SetText(tostring(getFunc())) end
    end)
    return box
end

local function AddSlider(parent, labelText, x, y, minVal, maxVal, step, getFunc, setFunc)
    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", x, y)
    slider:SetWidth(220)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    if slider.Low then slider.Low:SetText(tostring(minVal)) end
    if slider.High then slider.High:SetText(tostring(maxVal)) end

    -- Show the current value in the label — the template itself only shows
    -- min/max, so you otherwise can't tell what you've actually picked.
    local function UpdateLabel(value)
        if not slider.Text then return end
        local shown = (step < 1) and string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
            or tostring(math.floor(value + 0.5))
        slider.Text:SetText(labelText .. ": |cffffffff" .. shown .. "|r")
    end

    slider:SetValue(getFunc())
    UpdateLabel(getFunc())
    slider:SetScript("OnValueChanged", function(self, value)
        setFunc(value)
        UpdateLabel(value)
    end)
    table.insert(refreshCallbacks, function()
        slider:SetValue(getFunc())
        UpdateLabel(getFunc())
    end)
    return slider
end

local SOUND_PRESET_LABELS = {
    raidwarning = "Raid Warning",
    readycheck  = "Ready Check",
    alarm       = "Alarm Clock 3",
    alarm2      = "Alarm Clock 2",
    alarm1      = "Alarm Clock 1",
    whisper     = "Whisper Ding",
    pvpqueue    = "PvP Queue Pop",
    epicloot    = "Epic Loot Toast",
}

-- A dropdown built from plain Frames/Buttons/Textures — never Blizzard's
-- UIDropDownMenuTemplate, which taints the addon on this client and breaks
-- aura reads ("Auras cannot be accessed when secret while tainted").
local openDropdownList = nil

local function CloseOpenDropdown()
    if openDropdownList then
        openDropdownList:Hide()
        openDropdownList = nil
    end
end

local function AddDropdown(parent, labelText, x, y, width, items, itemLabels, getFunc, setFunc)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(labelText)

    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetPoint("TOPLEFT", x, y - 18)

    local arrow = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")

    local function Refresh()
        local current = getFunc()
        button:SetText((itemLabels and itemLabels[current]) or current)
    end

    local list = CreateFrame("Frame", nil, button, "BackdropTemplate")
    list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    list:SetSize(width, 8 + #items * 20)
    list:SetFrameStrata("TOOLTIP")
    if list.SetBackdrop then
        list:SetBackdrop(ns.TOOLTIP_BACKDROP)
        list:SetBackdropColor(0, 0, 0, 0.95)
    end
    list:Hide()

    for i, key in ipairs(items) do
        local rowBtn = CreateFrame("Button", nil, list)
        rowBtn:SetSize(width - 8, 20)
        rowBtn:SetPoint("TOP", 0, -4 - (i - 1) * 20)

        local rowHighlight = rowBtn:CreateTexture(nil, "HIGHLIGHT")
        rowHighlight:SetAllPoints()
        rowHighlight:SetColorTexture(1, 1, 1, 0.15)
        rowBtn:SetHighlightTexture(rowHighlight)

        local rowText = rowBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rowText:SetPoint("LEFT", 4, 0)
        rowText:SetText((itemLabels and itemLabels[key]) or key)

        rowBtn:SetScript("OnClick", function()
            setFunc(key)
            Refresh()
            CloseOpenDropdown()
        end)
    end

    button:SetScript("OnClick", function()
        if openDropdownList == list then
            CloseOpenDropdown()
        else
            CloseOpenDropdown()
            list:Show()
            openDropdownList = list
        end
    end)

    Refresh()
    button.Refresh = Refresh
    return button
end

-- RGB + size sliders with a live preview swatch, reused for both the seal
-- and group popups so each can be styled independently.
local function AddColorSizeControls(parent, x, y, colorKeyPrefix, sizeKey, labelText)
    local db = PaladinSealAlertDB

    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(labelText)

    local swatch = parent:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(20, 20)
    swatch:SetPoint("LEFT", label, "RIGHT", 10, 0)
    swatch:SetColorTexture(db[colorKeyPrefix .. "R"], db[colorKeyPrefix .. "G"], db[colorKeyPrefix .. "B"])

    local function Refresh()
        swatch:SetColorTexture(db[colorKeyPrefix .. "R"], db[colorKeyPrefix .. "G"], db[colorKeyPrefix .. "B"])
        ns.ApplyTextStyle()
    end

    AddSlider(parent, "Red", x, y - 30, 0, 1, 0.05,
        function() return db[colorKeyPrefix .. "R"] end,
        function(v) db[colorKeyPrefix .. "R"] = v; Refresh() end)

    AddSlider(parent, "Green", x + 260, y - 30, 0, 1, 0.05,
        function() return db[colorKeyPrefix .. "G"] end,
        function(v) db[colorKeyPrefix .. "G"] = v; Refresh() end)

    AddSlider(parent, "Blue", x, y - 80, 0, 1, 0.05,
        function() return db[colorKeyPrefix .. "B"] end,
        function(v) db[colorKeyPrefix .. "B"] = v; Refresh() end)

    AddSlider(parent, "Text size", x + 260, y - 80, 12, 40, 1,
        function() return db[sizeKey] end,
        function(v) db[sizeKey] = v; Refresh() end)

    return y - 130 -- next free y
end

-- Preset + channel + volume, shared by the seal and group alert sections
-- instead of copy-pasting each block. Presets are all built-in game sounds
-- (SOUNDKIT) — external audio files aren't supported, since PlaySoundFile
-- on a real external file is silently broken on this beta client.
local function AddSoundControls(y, presetKey, channelKey, volumeKey)
    local db = PaladinSealAlertDB

    AddDropdown(content, "Sound preset:", 20, y, 190,
        ns.SOUND_PRESET_ORDER, SOUND_PRESET_LABELS,
        function() return db[presetKey] end,
        function(v) db[presetKey] = v end)

    AddDropdown(content, "Sound channel:", 300, y, 150, ns.SOUND_CHANNELS, nil,
        function() return db[channelKey] end,
        function(v) db[channelKey] = v end)
    y = y - 56

    AddSlider(content, "Volume", 20, y, 0, 100, 5,
        function() return db[volumeKey] end,
        function(v) db[volumeKey] = v end)
    y = y - 50

    return y
end

-- A test-alert button; chains off `anchorFrame`'s right edge when given, or
-- else sits at an absolute (x, y). kind: "seal", "rf", "aura" or "group".
local function AddTestButton(width, text, kind, anchorFrame, x, y)
    local btn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    btn:SetSize(width, 24)
    if anchorFrame then
        btn:SetPoint("LEFT", anchorFrame, "RIGHT", 10, 0)
    else
        btn:SetPoint("TOPLEFT", x, y)
    end
    btn:SetText(text)
    btn:SetScript("OnClick", function()
        ns.TriggerTestAlert(kind)
    end)
    return btn
end

local function BuildPanel()
    local db = PaladinSealAlertDB
    local y = -16

    local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, y)
    title:SetText("Sealkeeper: Forever")
    y = y - 24

    local subtitle = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", 16, y)
    subtitle:SetText("Alerts you when your Seal, Righteous Fury or Aura drops, or a party member's Blessing falls off")
    y = y - 34

    AddCheckbox(content, "Sound", 20, y, function() return db.enableSound end, function(v) db.enableSound = v end)
    y = y - 26
    AddCheckbox(content, "Popup text", 20, y, function() return db.enablePopup end, function(v) db.enablePopup = v end)
    y = y - 26
    AddCheckbox(content, "Debug messages", 20, y, function() return db.debug end, function(v) db.debug = v end)
    y = y - 26
    AddCheckbox(content, "Track Righteous Fury", 20, y,
        function() return db.enableRighteousFuryWatch end,
        function(v) db.enableRighteousFuryWatch = v end)
    y = y - 26
    AddCheckbox(content, "Track Paladin Aura (Devotion, etc.)", 20, y,
        function() return db.enableAuraWatch end,
        function(v) db.enableAuraWatch = v end)
    y = y - 26
    AddCheckbox(content, "Pause in battlegrounds and arenas (buff data is hidden there)", 20, y,
        function() return db.disableInPvP end,
        function(v)
            db.disableInPvP = v
            ns.UpdatePvPSuspension()
        end)
    y = y - 26
    AddCheckbox(content, "Show status window (who lacks a Blessing / Righteous Fury up)", 20, y,
        function() return db.showStatusWindow end,
        function(v)
            db.showStatusWindow = v
            ns.RefreshStatusWindowVisibility()
        end)
    y = y - 46

    AddSlider(content, "Status window size", 20, y, 0.6, 1.6, 0.05,
        function() return db.statusWindowScale end,
        function(v)
            db.statusWindowScale = v
            ns.ApplyStatusWindowScale()
        end)
    y = y - 40

    AddCheckbox(content, "Use icons instead of text labels (RF/Aura badges)", 20, y,
        function() return db.statusIconLabels end,
        function(v) db.statusIconLabels = v end)
    y = y - 26

    AddCheckbox(content, "Lock status window position", 20, y,
        function() return db.statusWindowLocked end,
        function(v) db.statusWindowLocked = v end)
    y = y - 26

    AddCheckbox(content, "Minimal look (hide title and close button)", 20, y,
        function() return db.statusWindowMinimal end,
        function(v)
            db.statusWindowMinimal = v
            ns.ApplyStatusWindowChrome()
        end)
    y = y - 40

    local blessingTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    blessingTitle:SetPoint("TOPLEFT", 20, y)
    blessingTitle:SetText("Click-to-Blessing (clicking a party row)")
    y = y - 24

    local BLESSING_LABELS = {}
    for key, spellName in pairs(ns.BLESSING_SPELLS) do
        BLESSING_LABELS[key] = spellName:gsub("^Blessing of ", "")
    end
    local blessingOrder = ns.BLESSING_ORDER

    local BLESSING_CLICK_SLOTS = {
        { label = "Click:",       x = 20,  dbKey = "blessingPlainKey" },
        { label = "Ctrl-click:",  x = 160, dbKey = "blessingCtrlKey" },
        { label = "Shift-click:", x = 300, dbKey = "blessingShiftKey" },
    }
    for _, slot in ipairs(BLESSING_CLICK_SLOTS) do
        AddDropdown(content, slot.label, slot.x, y, 110, blessingOrder, BLESSING_LABELS,
            function() return db[slot.dbKey] end,
            function(v)
                db[slot.dbKey] = v
                ns.RefreshBlessingBindings()
            end)
    end
    y = y - 56

    -- ---- Seal / self alert sound ----
    local sealSoundTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    sealSoundTitle:SetPoint("TOPLEFT", 20, y)
    sealSoundTitle:SetText("Seal / Righteous Fury Alert")
    y = y - 30

    y = AddSoundControls(y, "soundPreset", "soundChannel", "soundVolume")

    AddSlider(content, "Warn early (sec, 0 = off)", 20, y, 0, 10, 1,
        function() return db.warnBeforeSeconds end,
        function(v) db.warnBeforeSeconds = v end)
    AddSlider(content, "Popup duration (sec)", 300, y, 1, 8, 1,
        function() return db.popupDuration end,
        function(v) db.popupDuration = v end)
    y = y - 50

    AddSlider(content, "Alert throttle (sec, 0 = off) — guards against lag-flicker spam", 20, y, 0, 5, 0.5,
        function() return db.alertThrottleSeconds end,
        function(v) db.alertThrottleSeconds = v end)
    y = y - 50

    y = AddColorSizeControls(content, 20, y, "textColor", "textSize", "Popup color & size:")

    AddEditBox(content, "Text: seal expired", 20, y, 400,
        function() return db.msgExpired end,
        function(v) db.msgExpired = v end)
    y = y - 42

    AddEditBox(content, "Text: seal expiring soon", 20, y, 400,
        function() return db.msgWarning end,
        function(v) db.msgWarning = v end)
    y = y - 42

    AddEditBox(content, "Text: Righteous Fury expired", 20, y, 400,
        function() return db.msgRFExpired end,
        function(v) db.msgRFExpired = v end)
    y = y - 42

    AddEditBox(content, "Text: Righteous Fury expiring soon", 20, y, 400,
        function() return db.msgRFWarning end,
        function(v) db.msgRFWarning = v end)
    y = y - 42

    AddEditBox(content, "Text: Aura not active", 20, y, 400,
        function() return db.msgAuraExpired end,
        function(v) db.msgAuraExpired = v end)
    y = y - 44

    local testButton = AddTestButton(100, "Test Seal", "seal", nil, 20, y)
    local testRFButton = AddTestButton(140, "Test Righteous Fury", "rf", testButton)
    AddTestButton(100, "Test Aura", "aura", testRFButton)
    y = y - 50

    -- ---- Divider ----
    local divider = content:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.15)
    divider:SetPoint("TOPLEFT", 20, y)
    divider:SetSize(660, 1)
    y = y - 30

    -- ---- Group Blessing Watch (player + party1-4) — its own sound and
    -- popup style so it's clearly distinguishable from the seal/RF alert.
    local groupTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    groupTitle:SetPoint("TOPLEFT", 20, y)
    groupTitle:SetText("Group Blessing Watch (party)")
    y = y - 30

    AddCheckbox(content, "Track party members' Blessings", 20, y,
        function() return db.enableGroupBlessingWatch end,
        function(v) db.enableGroupBlessingWatch = v end)
    y = y - 46

    AddSlider(content, "Warn early (sec, 0 = off)", 20, y, 0, 60, 5,
        function() return db.groupWarnBeforeSeconds end,
        function(v) db.groupWarnBeforeSeconds = v end)
    AddSlider(content, "Popup duration (sec)", 300, y, 1, 8, 1,
        function() return db.groupPopupDuration end,
        function(v) db.groupPopupDuration = v end)
    y = y - 50

    y = AddSoundControls(y, "groupSoundPreset", "groupSoundChannel", "groupSoundVolume")

    y = AddColorSizeControls(content, 20, y, "groupTextColor", "groupTextSize", "Group popup color & size:")

    AddEditBox(content, "Group text: blessing expired ({name} = player)", 20, y, 400,
        function() return db.msgGroupExpired end,
        function(v) db.msgGroupExpired = v end)
    y = y - 42

    AddEditBox(content, "Group text: blessing expiring ({name} = player)", 20, y, 400,
        function() return db.msgGroupWarning end,
        function(v) db.msgGroupWarning = v end)
    y = y - 40

    local groupNote = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    groupNote:SetPoint("TOPLEFT", 20, y)
    groupNote:SetWidth(660)
    groupNote:SetJustifyH("LEFT")
    groupNote:SetText("Watches your Blessings on yourself and party1-4. "
        .. "Members who are dead, offline or out of sight are skipped instead of reported as unbuffed.")
    y = y - 30

    AddTestButton(160, "Test Group Alert", "group", nil, 20, y)
    y = y - 40

    content:SetHeight(-y + 20)
end

panel:SetScript("OnShow", RefreshAllWidgets)
panel:SetScript("OnHide", CloseOpenDropdown)

local built = false

local function EnsureBuiltAndRegistered()
    if built then return end
    BuildPanel()
    built = true

    if Settings and Settings.RegisterCanvasLayoutCategory then
        pcall(function()
            local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
            Settings.RegisterAddOnCategory(category)
            panel.category = category
            panel.registered = true
        end)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        panel.registeredLegacy = true
    end
end

function ns.OpenOptions()
    EnsureBuiltAndRegistered()

    -- This client wants the numeric category ID here — passing the category
    -- object or the name string both throw "bad argument #1 ... out of range".
    if panel.registered and Settings and Settings.OpenToCategory and panel.category then
        Settings.OpenToCategory(panel.category.ID or panel.category)
        return
    end

    if panel.registeredLegacy and InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        return
    end

    panel:Show()
end

-- Re-applies every setting that has a visible effect — used after
-- "/sealalert reset" so nothing waits for a /reload.
function ns.ApplyAllSettings()
    ns.ApplyTextStyle()
    ns.ApplyStatusWindowScale()
    ns.ApplyStatusWindowChrome()
    ns.RefreshStatusWindowVisibility()
    ns.RefreshBlessingBindings()
    RefreshAllWidgets()
end

local optionsInit = CreateFrame("Frame")
optionsInit:RegisterEvent("PLAYER_LOGIN")
optionsInit:SetScript("OnEvent", function()
    if PaladinSealAlertDB then
        EnsureBuiltAndRegistered()
    end
end)
