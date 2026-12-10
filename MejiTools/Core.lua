local addonName, GT = ...

GT.defaults = {
    spellAdviceEnabled = false,
    qolAutoAcceptInvites = false,
    qolFilterInvites = false,
    qolInviteFriends = true,
    qolInviteGuild = true,
    qolInviteAllowlist = "",
    qolAutoAcceptQuests = false,
    qolAutoTurnInQuests = false,
    qolAutoAcceptRoleChecks = false,
    qolSelfMarkerEnabled = false,
    qolSelfMarker = 1,
    greetEnabled = true,
    greetRegularEnabled = true,
    greetCyrillicEnabled = true,
    greetMessage = "hello :)",
    greetCyrillicMessage = "privet :)",
    greetDelay = 2.5,
    greetChannel = "AUTO",
    bloodlustEnabled = true,
    bloodlustMessage = "Bloodlust Ready",
    bloodlustChannel = "AUTO",
    bloodlustPanel = true,
    bloodlustPanelLocked = false,
    bloodlustPanelMythicOnly = false,
    lootEnabled = true,
    lootSkipOwned = true,
    lootDelay = 3,
    lootItemIDs = "",
    lootMessage = "Hi! Do you need %item? I'd love to use it if you don't.",
    lootOffSpecMessage = "Hi! If you don't need %item, could I use it for off-spec?",
    lootTransmogMessage = "Hi! If you don't need %item, could I have it for transmog?",
    thanksEnabled = true,
    thanksMessage = "gg, thanks for the run :)",
    thanksChannel = "AUTO",
    thanksDelay = 0,
}

GT.channels = { "AUTO", "PARTY", "RAID", "INSTANCE_CHAT", "SAY", "LOCAL" }
GT.channelLabels = {
    AUTO = "Automatic", PARTY = "Party", RAID = "Raid",
    INSTANCE_CHAT = "Instance group", SAY = "Say (inside instances)", LOCAL = "Only me",
}

function GT.Print(message)
    print("|cff8cceffMejiTools:|r " .. message)
end

function GT.SaveMessage(text)
    return (text:gsub("[\r\n|]", ""):sub(1, 180))
end

function GT.NormalizeDelay(value, default, maximum)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(0, math.min(maximum, value))
end

local function InitializeDB()
    local saved = MejiToolsDB
    if type(saved) ~= "table" then saved = GrakkToolsDB end
    if type(saved) ~= "table" then saved = {} end
    local db = {}
    for key, default in pairs(GT.defaults) do
        local value = saved[key]
        if type(value) ~= type(default) then value = default end
        db[key] = value
    end
    if not GT.channelLabels[db.greetChannel] then db.greetChannel = GT.defaults.greetChannel end
    if not GT.channelLabels[db.thanksChannel] then db.thanksChannel = GT.defaults.thanksChannel end
    if not GT.channelLabels[db.bloodlustChannel] then db.bloodlustChannel = GT.defaults.bloodlustChannel end
    if not (db.qolSelfMarker >= 1 and db.qolSelfMarker <= 8 and db.qolSelfMarker % 1 == 0) then
        db.qolSelfMarker = GT.defaults.qolSelfMarker
    end
    db.greetDelay = GT.NormalizeDelay(db.greetDelay, GT.defaults.greetDelay, 30)
    db.lootDelay = GT.NormalizeDelay(db.lootDelay, GT.defaults.lootDelay, 60)
    db.thanksDelay = GT.NormalizeDelay(db.thanksDelay, GT.defaults.thanksDelay, 60)
    db.greetMessage = GT.SaveMessage(db.greetMessage)
    db.greetCyrillicMessage = GT.SaveMessage(db.greetCyrillicMessage)
    db.bloodlustMessage = GT.SaveMessage(db.bloodlustMessage)
    db.lootMessage = GT.SaveMessage(db.lootMessage)
    db.lootOffSpecMessage = GT.SaveMessage(db.lootOffSpecMessage)
    db.lootTransmogMessage = GT.SaveMessage(db.lootTransmogMessage)
    db.thanksMessage = GT.SaveMessage(db.thanksMessage)
    db.lootReasons = type(saved.lootReasons) == "table" and saved.lootReasons or {}
    db.runHistory = type(saved.runHistory) == "table" and saved.runHistory or {}
    db.characterRunHistory = type(saved.characterRunHistory) == "table" and saved.characterRunHistory or {}
    db.characterWishLists = type(saved.characterWishLists) == "table" and saved.characterWishLists or {}
    db.dungeonNotes = type(saved.dungeonNotes) == "table" and saved.dungeonNotes or {}
    for _, key in ipairs({ "bloodlustPanelPosition", "spellAdvicePosition" }) do
        local position = saved[key]
        if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
            and math.abs(position.x) < math.huge and math.abs(position.y) < math.huge then
            db[key] = position
        end
    end
    MejiToolsDB, GT.db = db, db
end

function GT.ResolveChannel(channel)
    if channel == "AUTO" then
        if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
        if IsInRaid() then return "RAID" end
        if IsInGroup() then return "PARTY" end
    elseif channel == "SAY" and IsInInstance() then
        return channel
    elseif channel == "PARTY" and IsInGroup() and not IsInRaid() then
        return channel
    elseif channel == "RAID" and IsInRaid() then
        return channel
    elseif channel == "INSTANCE_CHAT" and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return channel
    end
end

function GT.ChatLocked()
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

function GT.SendGroupMessage(message, channel, fallbackLabels)
    if not message:find("%S") then return end
    if channel and not GT.ChatLocked() and pcall(C_ChatInfo.SendChatMessage, message, channel) then return end
    local prefix = fallbackLabels and (channel and "[Chat unavailable] " or "[Only me] ") or ""
    GT.Print(prefix .. message)
end

local function InviteAllowed(name, nativeRealm, guid)
    if not GT.db.qolFilterInvites then return true end
    if guid and not (issecretvalue and issecretvalue(guid)) and guid ~= "" then
        if GT.db.qolInviteFriends then
            if C_FriendList.IsFriend(guid) then return true end
            for i = 1, BNGetNumFriends() do
                for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) do
                    local account = C_BattleNet.GetFriendGameAccountInfo(i, j)
                    local playerGUID = account and account.playerGuid
                    if not (issecretvalue and issecretvalue(playerGUID)) and playerGUID == guid then return true end
                end
            end
        end
        if GT.db.qolInviteGuild and IsInGuild() then
            for i = 1, GetNumGuildMembers() do
                local memberGUID = select(17, GetGuildRosterInfo(i))
                if not (issecretvalue and issecretvalue(memberGUID)) and memberGUID == guid then return true end
            end
        end
    end
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return false end
    local lower = strlower or string.lower
    local fullName = name
    if nativeRealm and not name:find("-", 1, true) then
        fullName = name .. "-" .. GetNormalizedRealmName()
    end
    for entry in GT.db.qolInviteAllowlist:gmatch("[^,;\n]+") do
        local normalized = lower(entry:gsub("%s+", ""))
        if (nativeRealm or name:find("-", 1, true)) and normalized == lower(fullName)
            or (nativeRealm and normalized == lower(name:match("^[^-]+"))) then return true end
    end
    return false
end

local function HandleQuest(event)
    local accept, turnIn = GT.db.qolAutoAcceptQuests, GT.db.qolAutoTurnInQuests
    if (not accept and not turnIn) or IsShiftKeyDown() then return end
    if event == "GOSSIP_SHOW" then
        if turnIn then
            for _, quest in ipairs(C_GossipInfo.GetActiveQuests()) do
                if quest.isComplete then C_GossipInfo.SelectActiveQuest(quest.questID); return end
            end
        end
        if accept then
            local quest = C_GossipInfo.GetAvailableQuests()[1]
            if quest then C_GossipInfo.SelectAvailableQuest(quest.questID) end
        end
    elseif event == "QUEST_GREETING" then
        if turnIn then
            for index = 1, GetNumActiveQuests() do
                local _, complete = GetActiveTitle(index)
                if complete then SelectActiveQuest(index); return end
            end
        end
        if accept and GetNumAvailableQuests() > 0 then SelectAvailableQuest(1) end
    elseif event == "QUEST_DETAIL" and accept then
        AcceptQuest()
    elseif event == "QUEST_PROGRESS" and turnIn and IsQuestCompletable() then
        CompleteQuest()
    elseif event == "QUEST_COMPLETE" and turnIn then
        local choices = GetNumQuestChoices()
        if choices <= 1 then GetQuestReward(choices) end
    end
end

local function HasMarker(unit, marker)
    local index = GetRaidTargetIndex(unit)
    return not (issecretvalue and issecretvalue(index)) and index == marker
end

function GT.RefreshSelfMarker()
    if not GT.db.qolSelfMarkerEnabled then return end
    local marker = GT.db.qolSelfMarker
    if HasMarker("player", marker) then return end
    local raid = IsInRaid()
    local prefix = raid and "raid" or "party"
    local members = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    -- Avoid taking a teammate's marker and starting a loop with their addon.
    for index = 1, members do
        if HasMarker(prefix .. index, marker) then return end
    end
    pcall(SetRaidTarget, "player", marker)
end

local markerEvents = {
    PLAYER_ENTERING_WORLD = true,
    GROUP_ROSTER_UPDATE = true,
    RAID_TARGET_UPDATE = true,
    PLAYER_REGEN_ENABLED = true,
}

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
    if markerEvents[event] then
        GT.RefreshSelfMarker()
        return
    end
    if event == "PARTY_INVITE_REQUEST" then
        local inviter, _, _, _, nativeRealm, _, _, guid = ...
        if GT.db.qolAutoAcceptInvites and InviteAllowed(inviter, nativeRealm, guid) then AcceptGroup() end
        return
    end
    if event == "LFG_ROLE_CHECK_SHOW" then
        if GT.db.qolAutoAcceptRoleChecks then
            -- Let Blizzard populate and validate the selected roles before confirming.
            C_Timer.After(0, function()
                if GT.db.qolAutoAcceptRoleChecks and LFDRoleCheckPopup and LFDRoleCheckPopup:IsShown()
                    and LFDRoleCheckPopupAcceptButton and LFDRoleCheckPopupAcceptButton:IsEnabled() then
                    LFDRoleCheckPopupAccept_OnClick()
                end
            end)
        end
        return
    end
    if event ~= "ADDON_LOADED" then HandleQuest(event); return end
    if (...) ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    InitializeDB()
    for eventName in pairs(markerEvents) do self:RegisterEvent(eventName) end
    for _, name in ipairs({ "PARTY_INVITE_REQUEST", "LFG_ROLE_CHECK_SHOW", "GOSSIP_SHOW", "QUEST_GREETING",
        "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
        self:RegisterEvent(name)
    end
    GT.AutoGreet.Initialize()
    GT.LootWatch.Initialize()
    GT.Bloodlust.Initialize()
    GT.InitializeMinimapButton()
end)

SLASH_MEJITOOLS1 = "/mt"
SLASH_MEJITOOLS2 = "/meji"
SlashCmdList.MEJITOOLS = function()
    GT.ToggleSettings()
end
