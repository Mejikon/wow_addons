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
local function ChoiceIndex(choices, selected)
    for index, choice in ipairs(choices) do
        if choice == selected then return index end
    end
end

local function CycleChoice(choices, selected, step)
    local index = ChoiceIndex(choices, selected)
    if not index then return choices[1] end
    return choices[(index - 1 + (step or 1)) % #choices + 1]
end

local function PlaceRow(row, y, height, x)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", x or 0, -y)
    row:SetHeight(height)
    row:Show()
    return y + height
end

local function HideUnusedRows(rows, used)
    for index = used + 1, #rows do rows[index]:Hide() end
end

local function SizeScrollContent(scroll, content, viewportHeight, usedHeight)
    content:SetHeight(math.max(viewportHeight, usedHeight))
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, usedHeight - viewportHeight)))
end

local function Channel(parent, key, y, changed)
    Label(parent, "Chat destination", 0, y + 9, "GameFontHighlight")
    local button = Button(parent, "", 244, y, 312, function(self)
        GT.db[key] = CycleChoice(GT.channels, GT.db[key])
        self.label:SetText(GT.channelLabels[GT.db[key]])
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

local function RatingChart(parent)
    local chart = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    chart:SetSize(518, 184)
    Paint(chart, colors.panel)
    local title = Label(chart, "", 12, 9, "GameFontNormal", colors.text)
    local startDate = Label(chart, "", 58, 160, nil, colors.muted)
    local endDate = Label(chart, "", 0, 0, nil, colors.muted)
    endDate:ClearAllPoints()
    endDate:SetPoint("TOPRIGHT", chart, "TOPRIGHT", -17, -160)
    local plotLeft, plotWidth, plotTop, plotHeight = 58, 443, 42, 105
    local grid = {}
    for i = 0, 3 do
        local y = plotTop + i * plotHeight / 3
        Rule(chart, plotLeft, y, plotWidth)
        grid[i + 1] = Label(chart, "", 12, y - 6, nil, colors.muted)
    end
    local dots, lines = {}, {}

    local function DrawSegment(index, x1, y1, x2, y2)
        local line = lines[index]
        if not line then
            line = chart:CreateLine(nil, "ARTWORK")
            line:SetColorTexture(unpack(colors.accent))
            line:SetThickness(2)
            lines[index] = line
        end
        line:SetStartPoint("TOPLEFT", chart, x1, y1)
        line:SetEndPoint("TOPLEFT", chart, x2, y2)
        line:SetShown(x1 ~= x2 or y1 ~= y2)
    end

    return chart, function(points)
        chart:SetShown(#points > 0)
        if #points == 0 then return end
        local first, last = points[1], points[#points]
        local low, high = first.score, first.score
        for _, point in ipairs(points) do
            low, high = math.min(low, point.score), math.max(high, point.score)
        end
        if low == high then low, high = math.max(0, low - 10), high + 10 end
        title:SetText(("Mythic+ rating: %.0f (%+.0f)"):format(last.score, last.score - first.score))
        for i, label in ipairs(grid) do
            label:SetText(("%.0f"):format(high - (i - 1) * (high - low) / 3))
        end
        startDate:SetText(date("%d %b %Y", first.at))
        endDate:SetText(first.at ~= last.at and date("%d %b %Y", last.at) or "")

        local previousX, previousY
        for i, point in ipairs(points) do
            local dot = dots[i]
            if not dot then
                dot = CreateFrame("Frame", nil, chart)
                dot:SetSize(14, 14)
                dot:EnableMouse(true)
                local marker = dot:CreateTexture(nil, "OVERLAY")
                marker:SetSize(6, 6)
                marker:SetPoint("CENTER")
                marker:SetColorTexture(unpack(colors.accent))
                dot.marker = marker
                dot:SetScript("OnEnter", function(self)
                    local sample = self.point
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(("Rating %.0f"):format(sample.score))
                    GameTooltip:AddLine(date("%d %b %Y, %H:%M", sample.at), 1, 1, 1)
                    if sample.run then
                        GameTooltip:AddLine(("%s +%d"):format(sample.run.name, sample.run.level), 1, 1, 1)
                        if sample.run.scoreBefore then
                            GameTooltip:AddLine(("%+.0f rating"):format(sample.score - sample.run.scoreBefore), 1, 1, 1)
                        end
                    else
                        GameTooltip:AddLine("Before the first recorded run", 1, 1, 1)
                    end
                    GameTooltip:Show()
                end)
                dot:SetScript("OnLeave", function() GameTooltip:Hide() end)
                dot:SetScript("OnHide", function(self)
                    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
                end)
                dots[i] = dot
            end
            dot.point = point
            local x = plotLeft + plotWidth * (point.at - first.at) / math.max(1, last.at - first.at)
            local y = -plotTop - plotHeight * (high - point.score) / (high - low)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", chart, "TOPLEFT", x, y)
            local size = i == #points and 9 or 6
            dot.marker:SetSize(size, size)
            dot:Show()
            if i > 1 then
                DrawSegment(2 * i - 3, previousX, previousY, x, previousY)
                DrawSegment(2 * i - 2, x, previousY, x, y)
            end
            previousX, previousY = x, y
        end
        for i = #points + 1, #dots do dots[i]:Hide() end
        for i = 2 * #points - 1, #lines do lines[i]:Hide() end
    end
end

function GT.CreateSettings()
    if window then return end
    window = CreateFrame("Frame", "MejiToolsSettings", UIParent, "BackdropTemplate")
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
    tinsert(UISpecialFrames, "MejiToolsSettings")

    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT")
    header:SetSize(WIDTH, 72)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    Label(header, "MejiTools", 32, 24, "GameFontNormalHuge", colors.text)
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
    for i, title in ipairs({ "AutoGreet", "Loot Watch", "Bloodlust", "Mythic+ Runs", "Quality of Life", "Rotation", "Defensives" }) do
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", 32, -146)
        page:SetSize(556, 570)
        pages[i] = page
        navigation[i] = Button(window, title, 32 + (i - 1) * 80, 78, 77, function() Select(i) end)
    end

    local greetChanged = GT.AutoGreet.SettingsChanged
    local lootChanged = GT.LootWatch.SettingsChanged
    local page = pages[1]
    Label(page, "Group greetings", 0, 0, "GameFontNormalLarge")
    Label(page, "Send a greeting when you join a new group.", 0, 26, nil, colors.muted)
    Checkbox(page, "greetEnabled", "Enable automatic greetings", 58, greetChanged)
    Checkbox(page, "greetRegularEnabled", "Send the regular greeting", 87)
    Checkbox(page, "greetCyrillicEnabled", "Send the greeting for Cyrillic names", 116)
    Rule(page, 0, 154, 556)
    Message(page, "greetMessage", "Greeting message", 176, "Leave blank to skip sending.")
    Message(page, "greetCyrillicMessage", "Extra greeting for Cyrillic names", 264,
        "Sent once if a party member has a Cyrillic name. Leave blank to skip.")
    Channel(page, "greetChannel", 364, greetChanged)
    Delay(page, "greetDelay", 414, 30, greetChanged)
    Rule(page, 0, 502, 556)
    Button(page, "Preview messages", 0, 524, 166, GT.AutoGreet.Test, true)
    Button(page, "Reset defaults", 412, 524, 144, function() Reset("greet", greetChanged) end)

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
    local wishCharacter
    local wishPicker = Button(list, "", 138, 50, 418, function()
        wishCharacter = CycleChoice(GT.LootWatch.WishlistCharacters(), wishCharacter)
        GT.RefreshLootList()
    end)
    Label(list, "Character", 0, 59, "GameFontHighlight")
    local add = Edit(list, 0, 92, 242, false)
    local notice = Label(list, "Paste item links, IDs, or an exported wish list.", 0, 130, nil, colors.muted)
    local function AddIDs()
        local imported, errorMessage = GT.LootWatch.Import(add:GetText(), wishCharacter)
        if not imported then notice:SetText(errorMessage); return end
        add:SetText(""); add:ClearFocus()
        notice:SetText("Wish list updated.")
        GT.RefreshLootList()
    end
    add:SetScript("OnEnterPressed", AddIDs)
    Button(list, "Import / Add", 250, 92, 106, AddIDs, true)
    Button(list, "Export", 364, 92, 92, function()
        local exported = GT.LootWatch.Export(wishCharacter)
        if exported == "" then notice:SetText("The wish list is empty or invalid."); return end
        add:SetText(exported)
        add:SetFocus()
        add:HighlightText()
        notice:SetText("Copy the selected text to share your wish list.")
    end)
    Button(list, "Retry names", 464, 92, 92, function() GT.LootWatch.RetryItems() end)
    local listHeight = 410
    local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -152)
    scroll:SetSize(530, listHeight)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(530, 1)
    scroll:SetScrollChild(content)
    local rows = {}
    local empty = Label(content, "Your wish list is empty.\nAdd an item ID above to start tracking.", 18, 28, "GameFontHighlight", colors.muted, 460)
    local function Remove(id)
        local wishes = GT.LootWatch.WishList(wishCharacter)
        local parsed = GT.LootWatch.ParseIDs(wishes.itemIDs) or {}
        parsed[id] = nil
        local values = {}
        for itemID in pairs(parsed) do values[#values + 1] = tostring(itemID) end
        local _, normalized = GT.LootWatch.ParseIDs(table.concat(values, ","))
        wishes.itemIDs = normalized
        wishes.reasons[id] = nil
        GT.LootWatch.SettingsChanged()
        GT.RefreshLootList()
    end
    function GT.RefreshLootList()
        if not window:IsShown() or not pages[2]:IsShown() or not list:IsShown() then return end
        wishCharacter = wishCharacter or GT.LootWatch.CurrentCharacter()
        local current = GT.LootWatch.CurrentCharacter()
        wishPicker.label:SetText(wishCharacter or "Character unavailable")
        wishPicker:SetEnabled(#GT.LootWatch.WishlistCharacters() > 1)
        local parsed = GT.LootWatch.ParseIDs(GT.LootWatch.WishList(wishCharacter).itemIDs) or {}
        local ordered = {}
        for id in pairs(parsed) do ordered[#ordered + 1] = id end
        table.sort(ordered)
        empty:SetShown(#ordered == 0)
        local y = 0
        for i, id in ipairs(ordered) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Frame", nil, content, "BackdropTemplate")
                row:SetWidth(530)
                Paint(row, colors.panel)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetPoint("LEFT", 12, 0)
                row.icon:SetSize(44, 44)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = Label(row, "", 68, 12, "GameFontNormalLarge", colors.text, 398)
                row.meta = Label(row, "", 68, 36, "GameFontHighlight", colors.muted)
                row.reason = Button(row, "", 360, 28, 104, function(self)
                    local nextReason = GT.LootWatch.Reason(row.itemID, wishCharacter) % #GT.LootWatch.reasons + 1
                    GT.LootWatch.WishList(wishCharacter).reasons[row.itemID] = nextReason
                    self.label:SetText(GT.LootWatch.reasons[nextReason])
                end)
                row.remove = Button(row, "X", 480, 15, 28, function() Remove(row.itemID) end)
                row:EnableMouse(true)
                row:SetScript("OnEnter", function(self)
                    if not self.link then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetHyperlink(self.link)
                    GT.LootWatch.AddWishlistTooltip(self.itemID)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            local name, icon, link = GT.LootWatch.ItemDetails(id)
            local owned, status = GT.LootWatch.Ownership(id)
            row.itemID, row.link = id, link
            row.name:SetText(name); row.icon:SetTexture(icon or 134400)
            row.reason.label:SetText(GT.LootWatch.reasons[GT.LootWatch.Reason(id, wishCharacter)])
            local nameHeight = math.max(14, row.name:GetStringHeight())
            row.reason:ClearAllPoints()
            row.reason:SetPoint("TOPLEFT", 360, -(nameHeight + 12))
            row.meta:ClearAllPoints(); row.meta:SetPoint("TOPLEFT", 68, -(18 + nameHeight))
            row.meta:SetText("ID " .. id .. (wishCharacter == current and "   /   " .. status or ""))
            row.meta:SetTextColor(unpack(owned and { 0.40, 0.83, 0.69, 1 } or colors.muted))
            y = PlaceRow(row, y, math.max(64, nameHeight + 46)) + 6
        end
        HideUnusedRows(rows, #ordered)
        SizeScrollContent(scroll, content, listHeight, y)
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
        local wishes = GT.LootWatch.WishList(wishCharacter)
        wishes.itemIDs, wishes.reasons = "", {}
        Reset("loot", lootChanged)
    end)
    page = pages[3]
    Label(page, "Bloodlust readiness", 0, 0, "GameFontNormalLarge")
    Label(page, "Announce when your Bloodlust lockout expires.", 0, 26, nil, colors.muted)
    Checkbox(page, "bloodlustEnabled", "Enable Bloodlust announcements", 58)
    Rule(page, 0, 98, 556)
    Message(page, "bloodlustMessage", "Ready message", 124, "Leave blank to skip sending.")
    Channel(page, "bloodlustChannel", 214)
    Button(page, "Preview alert", 0, 258, 135, function() GT.Bloodlust.Test(false) end)
    Button(page, "Send test", 145, 258, 112, function() GT.Bloodlust.Test(true) end)
    Button(page, "Reset defaults", 412, 258, 144, function() Reset("bloodlust", GT.Bloodlust.ResetPanel) end)
    Label(page, "During a Mythic+ key, the alert also appears on screen.", 0, 298, nil, colors.muted)
    Checkbox(page, "bloodlustPanel", "Show Bloodlust countdown while grouped", 318, GT.Bloodlust.RefreshPanel)
    Checkbox(page, "bloodlustPanelLocked", "Lock panel position", 352, GT.Bloodlust.RefreshPanel)
    Checkbox(page, "bloodlustPanelMythicOnly", "Show panel only during an active Mythic+ key", 386, GT.Bloodlust.RefreshPanel)
    Button(page, "Reset position", 0, 426, 135, GT.Bloodlust.ResetPanel)
    local previewPanel = false
    local previewButton = Button(page, "Preview panel", 145, 426, 135, function(self)
        previewPanel = not previewPanel
        GT.Bloodlust.SetPanelPreview(previewPanel)
        self.label:SetText(previewPanel and "Finish moving" or "Preview panel")
    end)
    page:SetScript("OnHide", function()
        if not previewPanel then return end
        previewPanel = false
        GT.Bloodlust.SetPanelPreview(false)
        previewButton.label:SetText("Preview panel")
    end)
    Label(page, "Preview the panel and drag it with the left mouse button.", 0, 472, nil, colors.muted)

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
    local inboxRows, historyRows, historyItems = {}, {}, {}
    local filters = CreateFrame("Frame", nil, runContent)
    filters:SetSize(530, 55)
    Label(filters, "Dungeon", 0, 0, nil, colors.muted)
    Label(filters, "Watched item", 188, 0, nil, colors.muted)
    Label(filters, "Result", 376, 0, nil, colors.muted)
    local dungeonFilter = Edit(filters, 0, 17, 176)
    local itemFilter = Edit(filters, 188, 17, 176)
    local outcomes = { "All results", "Timed", "Overtime" }
    local outcome = outcomes[1]
    Button(filters, outcome, 376, 17, 142, function(self)
        outcome = CycleChoice(outcomes, outcome)
        self.label:SetText(outcome)
        GT.RefreshRuns()
    end)
    for _, edit in ipairs({ dungeonFilter, itemFilter }) do
        edit:SetScript("OnTextChanged", function() GT.RefreshRuns() end)
    end

    local characterPicker = CreateFrame("Frame", nil, runContent)
    characterPicker:SetSize(530, 32)
    local characterName = Label(characterPicker, "", 42, 7, "GameFontHighlight", colors.text, 244)
    local selection
    local characters = {}
    local season, seasons
    local function SwitchCharacter(step)
        if #characters < 2 then return end
        selection = CycleChoice(characters, selection, step)
        season = nil
        GT.RefreshRuns()
    end
    local previousCharacter = Button(characterPicker, "<", 0, 0, 32, function() SwitchCharacter(-1) end)
    local nextCharacter = Button(characterPicker, ">", 288, 0, 32, function() SwitchCharacter(1) end)
    local seasonButton = Button(characterPicker, "", 332, 0, 186, function()
        season = CycleChoice(seasons, season)
        GT.RefreshRuns()
    end)
    local chart, DrawChart = RatingChart(runContent)
    local noRating = Label(runContent, "Rating history starts with newly recorded runs.", 0, 0, nil, colors.muted)

    local noteDialog = CreateFrame("Frame", nil, runs, "BackdropTemplate")
    noteDialog:SetSize(520, 132)
    noteDialog:SetPoint("TOPLEFT", 12, -90)
    noteDialog:SetFrameStrata("FULLSCREEN_DIALOG")
    noteDialog:EnableMouse(true)
    Paint(noteDialog, colors.background)
    noteDialog:Hide()
    local noteTitle = Label(noteDialog, "", 12, 12, "GameFontNormalLarge", colors.text, 490)
    local noteEdit = Edit(noteDialog, 12, 44, 496)
    local noteRun
    local function SaveNote()
        GT.LootWatch.SaveDungeonNote(noteRun.mapID, noteRun.name, noteEdit:GetText())
        noteDialog:Hide()
    end
    local function OpenNote(run)
        noteRun = run
        noteTitle:SetText(run.name .. " notes")
        noteEdit:SetText(GT.LootWatch.DungeonNote(run.mapID, run.name))
        noteDialog:Show()
        noteEdit:SetFocus()
    end
    noteEdit:SetScript("OnEnterPressed", SaveNote)
    noteEdit:SetScript("OnEscapePressed", function() noteDialog:Hide() end)
    Button(noteDialog, "Save note", 12, 88, 110, SaveNote, true)
    Button(noteDialog, "Cancel", 132, 88, 90, function() noteDialog:Hide() end)

    local function Matches(text, query)
        local lower = strlower or string.lower
        return lower(text):find(query, 1, true) ~= nil
    end

    local function DropName(drop)
        return type(drop) == "string" and drop or drop.name
    end

    local function TooltipOnHover(row)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local drop = self.drop
            local link = type(drop) == "table" and drop.link
            if not link then
                local _, cachedLink = C_Item.GetItemInfo(DropName(drop))
                link = cachedLink
            end
            if not link then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(link)
            GT.LootWatch.AddWishlistTooltip(tonumber(link:match("item:(%d+)")))
            GameTooltip:Show()
        end)
        local function HideTooltip(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
        row:SetScript("OnLeave", HideTooltip)
        row:SetScript("OnHide", HideTooltip)
    end

    local function RunTime(seconds)
        seconds = math.floor(seconds)
        return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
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
                row:SetWidth(530)
                row.text = Label(row, "", 0, 3, nil, colors.text, 314)
                TooltipOnHover(row)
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
            y = PlaceRow(row, y, math.max(38, row.text:GetStringHeight() + 8))
        end
        HideUnusedRows(inboxRows, #drops)
        y = y + 24
        historyHeading:ClearAllPoints()
        historyHeading:SetPoint("TOPLEFT", 0, -y)
        y = y + 25
        characters = GT.LootWatch.HistoryCharacters()
        if not ChoiceIndex(characters, selection) then selection = characters[1] end
        characterPicker:ClearAllPoints()
        characterPicker:SetPoint("TOPLEFT", 0, -y)
        characterName:SetText(selection == "" and "Older runs (character unknown)" or selection or "Character unavailable")
        previousCharacter:SetEnabled(#characters > 1)
        nextCharacter:SetEnabled(#characters > 1)
        y = y + 41
        seasons = GT.LootWatch.Seasons(selection)
        if not ChoiceIndex(seasons, season) then season = seasons[1] end
        seasonButton.label:SetText(season and season > 0 and ("Season " .. season)
            or season == 0 and "Season unknown" or "No seasons")
        seasonButton:SetEnabled(#seasons > 1)

        local history = GT.LootWatch.RunHistory(selection)
        local points = GT.LootWatch.RatingPoints(history, season)
        DrawChart(points)
        noRating:SetShown(#points == 0)
        if #points > 0 then
            chart:ClearAllPoints()
            chart:SetPoint("TOPLEFT", 0, -y)
            y = y + chart:GetHeight() + 12
        else
            noRating:ClearAllPoints()
            noRating:SetPoint("TOPLEFT", 0, -y)
            y = y + 25
        end
        filters:ClearAllPoints()
        filters:SetPoint("TOPLEFT", 0, -y)
        y = y + 60
        noRuns:ClearAllPoints()
        noRuns:SetPoint("TOPLEFT", 0, -y)
        local lower = strlower or string.lower
        local dungeonQuery = lower(dungeonFilter:GetText()):match("^%s*(.-)%s*$")
        local itemQuery = lower(itemFilter:GetText()):match("^%s*(.-)%s*$")
        local i, itemIndex = 0, 0
        local displayedRecords = {}
        for _, run in ipairs(history) do
            local matchedItem = itemQuery == ""
            for _, item in ipairs(run.drops) do
                if Matches(DropName(item), itemQuery) then matchedItem = true; break end
            end
            local matchedOutcome = outcome == "All results" or outcome == (run.onTime and "Timed" or "Overtime")
            if (run.season or 0) == season and matchedItem and matchedOutcome and Matches(run.name, dungeonQuery) then
                i = i + 1
                local header = historyRows[i]
                if not header then
                    header = CreateFrame("Frame", nil, runContent)
                    header:SetWidth(518)
                    header.text = Label(header, "", 0, 0, "GameFontHighlight", colors.text, 421)
                    Button(header, "Note", 430, 0, 88, function() OpenNote(header.run) end)
                    historyRows[i] = header
                end
                header.run = run
                local limit = run.timeLimit and run.timeLimit > 0 and RunTime(run.timeLimit) or "—"
                local summary = ("%s +%d   %s / %s   %s"):format(run.name, run.level, RunTime(run.time / 1000),
                    limit, run.onTime and "Timed" or "Overtime")
                local dungeon = run.mapID or run.name
                if not displayedRecords[dungeon] then
                    displayedRecords[dungeon] = true
                    local highest, timed, fastest = GT.LootWatch.DungeonRecord(history, season, run.mapID, run.name)
                    local timedRecord = timed and ("+%d (%s)"):format(timed, RunTime(fastest / 1000)) or "—"
                    summary = summary .. ("\nSeason best: +%d   •   Timed: %s"):format(highest, timedRecord)
                end
                header.text:SetText(#run.drops > 0 and summary or summary .. "\nNo watched drops")
                y = PlaceRow(header, y, math.max(32, header.text:GetStringHeight() + 4))
                for _, drop in ipairs(run.drops) do
                    itemIndex = itemIndex + 1
                    local row = historyItems[itemIndex]
                    if not row then
                        row = CreateFrame("Frame", nil, runContent)
                        row:SetWidth(500)
                        row.text = Label(row, "", 0, 0, nil, colors.accent, 500)
                        TooltipOnHover(row)
                        historyItems[itemIndex] = row
                    end
                    row.drop = drop
                    row.text:SetText(DropName(drop))
                    y = PlaceRow(row, y, row.text:GetStringHeight() + 4, 12)
                end
                y = y + 8
            end
        end
        noRuns:SetText(#history == 0 and "No completed keys recorded yet." or "No runs match these filters.")
        noRuns:SetShown(i == 0)
        HideUnusedRows(historyRows, i)
        HideUnusedRows(historyItems, itemIndex)
        SizeScrollContent(runScroll, runContent, 520, y + 24)
    end
    refreshers[#refreshers + 1] = GT.RefreshRuns

    Checkbox(thanks, "thanksEnabled", "Send thanks after a completed keystone", 52)
    Message(thanks, "thanksMessage", "Thanks message", 98, "Leave blank to skip sending.")
    Channel(thanks, "thanksChannel", 200)
    Delay(thanks, "thanksDelay", 250, 60)
    Button(thanks, "Preview message", 0, 322, 166, function()
        local message = GT.db.thanksMessage
        GT.Print("[Thanks preview] " .. (message:find("%S") and message or "(blank)"))
    end, true)
    Button(thanks, "Reset defaults", 412, 322, 144, function() Reset("thanks") end)

    local qol = pages[5]
    Label(qol, "Quality of Life", 0, 0, "GameFontNormalLarge")
    Checkbox(qol, "qolAutoAcceptInvites", "Automatically accept group invitations", 45)
    Checkbox(qol, "qolFilterInvites", "Only auto-accept invitations from approved players", 79)
    Checkbox(qol, "qolInviteFriends", "Approve WoW and Battle.net friends", 115)
    Checkbox(qol, "qolInviteGuild", "Approve guild members", 149)
    Label(qol, "Approved character names", 0, 190, "GameFontNormal")
    local allowlist = Edit(qol, 0, 212, 556, 2048)
    allowlist:SetScript("OnTextChanged", function(self, user)
        if user then GT.db.qolInviteAllowlist = self:GetText() end
    end)
    refreshers[#refreshers + 1] = function() allowlist:SetText(GT.db.qolInviteAllowlist) end
    Label(qol, "Separate names with commas. Use Name-Realm for other realms.", 0, 252, nil, colors.muted)
    Rule(qol, 0, 284, 556)
    Checkbox(qol, "qolAutoAcceptQuests", "Automatically accept quests", 307)
    Checkbox(qol, "qolAutoTurnInQuests", "Automatically turn in completed quests", 341)
    Label(qol, "Hold Shift while interacting to handle quests manually.", 27, 378, nil, colors.muted)
    Label(qol, "Choose rewards yourself when there is more than one option.", 27, 400, nil, colors.muted)
    Rule(qol, 0, 434, 556)
    Checkbox(qol, "qolAutoAcceptRoleChecks", "Automatically confirm role checks", 456)
    Label(qol, "Confirms the roles already selected in the Group Finder.", 27, 489, nil, colors.muted)
    Checkbox(qol, "qolSelfMarkerEnabled", "Show the self-marker button by the minimap", 522, GT.RefreshSelfMarker)
    local markers = { 1, 2, 3, 4, 5, 6, 7, 8 }
    local markerNames = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
    local function UpdateMarkerLabel(button)
        local marker = GT.db.qolSelfMarker
        local name = _G["RAID_TARGET_" .. marker] or markerNames[marker]
        button.label:SetText(("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:14|t %s"):format(marker, name))
    end
    local markerButton = Button(qol, "", 410, 520, 146, function(self)
        GT.db.qolSelfMarker = CycleChoice(markers, GT.db.qolSelfMarker)
        UpdateMarkerLabel(self)
        GT.RefreshSelfMarker()
    end)
    refreshers[#refreshers + 1] = function() UpdateMarkerLabel(markerButton) end

    local rotation = pages[6]
    Label(rotation, "Blood Death Knight", 0, 0, "GameFontNormalLarge")
    Checkbox(rotation, "spellAdviceEnabled", "Show the next recommended spell", 39, GT.SpellAdvice.Refresh)
    Label(rotation, "Live recommendations use Blizzard's Assisted Combat for the active specialization.", 27, 73,
        nil, colors.muted, 525)
    Button(rotation, "Start opener", 0, 111, 130, GT.SpellAdvice.StartOpener, true)
    Button(rotation, "Toggle accuracy test", 145, 111, 165, GT.SpellAdvice.ToggleAccuracyTest)
    Label(rotation, "Shift-drag the spell icon to move it.", 323, 121, nil, colors.muted)
    Label(rotation, "Cast the spell, then click the icon to advance. Right-click it to end the opener.", 0, 153,
        nil, colors.muted, 556)
    Rule(rotation, 0, 184, 556)
    Label(rotation, "Deathbringer priority reference", 0, 202, "GameFontNormal")
    Label(rotation, table.concat({
        "1. Death Strike if you need urgent healing, have over 70 Runic Power, or Coagulopathy is about to expire.",
        "2. Marrowrend if Exterminate has less than 3 seconds left.",
        "3. Reaper's Mark when ready. Place Death and Decay first if it isn't already ticking under the target.",
        "4. Dancing Rune Weapon when ready. If both cooldowns are ready, cast Reaper's Mark first.",
        "5. Marrowrend with Exterminate on one target while Dancing Rune Weapon is down.",
        "6. Marrowrend with Exterminate in AoE.",
        "7. Blood Boil with Boiling Point.",
        "8. Death Grip or Death's Caress if Bone Shield is about to expire or you can't reach melee in time.",
        "9. Death and Decay when its buff is missing.",
        "10. Blood Boil to avoid capping charges.",
        "11. Heart Strike to keep three runes recharging.",
    }, "\n"), 0, 230, "GameFontHighlight", colors.text, 550)

    local defensives = pages[7]
    Label(defensives, "Defensive cooldowns", 0, 0, "GameFontNormalLarge")
    Checkbox(defensives, "defensiveBarEnabled", "Show defensive cooldown bar", 38, GT.Defensives.Refresh)
    Label(defensives, "Shift-drag the bar to move it.", 330, 48, nil, colors.muted)
    local spellInput = Edit(defensives, 0, 83, 415)
    local notice = Label(defensives, "Enter a spell name or ID. Checked spells appear in list order when learned.",
        0, 124, nil, colors.muted, 550)
    local spellScroll = CreateFrame("ScrollFrame", nil, defensives, "UIPanelScrollFrameTemplate")
    spellScroll:SetPoint("TOPLEFT", 0, -153)
    spellScroll:SetSize(528, 400)
    local spellContent = CreateFrame("Frame", nil, spellScroll)
    spellContent:SetSize(528, 400)
    spellScroll:SetScrollChild(spellContent)
    local spellRows = {}
    local function RefreshSpells()
        local spells = GT.db.defensiveSpells
        local y = 0
        for index, entry in ipairs(spells) do
            local row = spellRows[index]
            if not row then
                row = CreateFrame("Frame", nil, spellContent)
                row:SetWidth(522)
                row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                row.check:SetPoint("LEFT", 0, 0)
                row.check:SetSize(26, 26)
                row.check:SetScript("OnClick", function(self)
                    row.entry.hidden = not self:GetChecked()
                    GT.Defensives.Refresh()
                end)
                row.name = Label(row, "", 33, 8, "GameFontHighlight", colors.text, 425)
                Button(row, "Remove", 455, 0, 65, function()
                    table.remove(GT.db.defensiveSpells, row.index)
                    GT.Defensives.Refresh()
                    RefreshSpells()
                end)
                spellRows[index] = row
            end
            row.index, row.entry = index, entry
            row.check:SetChecked(not entry.hidden)
            row.name:SetText(C_Spell.GetSpellName(entry.id) or tostring(entry.id))
            y = PlaceRow(row, y, math.max(32, row.name:GetStringHeight() + 12))
        end
        HideUnusedRows(spellRows, #spells)
        SizeScrollContent(spellScroll, spellContent, 400, y)
    end
    local function AddSpell()
        local input = spellInput:GetText():match("^%s*(.-)%s*$")
        local id = tonumber(input)
        if id and (id < 1 or id > 2147483647 or id % 1 ~= 0) then
            notice:SetText("Enter a positive spell ID.")
            return
        end
        local info = input ~= "" and C_Spell.GetSpellInfo(id or input)
        if not info then notice:SetText("Spell not found. Try its numeric spell ID."); return end
        for _, entry in ipairs(GT.db.defensiveSpells) do
            if entry.id == info.spellID then notice:SetText("That spell is already listed."); return end
        end
        table.insert(GT.db.defensiveSpells, { id = info.spellID })
        spellInput:SetText("")
        spellInput:ClearFocus()
        notice:SetText("Added " .. info.name .. ".")
        GT.Defensives.Refresh()
        RefreshSpells()
    end
    spellInput:SetScript("OnEnterPressed", AddSpell)
    Button(defensives, "Add spell", 431, 84, 125, AddSpell, true)
    refreshers[#refreshers + 1] = RefreshSpells

    window:SetScript("OnShow", Refresh)
    window:Hide()
    Select(1)
end

function GT.ToggleSettings()
    if not window then GT.CreateSettings() end
    window:SetShown(not window:IsShown())
end

function GT.InitializeMinimapButton()
    local button = CreateFrame("Button", "MejiToolsMinimapButton", Minimap, "BackdropTemplate")
    button:SetSize(28, 28)
    button:SetPoint("BOTTOMLEFT", Minimap, "BOTTOMLEFT", 12, 14)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    Paint(button, colors.background)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexture("Interface\\AddOns\\MejiTools\\Icon")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", GT.ToggleSettings)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("MejiTools")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local marker = CreateFrame("Button", "MejiToolsSelfMarkerButton", UIParent,
        "SecureActionButtonTemplate,BackdropTemplate")
    marker:SetSize(28, 28)
    local function PlaceMarker()
        marker:ClearAllPoints()
        local position = GT.db.selfMarkerPosition
        if position then
            marker:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
        else
            marker:SetPoint("RIGHT", Minimap, "BOTTOMLEFT", 8, 28)
        end
    end
    PlaceMarker()
    marker:SetMovable(true)
    marker:SetClampedToScreen(true)
    marker:RegisterForDrag("RightButton")
    local moving = false
    local function SaveMarkerPosition(self)
        if not moving or InCombatLockdown() then return end
        moving = false
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        if x and y and parentX and parentY then
            GT.db.selfMarkerPosition = { x = x - parentX, y = y - parentY }
        end
        PlaceMarker()
    end
    marker:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        moving = true
        self:StartMoving()
    end)
    marker:SetScript("OnDragStop", SaveMarkerPosition)
    marker:SetFrameStrata("MEDIUM")
    Paint(marker, colors.background)
    marker:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    marker:SetAttribute("type1", "raidtarget")
    marker:SetAttribute("unit", "player")
    marker:SetAttribute("action", "set")
    local markerTexture = marker:CreateTexture(nil, "ARTWORK")
    markerTexture:SetAllPoints()
    marker:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    marker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Mark my character")
        GameTooltip:AddLine("Right-drag to move out of combat.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    marker:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function GT.RefreshSelfMarker()
        if InCombatLockdown() then return end
        local index = GT.db.qolSelfMarker
        marker:SetAttribute("marker", index)
        markerTexture:SetTexture(("Interface\\TargetingFrame\\UI-RaidTargetingIcon_%d"):format(index))
        marker:SetShown(GT.db.qolSelfMarkerEnabled)
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        SaveMarkerPosition(marker)
        GT.RefreshSelfMarker()
    end)
    GT.RefreshSelfMarker()
end
