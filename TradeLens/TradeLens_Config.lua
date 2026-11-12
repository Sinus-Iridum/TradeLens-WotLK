-- TradeLens configuration GUI, global profile manager, and master enable switch (WoW 3.3.5a).
-- Visual style follows the classic WoW/ButtonForge-style control language:
-- native dropdowns, readable inset edit boxes, consistent button sizing and grouped sections.

local TL = TradeLens
local Config = {}
TL.ConfigUI = Config

local CONFIG_WIDTH = 620
local CONFIG_HEIGHT = 570
local WINDOW_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
local CARD_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function CreateText(parent, text, x, y, width, height, font, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetHeight(height)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetText(text or "")
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    return fs
end

local function CreateButton(parent, text, x, y, width, height, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetWidth(width)
    button:SetHeight(height)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function CreateCard(parent, x, y, width, height)
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    card:SetSize(width, height)
    card:SetBackdrop(CARD_BACKDROP)
    card:SetBackdropColor(0.025, 0.035, 0.052, 0.90)
    card:SetBackdropBorderColor(0.24, 0.34, 0.44, 0.90)
    return card
end

local function CreateEditBox(parent, x, y, width, initialText, maxLetters, justify)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetWidth(width)
    box:SetHeight(26)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters or 24)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetJustifyH(justify or "LEFT")
    box:SetFontObject(GameFontHighlight)
    box:SetText(initialText or "")
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    return box
end

-- Numeric controls use ButtonForge's plain EditBox + explicit backdrop pattern.
-- InputBoxTemplate's left/middle/right textures can appear clipped or tiny in
-- translucent WotLK panels, so these fields use a full-width inset border and
-- the same black background / grey border / gold focus treatment as BF's
-- Subprofile name field. Keep this separate so the profile-name field retains
-- its existing text-input behavior.
local function CreateNumericEditBox(parent, x, y, width, initialText, maxLetters, justify)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetWidth(width or 80)
    box:SetHeight(22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters or 8)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetTextColor(1, 1, 1)
    box:SetTextInsets(7, 7, 2, 0)
    box:SetJustifyH(justify or "CENTER")
    box:SetMultiLine(false)
    box:EnableMouse(true)
    box:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
    box:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 }
    })
    box:SetBackdropColor(0, 0, 0, 0.92)
    box:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(1, 0.82, 0, 1)
        self:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
        self:HighlightText(0, 0)
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetText(initialText or "")
    return box
end

local function CreateCheck(parent, label, x, y, key, width)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    check:SetSize(24, 24)
    check.label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.label:SetWidth(width or 220)
    check.label:SetHeight(22)
    check.label:SetJustifyH("LEFT")
    check.label:SetText(label)
    check:SetScript("OnClick", function(self)
        TL:UpdateSetting(key, self:GetChecked() and true or false)
    end)
    return check
end

local function CreateSeparator(parent, y, width)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    line:SetSize(width or CONFIG_WIDTH - 32, 1)
    line:SetVertexColor(0.42, 0.48, 0.55, 0.55)
    return line
end

local function SetModeButton(button, active, label)
    if active then button:SetText(label .. "  [ACTIVE]")
    else button:SetText(label) end
end

if StaticPopupDialogs then
    StaticPopupDialogs["TRADELENS_DELETE_PROFILE"] = {
        text = "Delete the TradeLens profile '%s'? This cannot be undone.",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function(self)
            if self.data then TL:DeleteProfile(self.data) end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs["TRADELENS_RESET_PROFILE"] = {
        text = "Reset all settings in the active TradeLens profile to defaults?",
        button1 = ACCEPT or "Accept",
        button2 = CANCEL or "Cancel",
        OnAccept = function() TL:ResetActiveProfile() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

function Config:Create()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "TradeLensConfigFrame", UIParent)
    frame:SetSize(CONFIG_WIDTH, CONFIG_HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:SetBackdrop(WINDOW_BACKDROP)
    frame:SetBackdropColor(0.035, 0.045, 0.065, 0.99)
    frame:SetBackdropBorderColor(0.36, 0.48, 0.62, 1)
    if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:Hide()

    frame.title = CreateText(frame, "TradeLens", 22, -16, 390, 26, "GameFontNormalLarge", {1.00, 0.82, 0.12})
    frame.subtitle = CreateText(frame, "Configuration  |  Global settings shared by every character", 23, -42, 355, 18, "GameFontDisableSmall")
    frame.enabledCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.enabledCheck:SetPoint("TOPLEFT", frame, "TOPLEFT", 390, -31)
    frame.enabledCheck:SetSize(24, 24)
    frame.enabledCheck.label = frame.enabledCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.enabledCheck.label:SetPoint("LEFT", frame.enabledCheck, "RIGHT", 2, 0)
    frame.enabledCheck.label:SetWidth(145)
    frame.enabledCheck.label:SetText("TradeLens enabled")
    frame.enabledCheck:SetScript("OnClick", function(self)
        TL:SetEnabled(self:GetChecked() and true or false)
    end)
    frame.closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    frame.closeButton:SetScript("OnClick", function() frame:Hide() end)
    CreateSeparator(frame, -59, CONFIG_WIDTH - 36)

    -- PROFILE CARD
    frame.profileCard = CreateCard(frame, 18, -68, CONFIG_WIDTH - 36, 124)
    CreateText(frame.profileCard, "PROFILES", 14, -10, 200, 18, "GameFontNormalLarge", {1.00, 0.82, 0.12})
    CreateText(frame.profileCard, "Active profile", 16, -34, 82, 18, "GameFontHighlightSmall")
    frame.profileDropdown = CreateFrame("Frame", "TradeLensProfileDropdown", frame.profileCard, "UIDropDownMenuTemplate")
    frame.profileDropdown:SetPoint("TOPLEFT", frame.profileCard, "TOPLEFT", 88, -24)
    UIDropDownMenu_SetWidth(frame.profileDropdown, 200)
    UIDropDownMenu_JustifyText(frame.profileDropdown, "LEFT")
    UIDropDownMenu_Initialize(frame.profileDropdown, function(dropdown, level)
        if level ~= 1 then return end
        local names = TL:GetProfileNames()
        local index
        for index = 1, table.getn(names) do
            local profileName = names[index]
            local info = UIDropDownMenu_CreateInfo()
            info.text = profileName
            info.value = profileName
            info.checked = profileName == TL:GetActiveProfileName()
            info.func = function()
                TL:SelectProfile(profileName)
                UIDropDownMenu_SetSelectedValue(frame.profileDropdown, profileName)
                UIDropDownMenu_SetText(frame.profileDropdown, profileName)
                Config:Refresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    CreateText(frame.profileCard, "New / rename profile name", 16, -65, 190, 17, "GameFontHighlightSmall")
    frame.profileNameBox = CreateEditBox(frame.profileCard, 16, -82, 196, "", 24, "LEFT")
    frame.newButton = CreateButton(frame.profileCard, "New", 226, -82, 62, 25, function()
        local name = frame.profileNameBox:GetText()
        if TL:CreateProfile(name, false) then frame.profileNameBox:SetText("") end
    end)
    frame.copyButton = CreateButton(frame.profileCard, "Copy", 292, -82, 62, 25, function()
        local name = frame.profileNameBox:GetText()
        if TL:CreateProfile(name, true) then frame.profileNameBox:SetText("") end
    end)
    frame.renameButton = CreateButton(frame.profileCard, "Rename", 358, -82, 72, 25, function()
        local name = frame.profileNameBox:GetText()
        if TL:RenameActiveProfile(name) then frame.profileNameBox:SetText("") end
    end)
    frame.deleteButton = CreateButton(frame.profileCard, "Delete", 434, -82, 72, 25, function()
        local active = TL:GetActiveProfileName()
        if active == "Default" then
            TL:Print("The Default profile cannot be deleted.")
        elseif StaticPopup_Show then
            StaticPopup_Show("TRADELENS_DELETE_PROFILE", active, nil, active)
        else
            TL:DeleteProfile(active)
        end
    end)
    frame.resetButton = CreateButton(frame.profileCard, "Reset", 510, -82, 72, 25, function()
        if StaticPopup_Show then StaticPopup_Show("TRADELENS_RESET_PROFILE")
        else TL:ResetActiveProfile() end
    end)

    -- SAFETY CARD
    frame.safetyCard = CreateCard(frame, 18, -200, CONFIG_WIDTH - 36, 194)
    CreateText(frame.safetyCard, "TRADE SAFETY & DISPLAY", 14, -10, 330, 18, "GameFontNormalLarge", {1.00, 0.82, 0.12})
    frame.infoModeButton = CreateButton(frame.safetyCard, "Informational", 16, -34, 258, 25, function()
        TL:ToggleMode("info")
    end)
    frame.reviewModeButton = CreateButton(frame.safetyCard, "Review Confirmation", 292, -34, 258, 25, function()
        TL:ToggleMode("review")
    end)
    frame.infoModeDescription = CreateText(frame.safetyCard, "Prominent alert auto-clears after 5 seconds. History remains available.", 20, -63, 250, 28, "GameFontDisableSmall")
    frame.reviewModeDescription = CreateText(frame.safetyCard, "Alert stays until you acknowledge it. A new change resets review.", 296, -63, 250, 28, "GameFontDisableSmall")
    frame.soundCheck = CreateCheck(frame.safetyCard, "Alert sound", 14, -96, "sound", 225)
    frame.historyCheck = CreateCheck(frame.safetyCard, "Show change history", 14, -124, "showHistory", 225)
    frame.ignoreOwnChangesCheck = CreateCheck(frame.safetyCard, "Ignore your own changes", 14, -152, "ignoreOwnChanges", 225)
    frame.compactCheck = CreateCheck(frame.safetyCard, "Compact slot rows (all 6 shown)", 292, -96, "compactSummary", 250)
    frame.strongWarningsCheck = CreateCheck(frame.safetyCard, "High-contrast warnings", 292, -124, "strongWarnings", 250)
    frame.ownChangesHelp = CreateText(frame.safetyCard, "When enabled, your item/gold changes won't create alerts; partner changes still will.", 318, -151, 225, 30, "GameFontDisableSmall")

    -- LAYOUT CARD
    frame.layoutCard = CreateCard(frame, 18, -402, CONFIG_WIDTH - 36, 112)
    CreateText(frame.layoutCard, "PANEL LAYOUT & HISTORY", 14, -10, 330, 18, "GameFontNormalLarge", {1.00, 0.82, 0.12})

    CreateText(frame.layoutCard, "Scale", 16, -36, 100, 16, "GameFontHighlightSmall")
    frame.scaleBox = CreateNumericEditBox(frame.layoutCard, 16, -53, 80, "1.00", 5, "CENTER")
    CreateText(frame.layoutCard, "Horizontal offset", 112, -36, 100, 16, "GameFontHighlightSmall")
    frame.offsetXBox = CreateNumericEditBox(frame.layoutCard, 112, -53, 80, "8", 5, "CENTER")
    CreateText(frame.layoutCard, "Vertical offset", 208, -36, 100, 16, "GameFontHighlightSmall")
    frame.offsetYBox = CreateNumericEditBox(frame.layoutCard, 208, -53, 80, "0", 5, "CENTER")
    CreateText(frame.layoutCard, "History batches", 304, -36, 110, 16, "GameFontHighlightSmall")
    frame.historyLimitBox = CreateNumericEditBox(frame.layoutCard, 304, -53, 80, "40", 3, "CENTER")
    frame.applyLayoutButton = CreateButton(frame.layoutCard, "Apply", 400, -52, 78, 27, function()
        Config:ApplyLayoutInputs()
    end)
    frame.resetLayoutButton = CreateButton(frame.layoutCard, "Reset layout", 484, -52, 94, 27, function()
        TL:UpdateSetting("panelScale", 1.00)
        TL:UpdateSetting("panelOffsetX", 8)
        TL:UpdateSetting("panelOffsetY", 0)
        TL:UpdateSetting("panelLocked", false)
        frame.scaleBox:SetText("1.00")
        frame.offsetXBox:SetText("8")
        frame.offsetYBox:SetText("0")
    end)
    frame.panelLockCheck = CreateCheck(frame.layoutCard, "Lock panel position", 16, -81, "panelLocked", 230)

    frame.footer = CreateText(frame, "Settings save automatically. Review mode cannot lock Blizzard's Accept button.", 22, -536, 375, 24, "GameFontDisableSmall")
    frame.ledgerButton = CreateButton(frame, "Open Trade Ledger", 424, -535, 166, 25, function()
        TL:OpenLedger()
    end)

    self.frame = frame
    self:Refresh()
    return frame
end

function Config:ApplyLayoutInputs()
    local frame = self.frame
    local scale = tonumber(frame.scaleBox:GetText())
    local offsetX = tonumber(frame.offsetXBox:GetText())
    local offsetY = tonumber(frame.offsetYBox:GetText())
    local historyLimit = tonumber(frame.historyLimitBox:GetText())
    if not scale or not offsetX or not offsetY or not historyLimit then
        TL:Print("Enter valid numbers for scale, offsets, and history batches.")
        self:Refresh()
        return
    end
    if scale < 0.75 or scale > 1.25 then
        TL:Print("Scale must be between 0.75 and 1.25.")
        self:Refresh()
        return
    end
    if offsetX < -3000 or offsetX > 3000 then
        TL:Print("Horizontal offset must be between -3000 and 3000.")
        self:Refresh()
        return
    end
    if offsetY < -3000 or offsetY > 3000 then
        TL:Print("Vertical offset must be between -3000 and 3000.")
        self:Refresh()
        return
    end
    if historyLimit < 10 or historyLimit > 100 then
        TL:Print("History batches must be between 10 and 100.")
        self:Refresh()
        return
    end

    -- Read all fields before applying any setting because each update refreshes the GUI.
    TL:UpdateSetting("panelScale", scale)
    TL:UpdateSetting("panelOffsetX", offsetX)
    TL:UpdateSetting("panelOffsetY", offsetY)
    TL:UpdateSetting("historyLimit", math.floor(historyLimit))
    TL:Print("Panel layout and history settings applied.")
    self:Refresh()
end

function Config:Refresh()
    if not self.frame then return end
    local frame = self.frame
    local active = TL:GetActiveProfileName()
    if UIDropDownMenu_SetSelectedValue then UIDropDownMenu_SetSelectedValue(frame.profileDropdown, active) end
    if UIDropDownMenu_SetText then UIDropDownMenu_SetText(frame.profileDropdown, active) end

    SetModeButton(frame.infoModeButton, TL.db.mode == "info", "Informational")
    SetModeButton(frame.reviewModeButton, TL.db.mode == "review", "Review Confirmation")
    frame.infoModeDescription:SetTextColor(TL.db.mode == "info" and 0.95 or 0.62, TL.db.mode == "info" and 0.88 or 0.66, TL.db.mode == "info" and 0.55 or 0.72)
    frame.reviewModeDescription:SetTextColor(TL.db.mode == "review" and 0.95 or 0.62, TL.db.mode == "review" and 0.88 or 0.66, TL.db.mode == "review" and 0.55 or 0.72)

    frame.soundCheck:SetChecked(TL.db.sound)
    frame.historyCheck:SetChecked(TL.db.showHistory)
    frame.ignoreOwnChangesCheck:SetChecked(TL.db.ignoreOwnChanges)
    frame.compactCheck:SetChecked(TL.db.compactSummary)
    frame.strongWarningsCheck:SetChecked(TL.db.strongWarnings)
    frame.panelLockCheck:SetChecked(TL.db.panelLocked == true)
    frame.enabledCheck:SetChecked(TL.enabled == true)
    frame.scaleBox:SetText(string.format("%.2f", tonumber(TL.db.panelScale) or 1))
    frame.offsetXBox:SetText(tostring(TL.db.panelOffsetX or 8))
    frame.offsetYBox:SetText(tostring(TL.db.panelOffsetY or 0))
    frame.historyLimitBox:SetText(tostring(TL.db.historyLimit or 40))
    frame.renameButton:SetEnabled(active ~= "Default")
    frame.deleteButton:SetEnabled(active ~= "Default")
end

function Config:Show()
    local ok, result = pcall(function()
        self:Create()
        self:Refresh()
        self.frame:Show()
        if self.frame.Raise then self.frame:Raise() end
    end)
    if not ok then
        self.frame = nil
        TL:Print("Could not open the configuration GUI: " .. tostring(result))
        return false
    end
    return true
end

function Config:Toggle()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
        return true
    end
    return self:Show()
end
