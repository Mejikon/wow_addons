local _, GT = ...
GT.LootWatch = {}
local Loot = GT.LootWatch
local frame = CreateFrame("Frame")
local session
local itemRequests = {}
local WINDOW_SECONDS = 600

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
end

function Loot.Ownership(itemID)
    for slot = 1, 19 do
        local equipped = GetInventoryItemID("player", slot)
        if not Public(equipped) then return nil, "Unknown" end
        if equipped == itemID then return true, "Equipped" end
    end
    -- Includes carried items, excludes bank, reagent bank and account bank.
    local count = C_Item.GetItemCount(itemID, false, false, false, false)
    if not Public(count) or type(count) ~= "number" then return nil, "Unknown" end
    if count > 0 then return true, "In bags (" .. count .. ")" end
    return false, "Not owned"
end

function Loot.ItemDetails(itemID)
    local name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
    if name then
        itemRequests[itemID] = nil
        return name, icon, link, quality
    end
    if not itemRequests[itemID] then
        itemRequests[itemID] = "loading"
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return itemRequests[itemID] == "failed" and "Item unavailable - retry lookup" or "Loading item name...", 134400
end

function Loot.RetryItems()
    itemRequests = {}
    if GT.RefreshLootList then GT.RefreshLootList() end
end

local function CancelSession()
    if session then
        for _, timer in pairs(session.pending) do timer:Cancel() end
    end
    session = nil
end

function Loot.SettingsChanged()
    if not session then return end
    local ids = Loot.ParseIDs(GT.db.lootItemIDs) or {}
    for key, timer in pairs(session.pending) do
        local id = tonumber(key:match(":(%d+)$"))
        if not GT.db.lootEnabled or not ids[id]
            or (GT.db.lootSkipOwned and Loot.Ownership(id) ~= false) then
            timer:Cancel()
            session.pending[key] = nil
        end
    end
end

function Loot.ParseIDs(text)
    local ids, ordered = {}, {}
    for token in text:gmatch("[^%s,;]+") do
        local id = token:match("^%d+$") and tonumber(token)
        if not id or id < 1 or id > 2147483647 then
            return nil, "Use positive item IDs separated by commas or spaces."
        end
        if not ids[id] then
            ids[id] = true
            ordered[#ordered + 1] = id
        end
    end
    table.sort(ordered)
    local strings = {}
    for i, id in ipairs(ordered) do strings[i] = tostring(id) end
    return ids, table.concat(strings, ", "), #ordered
end

-- Keep the final whisper below the chat byte limit without breaking UTF-8.
local function LimitText(text, limit)
    if #text <= limit then return text end
    local finish = limit
    while finish > 0 and text:byte(finish + 1) >= 128 and text:byte(finish + 1) < 192 do
        finish = finish - 1
    end
    return text:sub(1, finish)
end

function Loot.FormatMessage(itemName)
    local text = GT.db.lootMessage:gsub("%%item", function() return itemName end)
    return LimitText(text:gsub("[\r\n|]", ""), 255)
end

function Loot.Test()
    local message = Loot.FormatMessage("Example Trinket")
    if message:find("%S") then GT.Print("[Loot whisper preview] " .. message)
    else GT.Print("The whisper message is blank; no whisper will be sent.") end
end

local function FullName(unit)
    local name, realm = UnitFullName(unit)
    if not Public(name) or not Public(realm) or not name then return end
    if not realm or realm == "" then realm = GetNormalizedRealmName() end
    if not Public(realm) or not realm or realm == "" then return end
    return name .. "-" .. realm, name
end

local function BeginSession()
    -- This event fires for completed keys, including overtime completions.
    if session and GetTime() <= session.expires then return end
    CancelSession()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not Public(instanceType) or not Public(instanceID) or instanceType ~= "party" then return end
    local roster = {}
    for i = 1, 4 do
        local unit = "party" .. i
        local guid = UnitGUID(unit)
        local full, short = FullName(unit)
        if Public(guid) and guid and full then
            roster[#roster + 1] = { guid = guid, full = full, short = short }
        end
    end
    session = { expires = GetTime() + WINDOW_SECONDS, instanceID = instanceID,
        roster = roster, sent = {}, pending = {} }
end

local function Recipient(sender, guid)
    -- Use the completion roster even if a recipient leaves just after looting.
    if Public(guid) and guid and guid ~= "" then
        for _, player in ipairs(session.roster) do
            if player.guid == guid then return player end
        end
        return nil
    end
    if not Public(sender) or type(sender) ~= "string" or sender == "" then return end
    local match
    for _, player in ipairs(session.roster) do
        if sender == player.full then return player end
        if sender == player.short then
            if match then return nil end -- Ambiguous names across realms.
            match = player
        end
    end
    return match
end

local function OnLoot(text, sender, guid)
    if not session or not GT.db.lootEnabled then return end
    if GetTime() > session.expires then CancelSession(); return end
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not Public(instanceID) or not Public(instanceType)
        or instanceID ~= session.instanceID or instanceType ~= "party" then
        CancelSession()
        return
    end
    if not Public(text) or type(text) ~= "string" then return end
    local itemID, itemName = text:match("|Hitem:(%d+):.-|h%[(.-)%]|h")
    itemID = tonumber(itemID)
    local watched = Loot.ParseIDs(GT.db.lootItemIDs)
    if not itemID or not watched or not watched[itemID] then return end
    if GT.db.lootSkipOwned and Loot.Ownership(itemID) ~= false then return end
    local recipient = Recipient(sender, guid)
    if not recipient then return end
    local key = recipient.guid .. ":" .. itemID
    if session.sent[key] or session.pending[key] then return end
    local message = Loot.FormatMessage(itemName)
    if not message:find("%S") then return end
    local queuedSession = session
    local function Send()
        if session ~= queuedSession then return end
        session.pending[key] = nil
        local ids = Loot.ParseIDs(GT.db.lootItemIDs) or {}
        local _, kind, _, _, _, _, _, currentInstance = GetInstanceInfo()
        if not GT.db.lootEnabled or not ids[itemID] or GetTime() > session.expires
            or not Public(kind) or not Public(currentInstance)
            or kind ~= "party" or currentInstance ~= session.instanceID then return end
        if GT.db.lootSkipOwned and Loot.Ownership(itemID) ~= false then return end
        local latestMessage = Loot.FormatMessage(itemName)
        if not latestMessage:find("%S") then return end
        session.sent[key] = true
        local ok = pcall(C_ChatInfo.SendChatMessage, latestMessage, "WHISPER", nil, recipient.full)
        if not ok then GT.Print("Could not send loot whisper to " .. recipient.full .. ".") end
    end
    if GT.db.lootDelay == 0 then Send()
    else session.pending[key] = C_Timer.NewTimer(GT.db.lootDelay, Send) end
end

function Loot.Initialize()
    for _, event in ipairs({ "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_START",
        "CHALLENGE_MODE_RESET", "PLAYER_LEAVING_WORLD", "CHAT_MSG_LOOT",
        "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "ITEM_DATA_LOAD_RESULT" }) do
        frame:RegisterEvent(event)
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHALLENGE_MODE_COMPLETED" then
        BeginSession()
    elseif event == "CHAT_MSG_LOOT" then
        local text, sender = ...
        OnLoot(text, sender, select(12, ...))
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        local itemID, success = ...
        if Public(itemID) and Public(success) and itemRequests[itemID] then
            itemRequests[itemID] = success and "loaded" or "failed"
            if GT.RefreshLootList then GT.RefreshLootList() end
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        Loot.SettingsChanged()
        if GT.RefreshLootList then GT.RefreshLootList() end
    else
        CancelSession()
    end
end)
