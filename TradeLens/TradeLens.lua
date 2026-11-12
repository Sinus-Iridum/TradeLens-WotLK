-- TradeLens - World of Warcraft 3.3.5a
-- Version 1.02.001: Trade Ledger edit-box rendering and per-entry deletion hotfix.

TradeLens = TradeLens or {}
local TL = TradeLens

local DEFAULTS = {
    mode = "info",              -- "info" or "review"
    sound = true,
    showHistory = true,
    compactSummary = true,
    strongWarnings = true,
    ignoreOwnChanges = false,
    panelScale = 1.00,
    panelOffsetX = 8,
    panelOffsetY = 0,
    panelLocked = false,
    historyLimit = 40,
}
TL.DEFAULTS = DEFAULTS

local function CopyTable(source)
    local copy = {}
    local key, value
    for key, value in pairs(source or {}) do
        if type(value) == "table" then
            copy[key] = CopyTable(value)
        else
            copy[key] = value
        end
    end
    return copy
end

local function Clamp(value, minimum, maximum)
    value = tonumber(value) or minimum
    if value < minimum then value = minimum end
    if value > maximum then value = maximum end
    return value
end

local function NormalizeProfile(profile)
    if type(profile) ~= "table" then profile = {} end
    local key, value
    for key, value in pairs(DEFAULTS) do
        if profile[key] == nil then
            profile[key] = value
        end
    end
    if profile.mode ~= "info" and profile.mode ~= "review" then profile.mode = "info" end
    profile.sound = profile.sound == true
    profile.showHistory = profile.showHistory == true
    profile.compactSummary = profile.compactSummary == true
    profile.strongWarnings = profile.strongWarnings ~= false
    profile.ignoreOwnChanges = profile.ignoreOwnChanges == true
    profile.panelScale = Clamp(profile.panelScale, 0.75, 1.25)
    profile.panelOffsetX = Clamp(profile.panelOffsetX, -3000, 3000)
    profile.panelOffsetY = Clamp(profile.panelOffsetY, -3000, 3000)
    profile.panelLocked = profile.panelLocked == true
    profile.historyLimit = math.floor(Clamp(profile.historyLimit, 10, 100))
    return profile
end

-- SavedVariables are account/global (not per-character). Migrate the flat 1.00.000
-- settings into the Default profile so an upgrade preserves existing preferences.
local root = type(TradeLensDB) == "table" and TradeLensDB or {}
if type(root.profiles) ~= "table" then
    local legacy = {}
    local key
    for key in pairs(DEFAULTS) do
        if root[key] ~= nil then legacy[key] = root[key] end
    end
    -- Keep unrelated global fields (such as future ledger data) during migration.
    root.activeProfile = "Default"
    root.profiles = { Default = NormalizeProfile(legacy) }
else
    if type(root.profiles.Default) ~= "table" then
        root.profiles.Default = CopyTable(DEFAULTS)
    end
    root.activeProfile = type(root.activeProfile) == "string" and root.activeProfile or "Default"
end

if type(root.profiles.Default) ~= "table" then
    root.profiles.Default = CopyTable(DEFAULTS)
end
local profileName, profile
for profileName, profile in pairs(root.profiles) do
    if type(profile) ~= "table" then
        root.profiles[profileName] = CopyTable(DEFAULTS)
    else
        root.profiles[profileName] = NormalizeProfile(profile)
    end
end
if type(root.profiles[root.activeProfile]) ~= "table" then
    root.activeProfile = "Default"
end
TradeLensDB = root
TL.store = TradeLensDB
TL.db = TradeLensDB.profiles[TradeLensDB.activeProfile]
if TradeLensDB.enabled == nil then TradeLensDB.enabled = true end
TL.enabled = TradeLensDB.enabled ~= false

TL.active = false
TL.lastSnapshot = nil
TL.lastSnapshotSignature = nil
TL.pendingSnapshot = nil
TL.pendingSignature = nil
TL.pendingCount = 0
TL.history = {}
TL.changeRevision = 0
TL.acknowledgedRevision = 0
TL.warningPending = false
TL.lastChangeDetails = {}
TL.lastChangeDetailsBySide = { player = { details = {}, pending = false, revision = 0 }, target = { details = {}, pending = false, revision = 0 } }
TL.warningTimer = nil
TL.playerAccepted = false
TL.targetAccepted = false
TL.scanDelay = nil
TL.pollElapsed = 0
TL.tradeCancelled = false
TL.tradeWasBothAccepted = false
TL.tradeCandidateSnapshot = nil
TL.tradeProfileAtStart = nil
TL.tradeCharacterAtStart = nil
TL.tradeFinalized = false

local SLOT_COUNT = 6
local STABLE_SCANS_REQUIRED = 2

local function ToBoolean(value)
    return value == true or value == 1 or value == "1"
end

local function SafeCall(func, ...)
    if type(func) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(func, ...)
    if not ok then return nil end
    return a, b, c, d, e, f, g
end

local function Trim(value)
    return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function NormalizeProfileName(name)
    name = Trim(name)
    if name == "" then return nil, "Enter a profile name." end
    if string.len(name) > 24 then return nil, "Profile names must be 24 characters or fewer." end
    if not string.match(name, "^[%w _%-]+$") then
        return nil, "Use letters, numbers, spaces, underscores, or hyphens in profile names."
    end
    return name
end

local function FindProfileCaseInsensitive(name)
    local lower = string.lower(name or "")
    local existing
    for existing in pairs(TL.store.profiles) do
        if string.lower(existing) == lower then return existing end
    end
    return nil
end

function TL:Print(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffTradeLens|r: " .. tostring(message))
    end
end

function TL:OpenConfig()
    local config = self.ConfigUI
    if not config or type(config.Show) ~= "function" then
        self:Print("Configuration GUI is unavailable. Check that TradeLens_Config.lua is installed and the addon is reloaded.")
        return false
    end
    return config:Show()
end

function TL:SetEnabled(enabled)
    enabled = enabled == true
    self.enabled = enabled
    self.store.enabled = enabled
    if not enabled then
        self.tradeCancelled = true
        if self.active then
            self:EndTrade()
        elseif self.HideUI then
            self:HideUI()
        end
        self:Print("TradeLens disabled. Blizzard's trade window is unaffected; saved settings and the Trade Ledger are preserved.")
    else
        self:Print("TradeLens enabled.")
        if TradeFrame and TradeFrame.IsShown and TradeFrame:IsShown() then
            self:StartTrade()
        end
    end
    if self.ConfigUI and self.ConfigUI.Refresh then self.ConfigUI:Refresh() end
    return true
end

function TL:OpenLedger()
    if not self.Ledger or type(self.Ledger.Show) ~= "function" then
        self:Print("Trade Ledger is unavailable. Check that TradeLens_Ledger.lua is installed and loaded.")
        return false
    end
    return self.Ledger:Show()
end

function TL:FormatMoney(copper)
    copper = tonumber(copper) or 0
    if copper < 0 then copper = 0 end
    copper = math.floor(copper)
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local remainder = copper % 100
    return string.format("%dg %ds %dc", gold, silver, remainder)
end

function TL:GetActiveProfileName()
    return self.store.activeProfile or "Default"
end

function TL:GetProfileNames()
    local names = {}
    local name
    for name in pairs(self.store.profiles) do table.insert(names, name) end
    table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)
    return names
end

function TL:RefreshAll()
    if self.UI and self.UI.ApplySettings then self.UI:ApplySettings() end
    self:RefreshUI(self.lastSnapshot)
    if self.ConfigUI and self.ConfigUI.Refresh then self.ConfigUI:Refresh() end
end

function TL:SelectProfile(name)
    if type(self.store.profiles[name]) ~= "table" then
        self:Print("Profile not found: " .. tostring(name))
        return false
    end
    self.store.activeProfile = name
    self.db = NormalizeProfile(self.store.profiles[name])
    self.store.profiles[name] = self.db
    self:RefreshAll()
    self:Print("Active profile: " .. name .. ".")
    return true
end

function TL:CreateProfile(name, copyCurrent)
    local cleanName, errorMessage = NormalizeProfileName(name)
    if not cleanName then self:Print(errorMessage); return false end
    if FindProfileCaseInsensitive(cleanName) then
        self:Print("A profile named '" .. cleanName .. "' already exists.")
        return false
    end
    local profile
    if copyCurrent then
        profile = CopyTable(self.db)
    else
        profile = CopyTable(DEFAULTS)
    end
    self.store.profiles[cleanName] = NormalizeProfile(profile)
    self:SelectProfile(cleanName)
    self:Print((copyCurrent and "Copied current settings to '" or "Created profile '") .. cleanName .. "'.")
    return true
end

function TL:RenameActiveProfile(newName)
    local oldName = self:GetActiveProfileName()
    if oldName == "Default" then
        self:Print("The Default profile cannot be renamed.")
        return false
    end
    local cleanName, errorMessage = NormalizeProfileName(newName)
    if not cleanName then self:Print(errorMessage); return false end
    local existing = FindProfileCaseInsensitive(cleanName)
    if existing and existing ~= oldName then
        self:Print("A profile named '" .. cleanName .. "' already exists.")
        return false
    end
    if cleanName == oldName then return true end
    self.store.profiles[cleanName] = self.store.profiles[oldName]
    self.store.profiles[oldName] = nil
    self.store.activeProfile = cleanName
    self.db = self.store.profiles[cleanName]
    self:RefreshAll()
    self:Print("Renamed profile to '" .. cleanName .. "'.")
    return true
end

function TL:DeleteProfile(name)
    name = name or self:GetActiveProfileName()
    if name == "Default" then
        self:Print("The Default profile cannot be deleted.")
        return false
    end
    if type(self.store.profiles[name]) ~= "table" then
        self:Print("Profile not found: " .. tostring(name))
        return false
    end
    self.store.profiles[name] = nil
    if self.store.activeProfile == name then
        self.store.activeProfile = "Default"
        self.db = self.store.profiles.Default
    end
    self:RefreshAll()
    self:Print("Deleted profile '" .. name .. "'.")
    return true
end

function TL:ResetActiveProfile()
    local name = self:GetActiveProfileName()
    self.store.profiles[name] = CopyTable(DEFAULTS)
    self.db = self.store.profiles[name]
    self:RefreshAll()
    self:Print("Settings reset for profile '" .. name .. "'.")
end

function TL:UpdateSetting(key, value)
    if DEFAULTS[key] == nil then return false end
    if key == "mode" then
        if value ~= "info" and value ~= "review" then return false end
    elseif key == "sound" or key == "showHistory" or key == "compactSummary" or key == "strongWarnings" or key == "ignoreOwnChanges" or key == "panelLocked" then
        value = value == true
    elseif key == "panelScale" then
        value = Clamp(value, 0.75, 1.25)
    elseif key == "panelOffsetX" then
        value = Clamp(value, -3000, 3000)
    elseif key == "panelOffsetY" then
        value = Clamp(value, -3000, 3000)
    elseif key == "historyLimit" then
        value = math.floor(Clamp(value, 10, 100))
    end
    self.db[key] = value
    if key == "ignoreOwnChanges" and value == true then
        -- Turning this on should immediately stop showing the player's own pending
        -- offer changes as actionable warnings; partner-side changes remain pending.
        local ownState = self.lastChangeDetailsBySide and self.lastChangeDetailsBySide.player
        if ownState then
            ownState.details = {}
            ownState.pending = false
        end
        local targetState = self.lastChangeDetailsBySide and self.lastChangeDetailsBySide.target
        self.warningPending = targetState and targetState.pending == true or false
        if not self.warningPending then self.warningTimer = nil end
    end
    self:RefreshAll()
    return true
end

local function IsOccupied(item)
    return item and (item.name or item.link or item.itemID)
end

local function ItemDisplay(item)
    if not IsOccupied(item) then return "empty" end
    local name = item.name or (item.itemID and ("Item " .. tostring(item.itemID))) or "Unknown item"
    local count = tonumber(item.count) or 1
    if count > 1 then name = name .. " x" .. tostring(count) end
    return name
end

local function ItemSignature(item)
    if not IsOccupied(item) then return "empty" end
    -- Prefer stable item ID/name over the availability of the item hyperlink. Links
    -- may populate asynchronously and must not create duplicate history entries.
    local identity = item.itemID or item.name or item.link or "unknown"
    local enchantment = item.enchantment
    if enchantment == nil or enchantment == "" or enchantment == 0 or enchantment == "0" then enchantment = "" end
    return tostring(identity) .. "|" .. tostring(item.count or 1) .. "|" .. tostring(enchantment)
end

local function GetTradeItem(side, slot)
    local infoFunc, linkFunc
    if side == "player" then
        infoFunc = GetTradePlayerItemInfo
        linkFunc = GetTradePlayerItemLink
    else
        infoFunc = GetTradeTargetItemInfo
        linkFunc = GetTradeTargetItemLink
    end

    local name, texture, count, quality, isUsable, enchantment, itemID = SafeCall(infoFunc, slot)
    local link = SafeCall(linkFunc, slot)
    if (not itemID or itemID == 0) and type(link) == "string" then
        local linkID = string.match(link, "item:(%d+)")
        if linkID then itemID = tonumber(linkID) end
    end
    count = tonumber(count)
    if name and not count then count = 1 end

    local item = {
        name = name,
        texture = texture,
        count = count or 0,
        quality = quality,
        isUsable = isUsable,
        enchantment = enchantment,
        itemID = itemID,
        link = link,
    }
    item.signature = ItemSignature(item)
    return item
end

local function GetTradeMoney(side)
    local value
    if side == "player" then value = SafeCall(GetPlayerTradeMoney)
    else value = SafeCall(GetTargetTradeMoney) end
    return tonumber(value) or 0
end

function TL:BuildSnapshot()
    local snapshot = {
        player = { items = {}, money = GetTradeMoney("player") },
        target = { items = {}, money = GetTradeMoney("target") },
        playerAccepted = self.playerAccepted,
        targetAccepted = self.targetAccepted,
    }
    local slot
    for slot = 1, SLOT_COUNT do
        snapshot.player.items[slot] = GetTradeItem("player", slot)
        snapshot.target.items[slot] = GetTradeItem("target", slot)
    end
    return snapshot
end

local function SnapshotSignature(snapshot)
    local pieces = {}
    local slot
    for slot = 1, SLOT_COUNT do
        table.insert(pieces, "P" .. slot .. "=" .. snapshot.player.items[slot].signature)
    end
    table.insert(pieces, "PM=" .. tostring(snapshot.player.money))
    for slot = 1, SLOT_COUNT do
        table.insert(pieces, "T" .. slot .. "=" .. snapshot.target.items[slot].signature)
    end
    table.insert(pieces, "TM=" .. tostring(snapshot.target.money))
    return table.concat(pieces, ";")
end

local function CompareSnapshots(oldSnapshot, newSnapshot, ignoreOwnChanges)
    local changes = {}
    local slot
    local function Add(side, detail)
        table.insert(changes, { side = side, detail = detail })
    end
    for slot = 1, SLOT_COUNT do
        local oldItem = oldSnapshot.player.items[slot]
        local newItem = newSnapshot.player.items[slot]
        if not ignoreOwnChanges and oldItem.signature ~= newItem.signature then
            Add("player", "Your slot " .. slot .. ": " .. ItemDisplay(oldItem) .. " -> " .. ItemDisplay(newItem))
        end
        oldItem = oldSnapshot.target.items[slot]
        newItem = newSnapshot.target.items[slot]
        if oldItem.signature ~= newItem.signature then
            Add("target", "Their slot " .. slot .. ": " .. ItemDisplay(oldItem) .. " -> " .. ItemDisplay(newItem))
        end
    end
    if not ignoreOwnChanges and oldSnapshot.player.money ~= newSnapshot.player.money then
        Add("player", "Your gold: " .. TL:FormatMoney(oldSnapshot.player.money) .. " -> " .. TL:FormatMoney(newSnapshot.player.money))
    end
    if oldSnapshot.target.money ~= newSnapshot.target.money then
        Add("target", "Their gold: " .. TL:FormatMoney(oldSnapshot.target.money) .. " -> " .. TL:FormatMoney(newSnapshot.target.money))
    end
    return changes
end

function TL:AddHistoryEntry(details)
    local copy = {}
    local index
    for index = 1, table.getn(details) do copy[index] = details[index] end
    local summary = copy[1] or "Trade contents changed"
    if table.getn(copy) > 1 then
        summary = summary .. " (and " .. tostring(table.getn(copy) - 1) .. " related change(s))"
    end
    table.insert(self.history, {
        time = date("%H:%M:%S"),
        detail = summary,
        details = copy,
        revision = self.changeRevision,
    })
    local limit = math.floor(Clamp(self.db.historyLimit, 10, 100))
    while table.getn(self.history) > limit do table.remove(self.history, 1) end
end

function TL:HandleChanges(changes, snapshot)
    if not changes or table.getn(changes) == 0 then return end
    self.changeRevision = self.changeRevision + 1
    self.warningPending = true
    self.warningTimer = self.db.mode == "info" and 5 or nil

    local details = {}
    local bySide = { player = {}, target = {} }
    local index, change
    for index, change in ipairs(changes) do
        table.insert(details, change.detail)
        table.insert(bySide[change.side], change.detail)
    end
    self.lastChangeDetails = details
    local side
    for _, side in ipairs({ "player", "target" }) do
        if table.getn(bySide[side]) > 0 then
            local state = self.lastChangeDetailsBySide[side]
            state.details = {}
            local detailIndex
            for detailIndex = 1, table.getn(bySide[side]) do
                table.insert(state.details, bySide[side][detailIndex])
            end
            state.pending = true
            state.revision = self.changeRevision
        end
    end
    self:AddHistoryEntry(details)

    -- A genuine offer change invalidates both players' previously observed acceptance.
    self.playerAccepted = false
    self.targetAccepted = false
    if snapshot then
        snapshot.playerAccepted = false
        snapshot.targetAccepted = false
    end

    if self.db.sound and PlaySound then pcall(PlaySound, "igMainMenuOptionCheckBoxOn") end
end

function TL:ScanAndCompare()
    if not self.active then return end
    local snapshot = self:BuildSnapshot()
    local signature = SnapshotSignature(snapshot)
    if not self.lastSnapshot then
        self.lastSnapshot = snapshot
        self.lastSnapshotSignature = signature
        self:RefreshUI(snapshot)
        return
    end

    if signature == self.lastSnapshotSignature then
        self.pendingSnapshot = nil
        self.pendingSignature = nil
        self.pendingCount = 0
        self:RefreshUI(snapshot)
        return
    end

    if signature == self.pendingSignature then
        self.pendingCount = self.pendingCount + 1
        self.pendingSnapshot = snapshot
    else
        self.pendingSignature = signature
        self.pendingSnapshot = snapshot
        self.pendingCount = 1
    end

    if self.pendingCount >= STABLE_SCANS_REQUIRED then
        local stableSnapshot = self.pendingSnapshot
        local stableSignature = self.pendingSignature
        -- Any observed offer mutation invalidates a previous all-accepted snapshot,
        -- even when the player has opted to ignore their own changes for alerts.
        self.tradeWasBothAccepted = false
        self.tradeCandidateSnapshot = nil
        local details = CompareSnapshots(self.lastSnapshot, stableSnapshot, self.db.ignoreOwnChanges == true)
        if table.getn(details) > 0 then self:HandleChanges(details, stableSnapshot) end
        stableSnapshot.playerAccepted = self.playerAccepted
        stableSnapshot.targetAccepted = self.targetAccepted
        self.lastSnapshot = stableSnapshot
        self.lastSnapshotSignature = stableSignature
        self.pendingSnapshot = nil
        self.pendingSignature = nil
        self.pendingCount = 0
        snapshot = stableSnapshot
    end
    self:RefreshUI(snapshot)
end

function TL:ScheduleScan(delay)
    if not self.active then return end
    self.scanDelay = tonumber(delay) or 0.12
end

function TL:StartTrade()
    if not self.enabled then
        if self.HideUI then self:HideUI() end
        return false
    end
    self.active = true
    self.tradeCancelled = false
    self.tradeWasBothAccepted = false
    self.tradeCandidateSnapshot = nil
    self.tradeFinalized = false
    self.tradeProfileAtStart = self:GetActiveProfileName()
    self.tradeCharacterAtStart = (UnitName and UnitName("player")) or "Unknown"
    self.lastSnapshot = nil
    self.lastSnapshotSignature = nil
    self.pendingSnapshot = nil
    self.pendingSignature = nil
    self.pendingCount = 0
    self.history = {}
    self.changeRevision = 0
    self.acknowledgedRevision = 0
    self.warningPending = false
    self.lastChangeDetails = {}
    self.lastChangeDetailsBySide = { player = { details = {}, pending = false, revision = 0 }, target = { details = {}, pending = false, revision = 0 } }
    self.warningTimer = nil
    self.playerAccepted = false
    self.targetAccepted = false
    self.scanDelay = nil
    self.pollElapsed = 0
    if self.ShowUI then self:ShowUI() end
    self:ScanAndCompare()
    self:ScheduleScan(0.12)
end

function TL:FinalizeTrade(successSignal)
    if self.tradeFinalized then return false end
    self.tradeFinalized = true
    if not self.active or self.tradeCancelled or not successSignal or not self.tradeWasBothAccepted then
        return false
    end
    local snapshot = self.tradeCandidateSnapshot or self.lastSnapshot
    if not snapshot and self.BuildSnapshot then snapshot = self:BuildSnapshot() end
    if not snapshot then return false end
    if type(self.RecordCompletedTrade) == "function" then
        return self:RecordCompletedTrade(snapshot)
    end
    return false
end

function TL:EndTrade()
    if not self.active then
        if self.HideUI then self:HideUI() end
        return
    end
    self.active = false
    self.lastSnapshot = nil
    self.lastSnapshotSignature = nil
    self.pendingSnapshot = nil
    self.pendingSignature = nil
    self.pendingCount = 0
    self.history = {}
    self.changeRevision = 0
    self.acknowledgedRevision = 0
    self.warningPending = false
    self.lastChangeDetails = {}
    self.lastChangeDetailsBySide = { player = { details = {}, pending = false, revision = 0 }, target = { details = {}, pending = false, revision = 0 } }
    self.warningTimer = nil
    self.playerAccepted = false
    self.targetAccepted = false
    self.scanDelay = nil
    self.pollElapsed = 0
    self.tradeCandidateSnapshot = nil
    self.tradeProfileAtStart = nil
    self.tradeCharacterAtStart = nil
    self.tradeWasBothAccepted = false
    self.tradeCancelled = false
    if self.HideUI then self:HideUI() end
end

function TL:GetStatusText()
    if self.warningPending then
        if self.db.mode == "review" then return "Changes detected - review acknowledgment needed." end
        return "Trade contents changed - alert clears automatically."
    end
    if self.playerAccepted and self.targetAccepted then return "Both players accepted. Verify the current offer."
    elseif self.playerAccepted then return "You accepted; waiting for the other player."
    elseif self.targetAccepted then return "Your partner accepted. Review the current offer."
    end
    return "Monitoring both offers for changes."
end

function TL:AcknowledgeChanges(silent)
    if not self.warningPending then return end
    self.acknowledgedRevision = self.changeRevision
    self.warningPending = false
    self.warningTimer = nil
    local side
    for _, side in ipairs({ "player", "target" }) do
        if self.lastChangeDetailsBySide[side] then
            self.lastChangeDetailsBySide[side].pending = false
        end
    end
    self:RefreshUI(self.lastSnapshot)
    if not silent and self.db.mode == "review" then
        self:Print("Changes marked as reviewed. This does not accept or block the Blizzard trade.")
    end
end

function TL:ToggleMode(mode)
    if mode == "info" or mode == "review" then self.db.mode = mode
    elseif self.db.mode == "info" then self.db.mode = "review"
    else self.db.mode = "info" end
    if self.db.mode == "review" then
        self.warningTimer = nil
    elseif self.warningPending then
        self.warningTimer = 5
    end
    self:RefreshAll()
    self:Print("Mode set to " .. (self.db.mode == "review" and "Review Confirmation (persistent acknowledgment)" or "Informational (alert auto-clears after 5 seconds)") .. ".")
end

function TL:ToggleSound()
    self:UpdateSetting("sound", not self.db.sound)
    self:Print("Change alert sound " .. (self.db.sound and "enabled" or "disabled") .. ".")
end

function TL:ToggleHistory()
    self:UpdateSetting("showHistory", not self.db.showHistory)
    self:Print("Change history " .. (self.db.showHistory and "shown" or "hidden") .. ".")
end

local eventFrame = CreateFrame("Frame", "TradeLensEventFrame")
TL.eventFrame = eventFrame
local events = {
    "TRADE_SHOW",
    "TRADE_CLOSED",
    "TRADE_REQUEST_CANCEL",
    "TRADE_ACCEPT_UPDATE",
    "TRADE_PLAYER_ITEM_CHANGED",
    "TRADE_TARGET_ITEM_CHANGED",
    "PLAYER_TRADE_MONEY",
    "TRADE_MONEY_CHANGED",
}
local eventIndex
for eventIndex = 1, table.getn(events) do pcall(eventFrame.RegisterEvent, eventFrame, events[eventIndex]) end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if not TL.enabled then return end
    if event == "TRADE_SHOW" then
        TL:StartTrade()
    elseif event == "TRADE_CLOSED" then
        if TL.active then
            -- In Wrath 3.3.5a there is no universal explicit success payload on
            -- TRADE_CLOSED. Require both accept flags to have been observed and
            -- no later offer mutation/cancel before committing the ledger entry.
            TL:FinalizeTrade(TL.tradeWasBothAccepted == true)
            TL:EndTrade()
        end
    elseif event == "TRADE_REQUEST_CANCEL" then
        TL.tradeCancelled = true
        if TL.active then TL:EndTrade() end
    elseif event == "TRADE_ACCEPT_UPDATE" then
        local playerAccepted, targetAccepted = ...
        TL.playerAccepted = ToBoolean(playerAccepted)
        TL.targetAccepted = ToBoolean(targetAccepted)
        if TL.playerAccepted and TL.targetAccepted and TL.active then
            TL.tradeWasBothAccepted = true
            TL.tradeCandidateSnapshot = TL:BuildSnapshot()
            TL.tradeCandidateProfile = TL:GetActiveProfileName()
            TL.tradeCandidateCharacter = (UnitName and UnitName("player")) or "Unknown"
            -- Treat the both-accepted snapshot as the final observed offer so a
            -- delayed poll cannot mistake it for a post-accept mutation.
            if TL.tradeCandidateSnapshot then
                TL.tradeCandidateSnapshot.playerAccepted = true
                TL.tradeCandidateSnapshot.targetAccepted = true
                TL.lastSnapshot = TL.tradeCandidateSnapshot
                TL.lastSnapshotSignature = SnapshotSignature(TL.tradeCandidateSnapshot)
                TL.pendingSnapshot = nil
                TL.pendingSignature = nil
                TL.pendingCount = 0
            end
        elseif not (TL.playerAccepted and TL.targetAccepted) then
            TL.tradeWasBothAccepted = false
            TL.tradeCandidateSnapshot = nil
        end
        if TL.lastSnapshot then
            TL.lastSnapshot.playerAccepted = TL.playerAccepted
            TL.lastSnapshot.targetAccepted = TL.targetAccepted
        end
        TL:RefreshUI(TL.lastSnapshot)
    elseif TL.active then
        TL:ScheduleScan(0.12)
    end
end)

eventFrame:SetScript("OnUpdate", function(self, elapsed)
    if not TL.active then return end
    if TL.warningTimer then
        TL.warningTimer = TL.warningTimer - elapsed
        if TL.warningTimer <= 0 and TL.db.mode == "info" and TL.warningPending then
            TL:AcknowledgeChanges(true)
        end
    end
    if TL.scanDelay then
        TL.scanDelay = TL.scanDelay - elapsed
        if TL.scanDelay <= 0 then
            TL.scanDelay = nil
            TL:ScanAndCompare()
        end
    end
    TL.pollElapsed = TL.pollElapsed + elapsed
    if TL.pollElapsed >= 0.35 then
        TL.pollElapsed = 0
        if not TL.scanDelay then TL:ScanAndCompare() end
    end
end)

SLASH_TRADELENS1 = "/tradelens"
SLASH_TRADELENS2 = "/tlens"
SlashCmdList["TRADELENS"] = function(message)
    local command = string.lower(Trim(message))
    if command == "mode" then TL:ToggleMode()
    elseif command == "info" then TL:ToggleMode("info")
    elseif command == "review" then TL:ToggleMode("review")
    elseif command == "sound" then TL:ToggleSound()
    elseif command == "history" then TL:ToggleHistory()
    elseif command == "config" or command == "options" or command == "gui" then
        TL:OpenConfig()
    elseif command == "ledger" or command == "trades" then
        TL:OpenLedger()
    elseif command == "enable" or command == "on" then
        TL:SetEnabled(true)
    elseif command == "disable" or command == "off" then
        TL:SetEnabled(false)
    elseif command == "status" then
        TL:Print("Addon: " .. (TL.enabled and "enabled" or "disabled") .. "; profile: " .. TL:GetActiveProfileName() .. "; mode: " .. (TL.db.mode == "review" and "Review Confirmation" or "Informational") .. "; sound: " .. (TL.db.sound and "on" or "off") .. "; history: " .. (TL.db.showHistory and "on" or "off") .. ".")
    else
        TL:Print("Commands: /tradelens config | ledger | enable | disable | mode | info | review | sound | history | status")
        TL:Print("Trade Ledger records only trades where both accept states were observed before TRADE_CLOSED; private-server event behavior may vary.")
        TL:Print("Profiles and settings are global. Review mode cannot block Blizzard's protected Accept control.")
    end
end
