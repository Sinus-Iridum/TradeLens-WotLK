-- TradeLens Trade Ledger: persistent records of completed player trades.
-- World of Warcraft Wrath 3.3.5a / Lua 5.1 compatible.

local TL = TradeLens
local Ledger = {}
TL.Ledger = Ledger

local MAX_RECORDS = 1000
local VISIBLE_ROWS = 8
local ROW_HEIGHT = 36
local WINDOW_WIDTH = 850
local WINDOW_HEIGHT = 570

local WINDOW_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
local PANEL_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local root = TL.store
if type(root.ledger) ~= "table" then root.ledger = {} end
if type(root.ledger.records) ~= "table" then root.ledger.records = {} end
if type(root.ledger.nextID) ~= "number" then root.ledger.nextID = 1 end
if type(root.ledgerFilters) ~= "table" then root.ledgerFilters = {} end
local filters = root.ledgerFilters
if filters.filterProfile == nil then filters.filterProfile = false end
if type(filters.selectedProfile) ~= "string" or filters.selectedProfile == "" then
    filters.selectedProfile = TL:GetActiveProfileName()
end
if type(filters.selectedCharacter) ~= "string" or filters.selectedCharacter == "" then
    filters.selectedCharacter = "All characters"
end
if type(filters.partnerQuery) ~= "string" then filters.partnerQuery = "" end
if type(filters.itemQuery) ~= "string" then filters.itemQuery = "" end

-- Repair the next ID when loading a database saved by an older development build.
local highestID = 0
local _, savedRecord
for _, savedRecord in ipairs(root.ledger.records) do
    if type(savedRecord) == "table" and tonumber(savedRecord.id) and savedRecord.id > highestID then
        highestID = savedRecord.id
    end
end
if root.ledger.nextID <= highestID then root.ledger.nextID = highestID + 1 end

local function Trim(value)
    return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function Lower(value)
    return string.lower(tostring(value or ""))
end

local function Contains(haystack, needle)
    needle = Lower(Trim(needle))
    if needle == "" then return true end
    return string.find(Lower(haystack), needle, 1, true) ~= nil
end

local function IsOccupied(item)
    return item and (item.name or item.link or item.itemID)
end

local function CopyLedgerItem(item, slot)
    if not IsOccupied(item) then return nil end
    return {
        slot = slot,
        name = tostring(item.name or (item.itemID and ("Item " .. tostring(item.itemID))) or "Unknown item"),
        link = type(item.link) == "string" and item.link or nil,
        itemID = tonumber(item.itemID),
        count = math.max(1, tonumber(item.count) or 1),
        quality = tonumber(item.quality),
        enchantment = item.enchantment,
    }
end

local function CopySideItems(side)
    local result = {}
    local slot
    for slot = 1, 6 do
        local copy = CopyLedgerItem(side and side.items and side.items[slot], slot)
        if copy then table.insert(result, copy) end
    end
    return result
end

local function CountItems(items)
    local total = 0
    local _, item
    for _, item in ipairs(items or {}) do total = total + (tonumber(item.count) or 1) end
    return total
end

local function ItemListText(items)
    if not items or table.getn(items) == 0 then return "  (No items)\n" end
    local lines = {}
    local _, item
    for _, item in ipairs(items) do
        local name = item.name or "Unknown item"
        local count = tonumber(item.count) or 1
        table.insert(lines, "  Slot " .. tostring(item.slot or "?") .. ": " .. name .. (count > 1 and (" x" .. tostring(count)) or ""))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function GetPartnerName()
    local name
    if TradeFrameRecipientNameText and TradeFrameRecipientNameText.GetText then
        name = Trim(TradeFrameRecipientNameText:GetText())
        if name ~= "" then
            name = name:gsub("^Trade with%s+", "")
            name = name:gsub("^Trading with%s+", "")
            return name
        end
    end
    if UnitName then
        name = UnitName("NPC")
        if name and name ~= "" then return name end
    end
    if TradeFrame and TradeFrameRecipientNameText and TradeFrameRecipientNameText.GetText then
        name = Trim(TradeFrameRecipientNameText:GetText())
        if name ~= "" then return name end
    end
    return "Unknown"
end

local function GetCurrentCharacter()
    if UnitName then
        local name = UnitName("player")
        if name and name ~= "" then return name end
    end
    return "Unknown"
end

function TL:RecordCompletedTrade(snapshot)
    if not self.enabled or not self.active or type(snapshot) ~= "table" then return false end
    local db = self.store.ledger
    if type(db) ~= "table" then
        self.store.ledger = { records = {}, nextID = 1 }
        db = self.store.ledger
    end
    if type(db.records) ~= "table" then db.records = {} end

    local timestamp = time and time() or 0
    local record = {
        id = tonumber(db.nextID) or 1,
        timestamp = timestamp,
        date = date and date("%Y-%m-%d %H:%M:%S", timestamp) or "Unknown time",
        partner = GetPartnerName(),
        character = self.tradeCharacterAtStart or GetCurrentCharacter(),
        -- Filtering uses the profile active at completion. Preserve the start
        -- profile too for auditability if the user switched profiles mid-trade.
        profile = self:GetActiveProfileName(),
        profileAtStart = self.tradeProfileAtStart or self:GetActiveProfileName(),
        profileAtCompletion = self:GetActiveProfileName(),
        given = CopySideItems(snapshot.player),
        received = CopySideItems(snapshot.target),
        goldGiven = math.max(0, tonumber(snapshot.player and snapshot.player.money) or 0),
        goldReceived = math.max(0, tonumber(snapshot.target and snapshot.target.money) or 0),
    }
    db.nextID = record.id + 1
    table.insert(db.records, record)
    while table.getn(db.records) > MAX_RECORDS do table.remove(db.records, 1) end

    self:Print("Completed trade with " .. record.partner .. " saved to Trade Ledger.")
    if Ledger.frame and Ledger.frame:IsShown() then Ledger:Refresh() end
    return true
end

local function CreateText(parent, text, x, y, width, height, font, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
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

local function CreateEditBox(parent, x, y, width, initialText, maxLetters)
    -- Match ButtonForge's BF_UI_CreateEditBox implementation. InputBoxTemplate's
    -- segmented left/middle/right textures can render as border-only slivers on
    -- translucent standalone frames in WotLK 3.3.5a, so use a plain EditBox with
    -- an explicit full-width backdrop instead.
    local box = CreateFrame("EditBox", nil, parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetWidth(width)
    box:SetHeight(22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters or 48)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetTextColor(1, 1, 1)
    box:SetTextInsets(7, 7, 2, 0)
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
    box:SetText(initialText or "")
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
    return box
end

local function CreatePanel(parent, x, y, width, height)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    panel:SetSize(width, height)
    panel:SetBackdrop(PANEL_BACKDROP)
    panel:SetBackdropColor(0.025, 0.035, 0.052, 0.94)
    panel:SetBackdropBorderColor(0.24, 0.34, 0.44, 0.9)
    return panel
end

local function SortedUnique(values)
    local seen, result = {}, {}
    local _, value
    for _, value in ipairs(values) do
        if value and value ~= "" and not seen[value] then
            seen[value] = true
            table.insert(result, value)
        end
    end
    table.sort(result, function(a, b) return Lower(a) < Lower(b) end)
    return result
end

function Ledger:GetProfileChoices()
    local values = { "Default" }
    local name
    for name in pairs(TL.store.profiles or {}) do table.insert(values, name) end
    local _, record
    for _, record in ipairs(TL.store.ledger.records or {}) do
        if record.profile then table.insert(values, record.profile) end
    end
    if filters.selectedProfile then table.insert(values, filters.selectedProfile) end
    return SortedUnique(values)
end

function Ledger:GetCharacterChoices()
    local values = { "All characters" }
    local _, record
    for _, record in ipairs(TL.store.ledger.records or {}) do
        if record.character then table.insert(values, record.character) end
    end
    local unique = SortedUnique(values)
    -- Keep the all-characters option at the top.
    for index, value in ipairs(unique) do
        if value == "All characters" then table.remove(unique, index); break end
    end
    table.insert(unique, 1, "All characters")
    return unique
end

function Ledger:GetFilteredRecords()
    local result = {}
    local profileFilter = filters.filterProfile == true
    local selectedProfile = filters.selectedProfile or TL:GetActiveProfileName()
    local selectedCharacter = filters.selectedCharacter or "All characters"
    local partnerQuery = Trim(filters.partnerQuery)
    local itemQuery = Trim(filters.itemQuery)
    local records = TL.store.ledger.records or {}
    local index
    for index = table.getn(records), 1, -1 do
        local record = records[index]
        local include = type(record) == "table"
        if include and profileFilter and record.profile ~= selectedProfile then include = false end
        if include and selectedCharacter ~= "All characters" and record.character ~= selectedCharacter then include = false end
        if include and partnerQuery ~= "" and not Contains(record.partner, partnerQuery) then include = false end
        if include and itemQuery ~= "" then
            local found = false
            local _, item
            for _, item in ipairs(record.given or {}) do
                if Contains(item.name, itemQuery) or Contains(item.link, itemQuery) then found = true; break end
            end
            if not found then
                for _, item in ipairs(record.received or {}) do
                    if Contains(item.name, itemQuery) or Contains(item.link, itemQuery) then found = true; break end
                end
            end
            if not found then include = false end
        end
        if include then table.insert(result, record) end
    end
    return result
end

function Ledger:FindRecord(id)
    local _, record
    for _, record in ipairs(TL.store.ledger.records or {}) do
        if record.id == id then return record end
    end
    return nil
end

function Ledger:Create()
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "TradeLensLedgerFrame", UIParent)
    self.frame = frame
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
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

    frame.title = CreateText(frame, "TRADE LEDGER", 22, -16, 520, 26, "GameFontNormalLarge", {1.00, 0.82, 0.12})
    frame.subtitle = CreateText(frame, "Completed trades only  |  Stored globally across characters", 23, -42, 650, 18, "GameFontDisableSmall")
    frame.closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    frame.closeButton:SetScript("OnClick", function() frame:Hide() end)

    frame.profileCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.profileCheck:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -61)
    frame.profileCheck:SetSize(24, 24)
    frame.profileCheck.label = frame.profileCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.profileCheck.label:SetPoint("LEFT", frame.profileCheck, "RIGHT", 2, 0)
    frame.profileCheck.label:SetWidth(130)
    frame.profileCheck.label:SetText("Filter by profile")
    frame.profileCheck:SetScript("OnClick", function(self)
        filters.filterProfile = self:GetChecked() and true or false
        Ledger:Refresh()
    end)

    frame.profileLabel = CreateText(frame, "Profile", 176, -65, 48, 18, "GameFontHighlightSmall")
    frame.profileDropdown = CreateFrame("Frame", "TradeLensLedgerProfileDropdown", frame, "UIDropDownMenuTemplate")
    frame.profileDropdown:SetPoint("TOPLEFT", frame, "TOPLEFT", 210, -55)
    UIDropDownMenu_SetWidth(frame.profileDropdown, 145)
    UIDropDownMenu_JustifyText(frame.profileDropdown, "LEFT")
    UIDropDownMenu_Initialize(frame.profileDropdown, function(dropdown, level)
        if level ~= 1 then return end
        local choices = Ledger:GetProfileChoices()
        local index
        for index = 1, table.getn(choices) do
            local choice = choices[index]
            local info = UIDropDownMenu_CreateInfo()
            info.text = choice
            info.value = choice
            info.checked = choice == filters.selectedProfile
            info.func = function()
                filters.selectedProfile = choice
                UIDropDownMenu_SetSelectedValue(frame.profileDropdown, choice)
                UIDropDownMenu_SetText(frame.profileDropdown, choice)
                Ledger:Refresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    frame.characterLabel = CreateText(frame, "Character", 395, -65, 58, 18, "GameFontHighlightSmall")
    frame.characterDropdown = CreateFrame("Frame", "TradeLensLedgerCharacterDropdown", frame, "UIDropDownMenuTemplate")
    frame.characterDropdown:SetPoint("TOPLEFT", frame, "TOPLEFT", 450, -55)
    UIDropDownMenu_SetWidth(frame.characterDropdown, 150)
    UIDropDownMenu_JustifyText(frame.characterDropdown, "LEFT")
    UIDropDownMenu_Initialize(frame.characterDropdown, function(dropdown, level)
        if level ~= 1 then return end
        local choices = Ledger:GetCharacterChoices()
        local index
        for index = 1, table.getn(choices) do
            local choice = choices[index]
            local info = UIDropDownMenu_CreateInfo()
            info.text = choice
            info.value = choice
            info.checked = choice == filters.selectedCharacter
            info.func = function()
                filters.selectedCharacter = choice
                UIDropDownMenu_SetSelectedValue(frame.characterDropdown, choice)
                UIDropDownMenu_SetText(frame.characterDropdown, choice)
                Ledger:Refresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    frame.partnerLabel = CreateText(frame, "Partner", 18, -105, 52, 18, "GameFontHighlightSmall")
    frame.partnerBox = CreateEditBox(frame, 72, -99, 170, filters.partnerQuery, 48)
    frame.partnerBox:SetScript("OnTextChanged", function(self, userInput)
        filters.partnerQuery = self:GetText() or ""
        if Ledger.frame and Ledger.frame:IsShown() then Ledger:RefreshList() end
    end)
    frame.itemLabel = CreateText(frame, "Item", 260, -105, 34, 18, "GameFontHighlightSmall")
    frame.itemBox = CreateEditBox(frame, 296, -99, 210, filters.itemQuery, 64)
    frame.itemBox:SetScript("OnTextChanged", function(self, userInput)
        filters.itemQuery = self:GetText() or ""
        if Ledger.frame and Ledger.frame:IsShown() then Ledger:RefreshList() end
    end)
    frame.refreshButton = CreateButton(frame, "Refresh", 520, -99, 82, 24, function() Ledger:Refresh() end)
    frame.clearButton = CreateButton(frame, "Clear All...", 610, -99, 130, 24, function()
        if StaticPopup_Show then StaticPopup_Show("TRADELENS_CLEAR_LEDGER")
        else Ledger:ClearAll() end
    end)
    frame.countText = CreateText(frame, "", 18, -133, 500, 16, "GameFontDisableSmall")

    frame.listPanel = CreatePanel(frame, 18, -151, 405, 354)
    frame.listHeader = CreateText(frame.listPanel, "COMPLETED TRADES", 8, -7, 350, 18, "GameFontNormal", {1.00, 0.82, 0.12})
    frame.scrollFrame = CreateFrame("ScrollFrame", "TradeLensLedgerScrollFrame", frame.listPanel, "FauxScrollFrameTemplate")
    frame.scrollFrame:SetPoint("TOPLEFT", frame.listPanel, "TOPLEFT", 0, -28)
    frame.scrollFrame:SetPoint("BOTTOMRIGHT", frame.listPanel, "BOTTOMRIGHT", -26, 5)
    frame.rows = {}
    local rowIndex
    for rowIndex = 1, VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, frame.listPanel)
        frame.rows[rowIndex] = row
        row:SetPoint("TOPLEFT", frame.listPanel, "TOPLEFT", 7, -29 - ((rowIndex - 1) * ROW_HEIGHT))
        row:SetSize(365, ROW_HEIGHT - 2)
        row:EnableMouse(true)
        row:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        row:SetBackdropColor(0.02, 0.025, 0.035, 0.85)
        row:SetBackdropBorderColor(0.15, 0.20, 0.26, 0.7)
        row.title = CreateText(row, "", 6, -3, 350, 16, "GameFontHighlightSmall")
        row.subtitle = CreateText(row, "", 6, -18, 350, 14, "GameFontDisableSmall")
        row:SetScript("OnClick", function(self)
            Ledger.selectedID = self.recordID
            Ledger:RefreshDetails()
            Ledger:RefreshList()
        end)
        row:SetScript("OnEnter", function(self)
            if self.recordID and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.tooltipText or "Completed trade")
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        row:Hide()
    end
    frame.scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
        if FauxScrollFrame_OnVerticalScroll then
            FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, function() Ledger:RefreshList() end)
        end
    end)

    frame.detailPanel = CreatePanel(frame, 435, -151, 397, 354)
    frame.detailTitle = CreateText(frame.detailPanel, "TRADE DETAILS", 10, -8, 245, 18, "GameFontNormal", {1.00, 0.82, 0.12})
    frame.deleteEntryButton = CreateButton(frame.detailPanel, "Delete Entry...", 267, -5, 112, 22, function()
        if not Ledger.selectedID then return end
        Ledger.pendingDeleteID = Ledger.selectedID
        if StaticPopup_Show then StaticPopup_Show("TRADELENS_DELETE_LEDGER_ENTRY")
        else Ledger:DeleteRecord(Ledger.pendingDeleteID) end
    end)
    frame.deleteEntryButton:Disable()
    frame.detailScroll = CreateFrame("ScrollFrame", "TradeLensLedgerDetailScroll", frame.detailPanel, "UIPanelScrollFrameTemplate")
    frame.detailScroll:SetPoint("TOPLEFT", frame.detailPanel, "TOPLEFT", 8, -30)
    frame.detailScroll:SetPoint("BOTTOMRIGHT", frame.detailPanel, "BOTTOMRIGHT", -28, 8)
    frame.detailContent = CreateFrame("Frame", nil, frame.detailScroll)
    frame.detailContent:SetWidth(340)
    frame.detailContent:SetHeight(300)
    frame.detailScroll:SetScrollChild(frame.detailContent)
    frame.detailText = frame.detailContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.detailText:SetPoint("TOPLEFT", frame.detailContent, "TOPLEFT", 0, 0)
    frame.detailText:SetWidth(330)
    frame.detailText:SetJustifyH("LEFT")
    frame.detailText:SetJustifyV("TOP")
    frame.detailText:SetWordWrap(true)
    frame.detailText:SetText("Select a completed trade to inspect its details.")
    frame.detailText:SetHeight(300)

    frame.footer = CreateText(frame, "Records are saved globally. Maximum retained records: " .. tostring(MAX_RECORDS) .. ". Canceled trades are not intended to be recorded.", 20, -523, 800, 26, "GameFontDisableSmall")

    if StaticPopupDialogs then
        StaticPopupDialogs["TRADELENS_CLEAR_LEDGER"] = {
            text = "Delete every saved Trade Ledger record? This cannot be undone.",
            button1 = DELETE or "Delete",
            button2 = CANCEL or "Cancel",
            OnAccept = function() Ledger:ClearAll() end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopupDialogs["TRADELENS_DELETE_LEDGER_ENTRY"] = {
            text = "Delete the selected Trade Ledger entry? This cannot be undone.",
            button1 = DELETE or "Delete",
            button2 = CANCEL or "Cancel",
            OnAccept = function()
                local id = Ledger.pendingDeleteID
                Ledger.pendingDeleteID = nil
                if id then Ledger:DeleteRecord(id) end
            end,
            OnCancel = function() Ledger.pendingDeleteID = nil end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end

    return frame
end

function Ledger:ClearAll()
    TL.store.ledger.records = {}
    TL.store.ledger.nextID = 1
    self.selectedID = nil
    self.pendingDeleteID = nil
    TL:Print("Trade Ledger cleared.")
    self:Refresh()
end

function Ledger:DeleteRecord(id)
    id = tonumber(id)
    if not id then return false end
    local records = TL.store.ledger.records or {}
    local index
    for index = 1, table.getn(records) do
        local record = records[index]
        if type(record) == "table" and tonumber(record.id) == id then
            local partner = tostring(record.partner or "Unknown")
            table.remove(records, index)
            if self.selectedID == id then self.selectedID = nil end
            self.pendingDeleteID = nil
            TL:Print("Trade Ledger entry #" .. tostring(id) .. " (" .. partner .. ") deleted.")
            self:Refresh()
            return true
        end
    end
    self.pendingDeleteID = nil
    TL:Print("Trade Ledger entry #" .. tostring(id) .. " was not found.")
    self:Refresh()
    return false
end

function Ledger:RefreshList()
    if not self.frame then return end
    local frame = self.frame
    local records = self:GetFilteredRecords()
    frame.filteredRecords = records
    local totalSaved = table.getn(TL.store.ledger.records or {})
    frame.countText:SetText(tostring(table.getn(records)) .. " matching trade(s) / " .. tostring(totalSaved) .. " saved globally")

    local offset = 0
    if FauxScrollFrame_GetOffset then offset = FauxScrollFrame_GetOffset(frame.scrollFrame) or 0 end
    if FauxScrollFrame_Update then FauxScrollFrame_Update(frame.scrollFrame, table.getn(records), VISIBLE_ROWS, ROW_HEIGHT) end
    local rowIndex
    for rowIndex = 1, VISIBLE_ROWS do
        local row = frame.rows[rowIndex]
        local record = records[rowIndex + offset]
        if record then
            row.recordID = record.id
            row.title:SetText("#" .. tostring(record.id) .. "  " .. tostring(record.partner or "Unknown") .. "  |  " .. tostring(record.date or "Unknown time"))
            row.subtitle:SetText(tostring(record.character or "Unknown") .. " / " .. tostring(record.profile or "Default") .. "  |  gave " .. TL:FormatMoney(record.goldGiven) .. "  received " .. TL:FormatMoney(record.goldReceived))
            row.tooltipText = "Items given: " .. tostring(table.getn(record.given or {})) .. "; items received: " .. tostring(table.getn(record.received or {}))
            row:SetBackdropColor(self.selectedID == record.id and 0.12 or 0.02, self.selectedID == record.id and 0.18 or 0.025, self.selectedID == record.id and 0.25 or 0.035, 0.95)
            row:Show()
        else
            row.recordID = nil
            row:Hide()
        end
    end

    local selectedVisible = false
    if self.selectedID then
        local _, visibleRecord
        for _, visibleRecord in ipairs(records) do
            if visibleRecord.id == self.selectedID then selectedVisible = true; break end
        end
    end
    if self.selectedID and not selectedVisible then self.selectedID = nil end
    if not self.selectedID and records[1] then self.selectedID = records[1].id end
    self:RefreshDetails()
end

function Ledger:RefreshDetails()
    if not self.frame then return end
    local frame = self.frame
    local record = self.selectedID and self:FindRecord(self.selectedID) or nil
    if not record then
        frame.detailTitle:SetText("TRADE DETAILS")
        if frame.deleteEntryButton then frame.deleteEntryButton:Disable() end
        frame.detailText:SetText("Select a completed trade to inspect its details.")
        frame.detailText:SetHeight(60)
        frame.detailContent:SetHeight(80)
        if frame.detailScroll.SetVerticalScroll then frame.detailScroll:SetVerticalScroll(0) end
        return
    end
    frame.detailTitle:SetText("TRADE #" .. tostring(record.id))
    if frame.deleteEntryButton then frame.deleteEntryButton:Enable() end
    local lines = {
        "Date: " .. tostring(record.date or "Unknown time"),
        "Partner: " .. tostring(record.partner or "Unknown"),
        "Character: " .. tostring(record.character or "Unknown"),
        "Profile at completion: " .. tostring(record.profile or "Default"),
        "Profile at start: " .. tostring(record.profileAtStart or record.profile or "Default"),
        "",
        "YOU GAVE",
        ItemListText(record.given),
        "Gold paid: " .. TL:FormatMoney(record.goldGiven),
        "",
        "YOU RECEIVED",
        ItemListText(record.received),
        "Gold received: " .. TL:FormatMoney(record.goldReceived),
    }
    local text = table.concat(lines, "\n")
    frame.detailText:SetText(text)
    local lineCount = 0
    for _ in string.gmatch(text, "\n") do lineCount = lineCount + 1 end
    local height = math.max(300, (lineCount + 2) * 15)
    frame.detailText:SetHeight(height)
    frame.detailContent:SetHeight(height)
    if frame.detailScroll.SetVerticalScroll then frame.detailScroll:SetVerticalScroll(0) end
end

function Ledger:Refresh()
    if not self.frame then return end
    local frame = self.frame
    frame.profileCheck:SetChecked(filters.filterProfile == true)
    if UIDropDownMenu_SetSelectedValue then
        UIDropDownMenu_SetSelectedValue(frame.profileDropdown, filters.selectedProfile)
        UIDropDownMenu_SetSelectedValue(frame.characterDropdown, filters.selectedCharacter)
    end
    if UIDropDownMenu_SetText then
        UIDropDownMenu_SetText(frame.profileDropdown, filters.selectedProfile)
        UIDropDownMenu_SetText(frame.characterDropdown, filters.selectedCharacter)
    end
    if frame.partnerBox:GetText() ~= filters.partnerQuery then frame.partnerBox:SetText(filters.partnerQuery) end
    if frame.itemBox:GetText() ~= filters.itemQuery then frame.itemBox:SetText(filters.itemQuery) end
    self:RefreshList()
end

function Ledger:Show()
    local ok, result = pcall(function()
        self:Create()
        if not filters.selectedProfile or filters.selectedProfile == "" then filters.selectedProfile = TL:GetActiveProfileName() end
        self:Refresh()
        self.frame:Show()
        if self.frame.Raise then self.frame:Raise() end
    end)
    if not ok then
        TL:Print("Could not open Trade Ledger: " .. tostring(result))
        return false
    end
    return true
end
