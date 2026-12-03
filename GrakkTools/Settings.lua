local _, GT = ...
local window, refreshers, pages, navigation = nil, {}, {}, {}
local WIDTH, HEIGHT = 620, 752
local colors = {
    background = { 0.045, 0.06, 0.085, 0.99 },
    panel = { 0.085, 0.11, 0.15, 1 },
    input = { 0.03, 0.045, 0.065, 1 },
    border = { 0.19, 0.25, 0.33, 1 },
    accent = { 0.55, 0.81, 1, 1 },
    selected = { 0.12, 0.23, 0.34, 1 },
    text = { 0.93, 0.95, 0.98, 1 },
    muted = { 0.65, 0.72, 0.81, 1 },
}

local function Rule(parent, x, y, width, color)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", x, -y)
    rule:SetSize(width, 1)
    rule:SetColorTexture(unpack(color or colors.border))
    return rule
end

local function Paint(frame, color)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(unpack(color))
    frame:SetBackdropBorderColor(unpack(colors.border))
end
local function Label(parent, text, x, y, font, color, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, -y)
    label:SetTextColor(unpack(color or colors.text))
    label:SetJustifyH("LEFT")
    if width then label:SetWidth(width); label:SetWordWrap(true) end
    label:SetText(text)
    return label
end
local function Button(parent, text, x, y, width, callback, primary)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetPoint("TOPLEFT", x, -y)
    button:SetSize(width, 30)
    Paint(button, primary and colors.selected or colors.panel)
    button.label = Label(button, text, 0, 0, nil, primary and colors.accent)
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER")
    button:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(colors.accent)) end)
    button:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(colors.border)) end)
    button:SetScript("OnClick", callback)
    return button
end
local function Edit(parent, x, y, width, maxBytes)
    local edit = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    edit:SetPoint("TOPLEFT", x, -y)
    edit:SetSize(width, 32)
    Paint(edit, colors.input)
    edit:SetFontObject("GameFontHighlight")
    edit:SetTextInsets(10, 10, 0, 0)
    edit:SetAutoFocus(false)
    if maxBytes ~= false then edit:SetMaxBytes(maxBytes or 180) end
    edit:SetScript("OnEnterPressed", edit.ClearFocus)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(colors.accent)) end)
    return edit
end
local function Refresh()
    for _, refresh in ipairs(refreshers) do refresh() end
end
local function Checkbox(parent, key, text, y, changed)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", -3, -y)
    check:SetSize(26, 26)
    Label(check, text, 30, 6, "GameFontHighlight")
    check:SetScript("OnClick", function(self)
        GT.db[key] = self:GetChecked() and true or false
        if changed then changed() end
    end)
    refreshers[#refreshers + 1] = function() check:SetChecked(GT.db[key]) end
end
local function Message(parent, key, title, y, hint)
    Label(parent, title, 0, y, "GameFontNormal", colors.muted)
    local edit = Edit(parent, 0, y + 21, 556)
    edit:SetScript("OnTextChanged", function(self, user)
        if user then GT.db[key] = GT.SaveMessage(self:GetText()) end
    end)
    edit:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(colors.border)) end)
    refreshers[#refreshers + 1] = function() edit:SetText(GT.db[key]) end
    if hint then Label(parent, hint, 0, y + 61, nil, colors.muted) end
end
local function Delay(parent, key, y, maximum, changed)
    Label(parent, "Delay before sending", 0, y + 6, "GameFontHighlight")
    local edit = Edit(parent, 426, y, 68, 5)
    Label(parent, "seconds", 504, y + 10, nil, colors.muted)
    edit:SetScript("OnEditFocusLost", function(self)
        local previous = GT.db[key]
        GT.db[key] = GT.NormalizeDelay(tonumber(self:GetText()), previous, maximum)
        if changed and GT.db[key] ~= previous then changed() end
        self:SetText(tostring(GT.db[key]))
        self:SetBackdropBorderColor(unpack(colors.border))
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(GT.db[key])); self:ClearFocus()
    end)
    refreshers[#refreshers + 1] = function() edit:SetText(tostring(GT.db[key])) end
    Label(parent, "0-" .. maximum .. " seconds. Applies to newly queued messages.", 0, y + 35, nil, colors.muted)
end
local function Channel(parent, key, y, changed)
    Label(parent, "Chat destination", 0, y + 9, "GameFontHighlight")
    local button
    button = Button(parent, "", 244, y, 312, function()
        local index = 1
        for i, value in ipairs(GT.channels) do if value == GT.db[key] then index = i; break end end
        GT.db[key] = GT.channels[index % #GT.channels + 1]
        button.label:SetText(GT.channelLabels[GT.db[key]])
        if changed then changed() end
    end)
    refreshers[#refreshers + 1] = function() button.label:SetText(GT.channelLabels[GT.db[key]]) end
end
local function Reset(prefix, changed)
    for key, value in pairs(GT.defaults) do
        if key:sub(1, #prefix) == prefix then GT.db[key] = value end
    end
    if changed then changed() end
    Refresh()
end

function GT.CreateSettings()
    if window then return end
    window = CreateFrame("Frame", "GrakkToolsSettings", UIParent, "BackdropTemplate")
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    if GetScreenWidth and GetScreenHeight then
        window:SetScale(math.min(1, (GetScreenWidth() - 24) / WIDTH, (GetScreenHeight() - 24) / HEIGHT))
    end
    Paint(window, colors.background)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    tinsert(UISpecialFrames, "GrakkToolsSettings")

    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT")
    header:SetSize(WIDTH, 72)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    Label(header, "GrakkTools", 32, 24, "GameFontNormalHuge", colors.text)
    Button(header, "Close", 516, 22, 72, function() window:Hide() end)

    local function Select(index)
        for i, page in ipairs(pages) do
            page:SetShown(i == index)
            navigation[i]:SetBackdropColor(unpack(i == index and colors.selected or colors.background))
            navigation[i].label:SetTextColor(unpack(i == index and colors.accent or colors.muted))
        end
        if index == 2 then GT.RefreshLootList() end
        if index == 4 then GT.RefreshRuns() end
    end

    Rule(window, 32, 122, 556)
    for i, title in ipairs({ "AutoGreet", "Loot Watch", "Bloodlust", "Mythic+ Runs" }) do
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", 32, -146)
        page:SetSize(556, 570)
        pages[i] = page
        navigation[i] = Button(window, title, 32 + (i - 1) * 144, 78, 136, function() Select(i) end)
    end

    local greetChanged = GT.AutoGreet.SettingsChanged
    local lootChanged = GT.LootWatch.SettingsChanged
    local page = pages[1]
    Label(page, "Group greetings", 0, 0, "GameFontNormalLarge")
    Label(page, "Send a greeting when you join a new group.", 0, 26, nil, colors.muted)
    Checkbox(page, "greetEnabled", "Enable automatic greetings", 58, greetChanged)
    Rule(page, 0, 98, 556)
    Message(page, "greetMessage", "Greeting message", 124, "Leave blank to skip sending.")
    Message(page, "greetCyrillicMessage", "Extra greeting for Cyrillic names", 212,
        "Sent once if a party member has a Cyrillic name. Leave blank to skip.")
    Channel(page, "greetChannel", 312, greetChanged)
    Delay(page, "greetDelay", 362, 30, greetChanged)
    Rule(page, 0, 450, 556)
    Button(page, "Preview messages", 0, 472, 166, GT.AutoGreet.Test, true)
    Button(page, "Reset defaults", 412, 472, 144, function() Reset("greet", greetChanged) end)

    page = pages[2]
    Label(page, "Mythic+ wish list", 0, 0, "GameFontNormalLarge")
    local list = CreateFrame("Frame", nil, page)
    list:SetAllPoints()
    local options = CreateFrame("Frame", nil, page)
    options:SetAllPoints()
    options:Hide()

    Button(page, "Whisper settings", 412, 0, 144, function(self)
        local showOptions = not options:IsShown()
        list:SetShown(not showOptions)
        options:SetShown(showOptions)
        self.label:SetText(showOptions and "Back to wish list" or "Whisper settings")
        if not showOptions then GT.RefreshLootList() end
    end)
    local add = Edit(list, 0, 52, 242, false)
    local notice = Label(list, "Paste item links, IDs, or an exported wish list.", 0, 90, nil, colors.muted)
    local function AddIDs()
        local imported, errorMessage = GT.LootWatch.Import(add:GetText())
        if not imported then notice:SetText(errorMessage); return end
        add:SetText(""); add:ClearFocus()
        notice:SetText("Wish list updated.")
        GT.RefreshLootList()
    end
    add:SetScript("OnEnterPressed", AddIDs)
    Button(list, "Import / Add", 250, 52, 106, AddIDs, true)
    Button(list, "Export", 364, 52, 92, function()
        local exported = GT.LootWatch.Export()
        if exported == "" then notice:SetText("The wish list is empty or invalid."); return end
        add:SetText(exported)
        add:SetFocus()
        add:HighlightText()
        notice:SetText("Copy the selected text to share your wish list.")
    end)
    Button(list, "Retry names", 464, 52, 92, function() GT.LootWatch.RetryItems() end)
    local listHeight = 450
    local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -112)
    scroll:SetSize(530, listHeight)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(530, 1)
    scroll:SetScrollChild(content)
    local rows = {}
    local empty = Label(content, "Your wish list is empty.\nAdd an item ID above to start tracking.", 18, 28, "GameFontHighlight", colors.muted, 460)
    local function Remove(id)
        local parsed = GT.LootWatch.ParseIDs(GT.db.lootItemIDs) or {}
        parsed[id] = nil
        local values = {}
        for itemID in pairs(parsed) do values[#values + 1] = tostring(itemID) end
        local _, normalized = GT.LootWatch.ParseIDs(table.concat(values, ","))
        GT.db.lootItemIDs = normalized
        GT.db.lootReasons[id] = nil
        GT.LootWatch.SettingsChanged()
        GT.RefreshLootList()
    end
    function GT.RefreshLootList()
        if not window:IsShown() or not pages[2]:IsShown() or not list:IsShown() then return end
        local parsed = GT.LootWatch.ParseIDs(GT.db.lootItemIDs) or {}
        local ordered = {}
        for id in pairs(parsed) do ordered[#ordered + 1] = id end
        table.sort(ordered)
        empty:SetShown(#ordered == 0)
        local y = 0
        for i, id in ipairs(ordered) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Frame", nil, content, "BackdropTemplate")
                Paint(row, colors.panel)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetPoint("LEFT", 12, 0)
                row.icon:SetSize(44, 44)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = Label(row, "", 68, 12, "GameFontNormalLarge", colors.text, 398)
                row.meta = Label(row, "", 68, 36, "GameFontHighlight", colors.muted)
                row.reason = Button(row, "", 360, 28, 104, function(self)
                    local nextReason = GT.LootWatch.Reason(row.itemID) % #GT.LootWatch.reasons + 1
                    GT.db.lootReasons[row.itemID] = nextReason
                    self.label:SetText(GT.LootWatch.reasons[nextReason])
                end)
                row.remove = Button(row, "X", 480, 15, 28, function() Remove(row.itemID) end)
                row:EnableMouse(true)
                row:SetScript("OnEnter", function(self)
                    if self.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show() end
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            local name, icon, link = GT.LootWatch.ItemDetails(id)
            local owned, status = GT.LootWatch.Ownership(id)
            row.itemID, row.link = id, link
            row.name:SetText(name); row.icon:SetTexture(icon or 134400)
            row.reason.label:SetText(GT.LootWatch.reasons[GT.LootWatch.Reason(id)])
            local nameHeight = math.max(14, row.name:GetStringHeight())
            row.reason:ClearAllPoints()
            row.reason:SetPoint("TOPLEFT", 360, -(nameHeight + 12))
            row.meta:ClearAllPoints(); row.meta:SetPoint("TOPLEFT", 68, -(18 + nameHeight))
            row.meta:SetText("ID " .. id .. "   /   " .. status)
            row.meta:SetTextColor(unpack(owned and { 0.40, 0.83, 0.69, 1 } or colors.muted))
            local height = math.max(64, nameHeight + 46)
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y); row:SetSize(530, height); row:Show()
            y = y + height + 6
        end
        for i = #ordered + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(listHeight, y))
        scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, y - listHeight)))
    end
    refreshers[#refreshers + 1] = GT.RefreshLootList
    Checkbox(options, "lootEnabled", "Enable automatic loot whispers", 52, lootChanged)
    Checkbox(options, "lootSkipOwned", "Skip items in my bags or equipped", 80, lootChanged)
    Rule(options, 0, 122, 556)
    Message(options, "lootMessage", "Main spec whisper", 144, "Use %item to insert the item name in any template.")
    Message(options, "lootOffSpecMessage", "Off-spec whisper", 228)
    Message(options, "lootTransmogMessage", "Transmog whisper", 294)
    Delay(options, "lootDelay", 372, 60)
    Button(options, "Preview messages", 0, 450, 166, GT.LootWatch.Test, true)
    Button(options, "Reset defaults", 412, 450, 144, function()
        notice:SetText("Paste item links, IDs, or an exported wish list.")
        add:SetText("")
        GT.db.lootReasons = {}
        Reset("loot", lootChanged)
    end)
    page = pages[3]
    Label(page, "Bloodlust readiness", 0, 0, "GameFontNormalLarge")
    Label(page, "Announce when your Bloodlust lockout expires.", 0, 26, nil, colors.muted)
    Checkbox(page, "bloodlustEnabled", "Enable Bloodlust announcements", 58)
    Rule(page, 0, 98, 556)
    Message(page, "bloodlustMessage", "Ready message", 124, "Leave blank to skip sending.")
    Label(page, "Sends to your group chat, or to your own chat when solo.", 0, 220, nil, colors.muted)
    Button(page, "Preview alert", 0, 258, 135, function() GT.Bloodlust.Test(false) end)
    Button(page, "Send test", 145, 258, 112, function() GT.Bloodlust.Test(true) end)
    Button(page, "Reset defaults", 412, 258, 144, function() Reset("bloodlust", GT.Bloodlust.ResetPanel) end)
    Checkbox(page, "bloodlustPanel", "Show Bloodlust countdown while grouped", 318, GT.Bloodlust.RefreshPanel)
    Checkbox(page, "bloodlustPanelLocked", "Lock panel position", 352, GT.Bloodlust.RefreshPanel)
    Checkbox(page, "bloodlustPanelMythicOnly", "Show panel only during an active Mythic+ key", 386, GT.Bloodlust.RefreshPanel)
    Button(page, "Reset position", 0, 426, 135, GT.Bloodlust.ResetPanel)

    page = pages[4]
    local runs = CreateFrame("Frame", nil, page)
    runs:SetAllPoints()
    local thanks = CreateFrame("Frame", nil, page)
    thanks:SetAllPoints()
    thanks:Hide()
    Button(page, "Thanks settings", 412, 0, 144, function(self)
        local showThanks = not thanks:IsShown()
        runs:SetShown(not showThanks)
        thanks:SetShown(showThanks)
        self.label:SetText(showThanks and "Back to runs" or "Thanks settings")
        if not showThanks then GT.RefreshRuns() end
    end)
    Label(runs, "Mythic+ Runs", 0, 0, "GameFontNormalLarge")
    local runScroll = CreateFrame("ScrollFrame", nil, runs, "UIPanelScrollFrameTemplate")
    runScroll:SetPoint("TOPLEFT", 0, -44)
    runScroll:SetSize(530, 520)
    local runContent = CreateFrame("Frame", nil, runScroll)
    runContent:SetSize(530, 1)
    runScroll:SetScrollChild(runContent)

    Label(runContent, "Loot Watch inbox", 0, 0, "GameFontNormal")
    local noDrops = Label(runContent, "No watched drops in this run.", 0, 27, nil, colors.muted)
    local historyHeading = Label(runContent, "Recent runs", 0, 0, "GameFontNormal")
    local noRuns = Label(runContent, "No completed keys recorded yet.", 0, 0, nil, colors.muted)
    local inboxRows, historyRows = {}, {}
    local filters = CreateFrame("Frame", nil, runContent)
    filters:SetSize(530, 55)
    Label(filters, "Dungeon", 0, 0, nil, colors.muted)
    Label(filters, "Watched item", 188, 0, nil, colors.muted)
    Label(filters, "Result", 376, 0, nil, colors.muted)
    local dungeonFilter = Edit(filters, 0, 17, 176)
    local itemFilter = Edit(filters, 188, 17, 176)
    local outcomes = { "All results", "Timed", "Overtime" }
    local outcome = 1
    Button(filters, outcomes[outcome], 376, 17, 142, function(self)
        outcome = outcome % #outcomes + 1
        self.label:SetText(outcomes[outcome])
        GT.RefreshRuns()
    end)
    for _, edit in ipairs({ dungeonFilter, itemFilter }) do
        edit:SetScript("OnTextChanged", function() GT.RefreshRuns() end)
    end

    local function Matches(text, query)
        local lower = strlower or string.lower
        return lower(text):find(query, 1, true) ~= nil
    end

    function GT.RefreshRuns()
        if not window:IsShown() or not page:IsShown() or not runs:IsShown() then return end
        local drops = GT.LootWatch.Inbox()
        noDrops:SetShown(#drops == 0)
        local y = 24
        for i, drop in ipairs(drops) do
            local row = inboxRows[i]
            if not row then
                row = CreateFrame("Frame", nil, runContent)
                row:SetSize(530, 38)
                row.text = Label(row, "", 0, 3, nil, colors.text, 314)
                row.status = Button(row, "", 322, 0, 92, function(self)
                    GT.LootWatch.AdvanceStatus(row.drop)
                    self.label:SetText(GT.LootWatch.statuses[row.drop.status])
                end)
                Button(row, "Whisper", 424, 0, 94, function() GT.LootWatch.Whisper(row.drop) end)
                inboxRows[i] = row
            end
            row.drop = drop
            row.status.label:SetText(GT.LootWatch.statuses[drop.status])
            row.text:SetText(drop.name .. "\n" .. drop.recipient)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:Show()
            y = y + math.max(38, row.text:GetStringHeight() + 8)
        end
        for i = #drops + 1, #inboxRows do inboxRows[i]:Hide() end
        y = y + 24
        historyHeading:ClearAllPoints()
        historyHeading:SetPoint("TOPLEFT", 0, -y)
        y = y + 25
        filters:ClearAllPoints()
        filters:SetPoint("TOPLEFT", 0, -y)
        y = y + 60
        local history = GT.db.runHistory
        noRuns:ClearAllPoints()
        noRuns:SetPoint("TOPLEFT", 0, -y)
        local lower = strlower or string.lower
        local dungeonQuery = lower(dungeonFilter:GetText()):match("^%s*(.-)%s*$")
        local itemQuery = lower(itemFilter:GetText()):match("^%s*(.-)%s*$")
        local i = 0
        for _, run in ipairs(history) do
            local matchedItem = itemQuery == ""
            for _, item in ipairs(run.drops) do
                if Matches(item, itemQuery) then matchedItem = true; break end
            end
            local matchedOutcome = outcome == 1 or (outcome == 2 and run.onTime) or (outcome == 3 and not run.onTime)
            if matchedItem and matchedOutcome and Matches(run.name, dungeonQuery) then
                i = i + 1
                local label = historyRows[i]
                if not label then
                    label = Label(runContent, "", 0, 0, "GameFontHighlight", colors.text, 510)
                    historyRows[i] = label
                end
                local seconds = math.floor(run.time / 1000)
                local summary = ("%s +%d   %d:%02d   %s"):format(run.name, run.level, math.floor(seconds / 60),
                    seconds % 60, run.onTime and "Timed" or "Overtime")
                local loot = #run.drops > 0 and table.concat(run.drops, ", ") or "No watched drops"
                label:SetText(summary .. "\n" .. loot)
                label:ClearAllPoints()
                label:SetPoint("TOPLEFT", 0, -y)
                label:Show()
                y = y + label:GetStringHeight() + 12
            end
        end
        noRuns:SetText(#history == 0 and "No completed keys recorded yet." or "No runs match these filters.")
        noRuns:SetShown(i == 0)
        for index = i + 1, #historyRows do historyRows[index]:Hide() end
        runContent:SetHeight(math.max(520, y + 24))
        runScroll:SetVerticalScroll(math.min(runScroll:GetVerticalScroll(), math.max(0, y + 24 - 520)))
    end
    refreshers[#refreshers + 1] = GT.RefreshRuns

    Checkbox(thanks, "thanksEnabled", "Send thanks after a completed keystone", 52)
    Message(thanks, "thanksMessage", "Thanks message", 98, "Leave blank to skip sending.")
    Channel(thanks, "thanksChannel", 200)
    Button(thanks, "Preview message", 0, 260, 166, function()
        local message = GT.db.thanksMessage
        GT.Print("[Thanks preview] " .. (message:find("%S") and message or "(blank)"))
    end, true)
    Button(thanks, "Reset defaults", 412, 260, 144, function() Reset("thanks") end)

    window:SetScript("OnShow", Refresh)
    window:Hide()
    Select(1)
end

function GT.ToggleSettings()
    if not window then GT.CreateSettings() end
    window:SetShown(not window:IsShown())
end
