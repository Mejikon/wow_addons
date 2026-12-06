local _, GT = ...
GT.LootWatch = {}
local Loot = GT.LootWatch
local frame = CreateFrame("Frame")
local session
local itemRequests = {}
local WINDOW_SECONDS = 600
Loot.reasons = { "Main spec", "Off-spec", "Transmog" }
Loot.statuses = { "New", "Asked", "Passed", "Traded" }
local templates = { "lootMessage", "lootOffSpecMessage", "lootTransmogMessage" }

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
end

local function FullName(unit)
    local name, realm = UnitFullName(unit)
    if not Public(name) or not Public(realm) or not name then return end
    if not realm or realm == "" then realm = GetNormalizedRealmName() end
    if not Public(realm) or not realm or realm == "" then return end
    return name .. "-" .. realm, name
end

function Loot.CurrentCharacter()
    return (FullName("player"))
end

function Loot.WishList(character)
    local current = Loot.CurrentCharacter()
    character = character or current
    local db = GT.db
    if not character then return { itemIDs = db.lootItemIDs, reasons = db.lootReasons } end
    local lists = db.characterWishLists
    if not lists[character] then
        lists[character] = { itemIDs = "", reasons = {} }
    end
    if character == current and (db.lootItemIDs ~= "" or next(db.lootReasons)) then
        lists[character] = { itemIDs = db.lootItemIDs, reasons = db.lootReasons }
        db.lootItemIDs, db.lootReasons = "", {}
    end
    return lists[character]
end

function Loot.WishCharacters(itemID)
    Loot.WishList()
    local characters = {}
    for character, list in pairs(GT.db.characterWishLists) do
        local ids = Loot.ParseIDs(list.itemIDs)
        if ids and ids[itemID] then characters[#characters + 1] = character end
    end
    table.sort(characters)
    return characters
end

function Loot.AddWishlistTooltip(itemID)
    if not itemID then return end
    local characters = Loot.WishCharacters(itemID)
    if #characters > 0 then GameTooltip:AddLine("Wish list: " .. table.concat(characters, ", "), 0.55, 0.81, 1, true) end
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

local function CancelThanks()
    if session and session.thanksTimer then
        session.thanksTimer:Cancel()
        session.thanksTimer = nil
    end
end

local function CancelSession()
    CancelThanks()
    if session then
        for _, timer in pairs(session.pending) do timer:Cancel() end
    end
    session = nil
    if GT.RefreshRuns then GT.RefreshRuns() end
end

function Loot.SettingsChanged()
    if not session then return end
    local ids = Loot.ParseIDs(Loot.WishList().itemIDs) or {}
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

function Loot.Reason(itemID, character)
    local reason = Loot.WishList(character).reasons[itemID]
    return Loot.reasons[reason] and reason or 1
end

function Loot.Import(text, character)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|Hitem:(%d+)[^|]*|h.-|h", " %1 ")
    local list = Loot.WishList(character)
    local ids = Loot.ParseIDs(list.itemIDs)
    if not ids then return nil, "The saved wish list is invalid." end
    local tags, count = {}, 0
    for token in text:gmatch("[^%s,;]+") do
        local id, reason = token:match("^(%d+):([123])$")
        id = tonumber(id or token:match("^%d+$"))
        if not id or id < 1 or id > 2147483647 then
            return nil, "Paste item links, IDs, or an exported wish list."
        end
        ids[id] = true
        if reason then tags[id] = tonumber(reason) end
        count = count + 1
    end
    if count == 0 then return nil, "Paste item links or IDs first." end
    local values = {}
    for id in pairs(ids) do values[#values + 1] = tostring(id) end
    local _, normalized = Loot.ParseIDs(table.concat(values, ","))
    list.itemIDs = normalized
    for id, reason in pairs(tags) do list.reasons[id] = reason end
    return true
end

function Loot.Export(character)
    local _, normalized = Loot.ParseIDs(Loot.WishList(character).itemIDs)
    if not normalized then return "" end
    return (normalized:gsub("%d+", function(id)
        return id .. ":" .. Loot.Reason(tonumber(id), character)
    end))
end

function Loot.FormatMessage(itemName, reason)
    local text = GT.db[templates[reason] or templates[1]]:gsub("%%item", function() return itemName end)
    return LimitText(text:gsub("[\r\n|]", ""), 255)
end

function Loot.Test()
    for reason, label in ipairs(Loot.reasons) do
        local message = Loot.FormatMessage("Example Trinket", reason)
        GT.Print("[" .. label .. " preview] " .. (message:find("%S") and message or "(blank)"))
    end
end

function Loot.HistoryCharacters()
    local current = FullName("player")
    local characters = {}
    for character, history in pairs(GT.db.characterRunHistory) do
        if character ~= current and type(history) == "table" and #history > 0 then
            characters[#characters + 1] = character
        end
    end
    table.sort(characters)
    if current then table.insert(characters, 1, current) end
    if #GT.db.runHistory > 0 then characters[#characters + 1] = "" end
    return characters
end

function Loot.WishlistCharacters()
    Loot.WishList()
    local characters = Loot.HistoryCharacters()
    local seen = {}
    for i = #characters, 1, -1 do
        if characters[i] == "" then table.remove(characters, i)
        else seen[characters[i]] = true end
    end
    for character in pairs(GT.db.characterWishLists) do
        if not seen[character] then characters[#characters + 1] = character end
    end
    table.sort(characters)
    return characters
end

function Loot.CurrentSeason()
    local season = C_MythicPlus.GetCurrentSeason()
    return type(season) == "number" and season > 0 and season or 0
end

function Loot.Seasons(character)
    local seasons, seen = {}, {}
    local current = Loot.CurrentSeason()
    if character ~= "" and current > 0 then seasons[1], seen[current] = current, true end
    for _, run in ipairs(Loot.RunHistory(character)) do
        local season = run.season or 0
        if not seen[season] then
            seasons[#seasons + 1], seen[season] = season, true
        end
    end
    table.sort(seasons, function(a, b) return a > b end)
    return seasons
end

function Loot.DungeonRecord(history, season, mapID, name)
    local highest, timed, fastest
    for _, run in ipairs(history) do
        local sameDungeon = mapID and run.mapID and mapID == run.mapID
            or (not mapID or not run.mapID) and run.name == name
        if (run.season or 0) == season and sameDungeon then
            highest = math.max(highest or 0, run.level)
            if run.onTime and (not timed or run.level > timed) then
                timed, fastest = run.level, run.time
            elseif run.onTime and run.level == timed then
                fastest = math.min(fastest, run.time)
            end
        end
    end
    return highest, timed, fastest
end

function Loot.RatingPoints(history, season)
    local points = {}
    for i = #history, 1, -1 do
        local run = history[i]
        if run.season == season and type(run.completedAt) == "number" and type(run.score) == "number" then
            local previous = points[#points]
            if not previous and type(run.scoreBefore) == "number" and run.scoreBefore ~= run.score then
                points[1] = { score = run.scoreBefore,
                    at = run.completedAt - math.max(1, math.floor(run.time / 1000)) }
            end
            if not previous or run.score ~= previous.score then
                points[#points + 1] = { score = run.score, at = run.completedAt, run = run }
            end
        end
    end
    return points
end

function Loot.DungeonNote(mapID, name)
    local notes = GT.db.dungeonNotes
    return notes[mapID] or notes[name] or ""
end

function Loot.SaveDungeonNote(mapID, name, text)
    GT.db.dungeonNotes[mapID or name] = GT.SaveMessage(text)
end

function Loot.RunHistory(character)
    if character == "" then return GT.db.runHistory end
    return GT.db.characterRunHistory[character] or {}
end

local function CurrentRunHistory()
    local character = FullName("player")
    if not character then return GT.db.runHistory end
    local histories = GT.db.characterRunHistory
    local history = Loot.RunHistory(character)
    histories[character] = history
    return history
end

local function ReadRoster()
    local roster = {}
    for i = 1, 4 do
        local unit = "party" .. i
        local guid = UnitGUID(unit)
        local full, short = FullName(unit)
        if Public(guid) and guid and full then
            roster[guid] = { guid = guid, full = full, short = short }
        end
    end
    return roster
end

local function BeginSession()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not Public(instanceType) or not Public(instanceID) or instanceType ~= "party" then return end
    session = { instanceID = instanceID, roster = ReadRoster(), drops = {}, byKey = {}, pending = {} }
end

local function RecordDrop(record, drop)
    record.drops[#record.drops + 1] = { name = drop.name, link = drop.link }
end

local function SendThanks()
    local message = GT.db.thanksMessage
    if not GT.db.thanksEnabled or not message:find("%S") then return end
    local channel = GT.ResolveChannel(GT.db.thanksChannel)
    local locked = C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if not channel or locked or not pcall(C_ChatInfo.SendChatMessage, message, channel) then
        GT.Print(message)
    end
end

local function CompleteSession()
    if not session then BeginSession() end
    if not session or session.expires then return end
    session.expires = GetTime() + WINDOW_SECONDS
    for guid, player in pairs(ReadRoster()) do session.roster[guid] = player end
    local info = C_ChallengeMode.GetChallengeCompletionInfo()
    if info and info.level > 0 and not info.practiceRun then
        local name, _, timeLimit = C_ChallengeMode.GetMapUIInfo(info.mapChallengeModeID)
        name = name or ("Dungeon " .. info.mapChallengeModeID)
        local history = CurrentRunHistory()
        local season = Loot.CurrentSeason()
        local highest, timed, fastest = Loot.DungeonRecord(history, season, info.mapChallengeModeID, name)
        session.record = { name = name,
            mapID = info.mapChallengeModeID, season = season, completedAt = time(),
            scoreBefore = info.oldOverallDungeonScore,
            score = info.newOverallDungeonScore or C_ChallengeMode.GetOverallDungeonScore(),
            level = info.level, time = info.time, timeLimit = timeLimit, onTime = info.onTime, drops = {} }
        for _, drop in ipairs(session.drops) do
            RecordDrop(session.record, drop)
        end
        table.insert(history, 1, session.record)
        if not highest or info.level > highest
            or (info.onTime and (not timed or info.level > timed or (info.level == timed and info.time < fastest))) then
            GT.Print(("Personal record: %s +%d"):format(session.record.name, info.level))
        end

        if GT.db.thanksEnabled and GT.db.thanksMessage:find("%S") then
            if GT.db.thanksDelay == 0 then
                SendThanks()
            else
                local completedSession = session
                completedSession.thanksTimer = C_Timer.NewTimer(GT.db.thanksDelay, function()
                    if session ~= completedSession or not completedSession.thanksTimer then return end
                    completedSession.thanksTimer = nil
                    SendThanks()
                end)
            end
        end
    end
    if GT.RefreshRuns then GT.RefreshRuns() end
end

local function Recipient(sender, guid)
    -- Use the completion roster even if a recipient leaves just after looting.
    if Public(guid) and guid and guid ~= "" then
        return session.roster[guid]
    end
    if not Public(sender) or type(sender) ~= "string" or sender == "" then return end
    local match
    for _, player in pairs(session.roster) do
        if sender == player.full then return player end
        if sender == player.short then
            if match then return nil end -- Ambiguous names across realms.
            match = player
        end
    end
    return match
end

function Loot.Inbox()
    return session and session.drops or {}
end

function Loot.AdvanceStatus(drop)
    if not session or session.byKey[drop.key] ~= drop then return end
    drop.status = drop.status % #Loot.statuses + 1
    local pending = session.pending[drop.key]
    if pending and drop.status ~= 1 then pending:Cancel(); session.pending[drop.key] = nil end
end

function Loot.Whisper(drop)
    if not session or session.byKey[drop.key] ~= drop then return end
    local message = Loot.FormatMessage(drop.name, Loot.Reason(drop.id))
    if not message:find("%S") then GT.Print("The whisper template is blank."); return end
    -- Open an editable whisper addressed to the looter. The player sends it.
    ChatFrameUtil.OpenChat((SLASH_WHISPER1 or "/w") .. " " .. drop.recipient .. " " .. message)
    local pending = session.pending[drop.key]
    if pending then pending:Cancel(); session.pending[drop.key] = nil end
end

local function OnLoot(text, sender, guid)
    if not session then return end
    if session.expires and GetTime() > session.expires then return end
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not Public(instanceID) or not Public(instanceType)
        or instanceID ~= session.instanceID or instanceType ~= "party" then
        CancelSession()
        return
    end
    if not Public(text) or type(text) ~= "string" then return end
    local link, itemID, itemName = text:match("|H(item:(%d+):[^|]*)|h%[(.-)%]|h")
    itemID = tonumber(itemID)
    if not itemID then return end
    local watched = Loot.ParseIDs(Loot.WishList().itemIDs)
    local watchedHere = watched and watched[itemID]
    if not watchedHere and #Loot.WishCharacters(itemID) == 0 then return end
    local recipient = Recipient(sender, guid)
    if not recipient then return end
    local key = recipient.guid .. ":" .. itemID
    if session.byKey[key] then return end
    local drop = { key = key, id = itemID, name = itemName, link = link, recipient = recipient.full, status = 1 }
    session.byKey[key] = drop
    session.drops[#session.drops + 1] = drop
    if session.record then RecordDrop(session.record, drop) end
    if GT.RefreshRuns then GT.RefreshRuns() end

    if not watchedHere or not session.expires or not GT.db.lootEnabled then return end
    if GT.db.lootSkipOwned and Loot.Ownership(itemID) ~= false then return end
    local message = Loot.FormatMessage(itemName, Loot.Reason(itemID))
    if not message:find("%S") then return end
    local queuedSession = session
    local function Send()
        if session ~= queuedSession then return end
        session.pending[key] = nil
        local ids = Loot.ParseIDs(Loot.WishList().itemIDs) or {}
        local _, kind, _, _, _, _, _, currentInstance = GetInstanceInfo()
        if not GT.db.lootEnabled or not ids[itemID] or GetTime() > session.expires
            or not Public(kind) or not Public(currentInstance)
            or kind ~= "party" or currentInstance ~= session.instanceID then return end
        if GT.db.lootSkipOwned and Loot.Ownership(itemID) ~= false then return end
        local latestMessage = Loot.FormatMessage(itemName, Loot.Reason(itemID))
        if not latestMessage:find("%S") then return end
        if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
        local ok = pcall(C_ChatInfo.SendChatMessage, latestMessage, "WHISPER", nil, recipient.full)
        if not ok then GT.Print("Could not send loot whisper to " .. recipient.full .. ".") end
    end
    if GT.db.lootDelay == 0 then Send()
    else session.pending[key] = C_Timer.NewTimer(GT.db.lootDelay, Send) end
end

function Loot.Initialize()
    for _, event in ipairs({ "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_START",
        "CHALLENGE_MODE_RESET", "GROUP_LEFT", "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "CHAT_MSG_LOOT",
        "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "ITEM_DATA_LOAD_RESULT" }) do
        frame:RegisterEvent(event)
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHALLENGE_MODE_COMPLETED" then
        CompleteSession()
    elseif event == "GROUP_LEFT" then
        CancelThanks()
    elseif event == "CHALLENGE_MODE_START" then
        CancelSession()
        BeginSession()
        local mapID = ...
        if mapID then
            local note = Loot.DungeonNote(mapID, C_ChallengeMode.GetMapUIInfo(mapID))
            if note ~= "" then GT.Print("Dungeon note: " .. note) end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not session and C_ChallengeMode.IsChallengeModeActive() then BeginSession() end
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
