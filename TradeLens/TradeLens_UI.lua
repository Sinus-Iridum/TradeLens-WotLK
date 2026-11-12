-- TradeLens companion panel for WoW 3.3.5a.
-- Version 1.02.001 retains title-bar dragging and master-disable awareness.
-- Both six-slot columns remain intact for direct slot-to-slot comparison.

local TL = TradeLens
local UI = {}
TL.UI = UI

local PANEL_WIDTH = 360
local MIN_PANEL_HEIGHT = 620
local COMPACT_ROW_HEIGHT = 14
local EXPANDED_ROW_HEIGHT = 18

local PANEL_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local WARNING_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function CreateText(parent, font, x, y, width, height, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetHeight(height)
    text:SetJustifyH(justify or "LEFT")
    text:SetJustifyV("TOP")
    return text
end

local function CreateButton(parent, label, x, y, width, height, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetWidth(width)
    button:SetHeight(height)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

local function CreateSeparator(parent, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    line:SetSize(PANEL_WIDTH - 24, 1)
    line:SetVertexColor(0.42, 0.48, 0.55, 0.70)
    return line
end

local function IsOccupied(item)
    return item and (item.name or item.link or item.itemID)
end

local function FormatItemCount(item)
    if item and item.name and (tonumber(item.count) or 0) > 1 then return "x" .. tostring(item.count) end
    return ""
end

local function FormatItemName(item, slot, compact)
    if not IsOccupied(item) then
        return tostring(slot) .. (compact and ". [empty]" or ". Empty slot")
    end
    local name = item.name or (item.itemID and ("Item " .. tostring(item.itemID))) or "Unknown item"
    return tostring(slot) .. ". " .. name
end

local function GetQualityColor(quality)
    if quality ~= nil and GetItemQualityColor then
        local r, g, b = GetItemQualityColor(quality)
        if r and g and b then return r, g, b end
    end
    return 0.90, 0.90, 0.90
end

local function SetTopLeft(frame, parent, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
end

local function SetPanelTone(panel, title, body, tone)
    if tone == "warning" then
        if TL.db.strongWarnings then
            panel:SetBackdropColor(0.27, 0.055, 0.035, 0.98)
            panel:SetBackdropBorderColor(0.95, 0.20, 0.10, 1)
            title:SetTextColor(1.00, 0.30, 0.20)
        else
            panel:SetBackdropColor(0.25, 0.15, 0.035, 0.98)
            panel:SetBackdropBorderColor(0.85, 0.53, 0.12, 1)
            title:SetTextColor(1.00, 0.72, 0.25)
        end
        body:SetTextColor(1.00, 0.86, 0.78)
    elseif tone == "reviewed" then
        panel:SetBackdropColor(0.045, 0.10, 0.075, 0.97)
        panel:SetBackdropBorderColor(0.22, 0.48, 0.34, 1)
        title:SetTextColor(0.55, 1.00, 0.65)
        body:SetTextColor(0.82, 0.90, 0.84)
    else
        panel:SetBackdropColor(0.035, 0.050, 0.070, 0.96)
        panel:SetBackdropBorderColor(0.23, 0.30, 0.37, 0.95)
        title:SetTextColor(0.72, 0.80, 0.87)
        body:SetTextColor(0.67, 0.72, 0.77)
    end
end

function UI:CreateItemRow(slot)
    local row = CreateFrame("Frame", nil, self.panel)
    row:SetSize(PANEL_WIDTH - 28, EXPANDED_ROW_HEIGHT)
    row:EnableMouse(true)
    row.slot = slot

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.icon:SetSize(13, 13)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.name:SetWidth(250)
    row.name:SetHeight(EXPANDED_ROW_HEIGHT)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.count:SetPoint("RIGHT", row, "RIGHT", -1, 0)
    row.count:SetWidth(44)
    row.count:SetHeight(EXPANDED_ROW_HEIGHT)
    row.count:SetJustifyH("RIGHT")

    row:SetScript("OnEnter", function(frame)
        local item = frame.item
        if item and item.link and GameTooltip then
            GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(item.link)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    row:Hide()
    return row
end

function UI:CreateChangePanel(sideKey, titleText)
    local panel = CreateFrame("Frame", nil, self.panel)
    panel:SetSize(PANEL_WIDTH - 24, 48)
    panel:SetBackdrop(WARNING_BACKDROP)
    panel:SetBackdropColor(0.035, 0.050, 0.070, 0.96)
    panel:SetBackdropBorderColor(0.23, 0.30, 0.37, 0.95)
    panel.sideKey = sideKey
    panel.title = CreateText(panel, "GameFontNormalSmall", 8, -5, PANEL_WIDTH - 44, 14)
    panel.title:SetText(titleText)
    panel.body = CreateText(panel, "GameFontDisableSmall", 8, -20, PANEL_WIDTH - 44, 26)
    panel.body:SetWordWrap(true)
    return panel
end

function UI:Create()
    if self.panel then return end
    local panel = CreateFrame("Frame", "TradeLensPanel", UIParent)
    self.panel = panel
    panel:SetWidth(PANEL_WIDTH)
    panel:SetHeight(MIN_PANEL_HEIGHT)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:SetBackdrop(PANEL_BACKDROP)
    panel:SetBackdropColor(0.035, 0.045, 0.065, 0.98)
    panel:SetBackdropBorderColor(0.34, 0.46, 0.60, 1)
    if panel.SetClampedToScreen then panel:SetClampedToScreen(true) end
    panel:Hide()

    -- Only the header is draggable, so item rows and trade controls remain clickable.
    self.dragHandle = CreateFrame("Button", nil, panel)
    self.dragHandle:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -4)
    self.dragHandle:SetSize(PANEL_WIDTH - 16, 38)
    self.dragHandle:EnableMouse(true)
    self.dragHandle:RegisterForDrag("LeftButton")
    self.dragHandle:SetScript("OnDragStart", function()
        if TL.db.panelLocked then return end
        panel:StartMoving()
        self.dragging = true
    end)
    self.dragHandle:SetScript("OnDragStop", function()
        if not self.dragging then return end
        self.dragging = false
        panel:StopMovingOrSizing()
        self:SavePosition()
    end)
    self.dragHandle:SetScript("OnEnter", function(handle)
        if not GameTooltip then return end
        GameTooltip:SetOwner(handle, "ANCHOR_TOP")
        if TL.db.panelLocked then
            GameTooltip:SetText("TradeLens position is locked")
        else
            GameTooltip:SetText("Drag to move TradeLens")
        end
        GameTooltip:Show()
    end)
    self.dragHandle:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    self.title = CreateText(self.dragHandle, "GameFontNormalLarge", 4, -6, PANEL_WIDTH - 24, 20)
    self.title:SetText("TradeLens")
    self.title:SetTextColor(1.00, 0.82, 0.12)
    self.subtitle = CreateText(self.dragHandle, "GameFontDisableSmall", 4, -25, PANEL_WIDTH - 24, 14)
    self.subtitle:SetText("Trade monitor  |  Wrath 3.3.5a  |  Drag title to move")
    self.status = CreateText(panel, "GameFontNormalSmall", 12, -47, PANEL_WIDTH - 24, 16)
    self.status:SetText("Waiting for a trade...")
    self.sepTop = CreateSeparator(panel, -65)

    self.playerTitle = CreateText(panel, "GameFontNormal", 12, -72, PANEL_WIDTH - 24, 17)
    self.playerTitle:SetText("YOU GIVE")
    self.playerRows = {}
    self.targetRows = {}
    local slot
    for slot = 1, 6 do
        self.playerRows[slot] = self:CreateItemRow(slot)
        self.targetRows[slot] = self:CreateItemRow(slot)
    end
    self.playerGold = CreateText(panel, "GameFontNormalSmall", 14, -180, PANEL_WIDTH - 28, 15)
    self.playerGold:SetText("Your gold: 0g 0s 0c")
    self.playerChangePanel = self:CreateChangePanel("player", "YOUR OFFER CHANGES")
    self.sepMiddle = CreateSeparator(panel, -255)

    self.targetTitle = CreateText(panel, "GameFontNormal", 12, -264, PANEL_WIDTH - 24, 17)
    self.targetTitle:SetText("THEY GIVE")
    self.targetGold = CreateText(panel, "GameFontNormalSmall", 14, -370, PANEL_WIDTH - 28, 15)
    self.targetGold:SetText("Their gold: 0g 0s 0c")
    self.targetChangePanel = self:CreateChangePanel("target", "THEIR OFFER CHANGES")
    self.sepBottom = CreateSeparator(panel, -445)

    self.ackButton = CreateButton(panel, "Mark Changes Reviewed", 12, -455, PANEL_WIDTH - 24, 23, function()
        TL:AcknowledgeChanges()
    end)
    self.modeButton = CreateButton(panel, "Mode: Info", 12, -484, 82, 22, function() TL:ToggleMode() end)
    self.soundButton = CreateButton(panel, "Sound: On", 99, -484, 74, 22, function() TL:ToggleSound() end)
    self.historyButton = CreateButton(panel, "History: On", 178, -484, 78, 22, function() TL:ToggleHistory() end)
    self.settingsButton = CreateButton(panel, "Settings", 261, -484, 87, 22, function()
        TL:OpenConfig()
    end)

    self.historyTitle = CreateText(panel, "GameFontNormal", 12, -514, PANEL_WIDTH - 24, 17)
    self.historyTitle:SetText("CHANGE HISTORY")
    self.historyText = CreateText(panel, "GameFontDisableSmall", 12, -533, PANEL_WIDTH - 24, 58)
    self.historyText:SetText("No changes recorded yet.")
    self.historyText:SetWordWrap(true)
    self.footer = CreateText(panel, "GameFontDisableSmall", 12, -594, PANEL_WIDTH - 24, 22)
    self.footer:SetText("Review mode cannot block Blizzard's Accept button.")

    self:ApplySettings()
end

function UI:Anchor()
    if not self.panel then return end
    self.panel:ClearAllPoints()
    if TradeFrame then
        self.panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", tonumber(TL.db.panelOffsetX) or 8, tonumber(TL.db.panelOffsetY) or 0)
    else
        self.panel:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
    end
end

function UI:SavePosition()
    if not self.panel or not TradeFrame then return false end
    local panelLeft = self.panel:GetLeft()
    local panelTop = self.panel:GetTop()
    local tradeRight = TradeFrame:GetRight()
    local tradeTop = TradeFrame:GetTop()
    if not panelLeft or not panelTop or not tradeRight or not tradeTop then
        self:Anchor()
        return false
    end

    -- Store offsets relative to Blizzard's trade window. This keeps the panel
    -- near the same place whenever the trade window opens, while allowing it
    -- to be dragged to either side of the window.
    local offsetX = math.floor((panelLeft - tradeRight) + 0.5)
    local offsetY = math.floor((panelTop - tradeTop) + 0.5)
    if offsetX < -3000 then offsetX = -3000 elseif offsetX > 3000 then offsetX = 3000 end
    if offsetY < -3000 then offsetY = -3000 elseif offsetY > 3000 then offsetY = 3000 end
    TL.db.panelOffsetX = offsetX
    TL.db.panelOffsetY = offsetY
    self:Anchor()
    if TL.ConfigUI and TL.ConfigUI.Refresh then TL.ConfigUI:Refresh() end
    TL:Print("Panel position saved to profile " .. TL:GetActiveProfileName() .. ".")
    return true
end

function UI:ApplySettings()
    if not self.panel then return end
    self.panel:SetScale(tonumber(TL.db.panelScale) or 1)
    if self.dragHandle then
        self.dragHandle:EnableMouse(true)
        self.dragHandle:SetAlpha(1)
        if TL.db.panelLocked then
            self.subtitle:SetText("Trade monitor  |  Wrath 3.3.5a  |  Position locked")
        else
            self.subtitle:SetText("Trade monitor  |  Wrath 3.3.5a  |  Drag title to move")
        end
    end
    self:Anchor()
    if self.currentSnapshot then self:Refresh(self.currentSnapshot) end
end

function UI:UpdateItemRow(row, item, compact)
    row.item = item
    local occupied = IsOccupied(item)
    local texture = item and item.texture
    if texture then
        row.icon:SetTexture(texture)
        row.icon:SetAlpha(1)
    elseif occupied then
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetAlpha(1)
    else
        row.icon:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
        row.icon:SetAlpha(0.48)
    end
    row.name:SetText(FormatItemName(item, row.slot, compact))
    local r, g, b = GetQualityColor(item and item.quality)
    if occupied then row.name:SetTextColor(r, g, b)
    else row.name:SetTextColor(0.58, 0.61, 0.65) end
    row.count:SetText(FormatItemCount(item))
end

function UI:RenderChangePanel(panel, sideKey)
    local state = TL.lastChangeDetailsBySide and TL.lastChangeDetailsBySide[sideKey]
    if sideKey == "player" and TL.db.ignoreOwnChanges then
        SetPanelTone(panel, panel.title, panel.body, "normal")
        panel.title:SetText("YOUR CHANGES: IGNORED")
        panel.body:SetText("Your item and gold changes will not trigger warnings or history entries.")
        return
    end
    if not state or table.getn(state.details or {}) == 0 then
        SetPanelTone(panel, panel.title, panel.body, "normal")
        panel.title:SetText(sideKey == "player" and "YOUR OFFER" or "THEIR OFFER")
        panel.body:SetText("No changes detected for this side.")
        return
    end

    local tone = state.pending and "warning" or "reviewed"
    SetPanelTone(panel, panel.title, panel.body, tone)
    if state.pending then
        panel.title:SetText(sideKey == "player" and "YOUR OFFER CHANGED" or "THEIR OFFER CHANGED")
    else
        if TL.db.mode == "review" then
            panel.title:SetText(sideKey == "player" and "YOUR LAST CHANGE · REVIEWED" or "THEIR LAST CHANGE · REVIEWED")
        else
            panel.title:SetText(sideKey == "player" and "YOUR LAST CHANGE · ALERT CLEARED" or "THEIR LAST CHANGE · ALERT CLEARED")
        end
    end
    local lines = {}
    local index
    for index = 1, math.min(2, table.getn(state.details)) do
        local detail = tostring(state.details[index])
        if string.len(detail) > 48 then detail = string.sub(detail, 1, 45) .. "..." end
        table.insert(lines, detail)
    end
    if table.getn(state.details) > 2 then table.insert(lines, "+" .. tostring(table.getn(state.details) - 2) .. " related change(s)") end
    panel.body:SetText(table.concat(lines, "\n"))
end

function UI:LayoutSide(title, rows, goldText, separator, changePanel, items, startY, goldPrefix)
    SetTopLeft(title, self.panel, 12, startY)
    local rowY = startY - 19
    local compact = TL.db.compactSummary == true
    local rowHeight = compact and COMPACT_ROW_HEIGHT or EXPANDED_ROW_HEIGHT
    local slot
    for slot = 1, 6 do
        local item = items and items[slot] or nil
        local row = rows[slot]
        self:UpdateItemRow(row, item, compact)
        row:SetHeight(rowHeight)
        row.name:SetHeight(rowHeight)
        row.count:SetHeight(rowHeight)
        SetTopLeft(row, self.panel, 14, rowY)
        row:Show()
        rowY = rowY - rowHeight
    end
    SetTopLeft(goldText, self.panel, 14, rowY - 1)
    local money = 0
    if self.currentSnapshot then
        if goldPrefix == "Your gold" then money = self.currentSnapshot.player.money
        else money = self.currentSnapshot.target.money end
    end
    goldText:SetText(goldPrefix .. ": " .. TL:FormatMoney(money))

    local changeTop = rowY - 20
    changePanel:ClearAllPoints()
    changePanel:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 12, changeTop)
    self:RenderChangePanel(changePanel, changePanel.sideKey)
    local separatorY = changeTop - 55
    SetTopLeft(separator, self.panel, 12, separatorY)
    return separatorY - 9
end

local function Truncate(text, maxLength)
    text = tostring(text or "")
    if string.len(text) > maxLength then return string.sub(text, 1, maxLength - 3) .. "..." end
    return text
end

function UI:UpdateHistory()
    if not TL.db.showHistory then
        self.historyTitle:Hide()
        self.historyText:Hide()
        return
    end
    self.historyTitle:Show()
    self.historyText:Show()
    self.historyTitle:SetText("CHANGE HISTORY (" .. tostring(table.getn(TL.history)) .. ")")
    local count = table.getn(TL.history)
    if count == 0 then
        self.historyText:SetText("No changes recorded yet.")
        return
    end
    local first = math.max(1, count - 3)
    local lines = {}
    local index
    for index = first, count do
        local entry = TL.history[index]
        table.insert(lines, "[" .. entry.time .. "] " .. Truncate(entry.detail, 52))
    end
    self.historyText:SetText(table.concat(lines, "\n"))
end

function UI:Refresh(snapshot)
    if not self.panel then return end
    snapshot = snapshot or TL.lastSnapshot
    self.currentSnapshot = snapshot

    self.status:SetText(TL:GetStatusText())
    if TL.warningPending then self.status:SetTextColor(1, 0.35, 0.25)
    else self.status:SetTextColor(0.78, 0.85, 0.90) end

    self.modeButton:SetText(TL.db.mode == "review" and "Mode: Review" or "Mode: Info")
    self.soundButton:SetText(TL.db.sound and "Sound: On" or "Sound: Off")
    self.historyButton:SetText(TL.db.showHistory and "History: On" or "History: Off")

    local y = self:LayoutSide(self.playerTitle, self.playerRows, self.playerGold, self.sepMiddle,
        self.playerChangePanel, snapshot and snapshot.player.items or nil, -72, "Your gold")
    self.targetTitle:SetText("THEY GIVE")
    y = self:LayoutSide(self.targetTitle, self.targetRows, self.targetGold, self.sepBottom,
        self.targetChangePanel, snapshot and snapshot.target.items or nil, y, "Their gold")

    if TL.warningPending and TL.db.mode == "review" then
        self.ackButton:Show()
        self.ackButton:SetText("I've Reviewed the Changes")
        SetTopLeft(self.ackButton, self.panel, 12, y - 1)
        y = y - 29
    else
        self.ackButton:Hide()
        y = y - 2
    end
    SetTopLeft(self.modeButton, self.panel, 12, y)
    SetTopLeft(self.soundButton, self.panel, 99, y)
    SetTopLeft(self.historyButton, self.panel, 178, y)
    SetTopLeft(self.settingsButton, self.panel, 261, y)
    y = y - 30

    if TL.db.showHistory then
        SetTopLeft(self.historyTitle, self.panel, 12, y)
        y = y - 19
        SetTopLeft(self.historyText, self.panel, 12, y)
        y = y - 60
    else
        self.historyTitle:Hide()
        self.historyText:Hide()
    end
    SetTopLeft(self.footer, self.panel, 12, y - 2)
    y = y - 24
    self.panel:SetHeight(math.max(MIN_PANEL_HEIGHT, -y + 10))
    self:UpdateHistory()
end

function TL:ShowUI()
    if not TL.enabled then
        if UI.panel then UI.panel:Hide() end
        return
    end
    UI:Create()
    UI:ApplySettings()
    UI:Refresh(self.lastSnapshot)
    UI.panel:Show()
end

function TL:HideUI()
    if UI.panel then UI.panel:Hide() end
end

function TL:RefreshUI(snapshot)
    if UI.panel then UI:Refresh(snapshot) end
end

UI:Create()
