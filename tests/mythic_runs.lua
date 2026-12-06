-- Run from the repository root with luajit tests/mythic_runs.lua.
local frames, sent = {}, {}
local draft, locked
local GT = {}

function CreateFrame()
    local frame = {
        RegisterEvent = function() end,
        UnregisterEvent = function() end,
        SetScript = function(self, _, callback) self.callback = callback end,
    }
    frames[#frames + 1] = frame
    return frame
end

function GetTime() return 100 end
local completedAt, season, level, duration, timed, oldScore, newScore =
    1700000000, 15, 10, 901000, false, 1200, 1225
function time() return completedAt end
function GetInstanceInfo() return "Test Dungeon", "party", nil, nil, nil, nil, nil, 42 end
function UnitGUID(unit) if unit == "party1" then return "player-1" end end
local character = "Main"
function UnitFullName(unit)
    if unit == "player" then return character, "Realm" end
    if unit == "party1" then return "Alex", "Realm" end
end
function IsInGroup() return true end
LE_PARTY_CATEGORY_INSTANCE = 2
SlashCmdList = {}
ChatFrameUtil = { OpenChat = function(text) draft = text end }
C_ChatInfo = {
    InChatMessagingLockdown = function() return locked end,
    SendChatMessage = function(...)
        sent[#sent + 1] = { ... }
    end,
}
C_ChallengeMode = {
    IsChallengeModeActive = function() return true end,
    GetChallengeCompletionInfo = function()
        return { mapChallengeModeID = 5, level = level, time = duration, onTime = timed,
            oldOverallDungeonScore = oldScore, newOverallDungeonScore = newScore }
    end,
    GetMapUIInfo = function(id)
        assert(id == 5)
        return "Test Dungeon", id, 900
    end,
}
C_MythicPlus = { GetCurrentSeason = function() return season end }

local function loadAddon(file)
    assert(loadfile("MejiTools/" .. file .. ".lua"))("MejiTools", GT)
end
loadAddon("Core")
loadAddon("LootWatch")
GT.AutoGreet = { Initialize = function() end }
GT.Bloodlust = { Initialize = function() end }
-- A renamed legacy SavedVariables file still contains the old global.
GrakkToolsDB = { lootItemIDs = "17, 18", lootSkipOwned = false, lootDelay = 0 }
frames[1]:callback("ADDON_LOADED", "MejiTools")
assert(MejiToolsDB.lootItemIDs == "17, 18" and MejiToolsDB.lootDelay == 0)
assert(MejiToolsDB.bloodlustPanelLocked == false, "the Bloodlust panel should be movable by default")
local accepted = 0
function AcceptGroup() accepted = accepted + 1 end
frames[1]:callback("PARTY_INVITE_REQUEST", "Alex")
assert(accepted == 0)
MejiToolsDB.qolAutoAcceptInvites = true
frames[1]:callback("PARTY_INVITE_REQUEST", "Alex")
assert(accepted == 1)
MejiToolsDB.qolFilterInvites = true
MejiToolsDB.qolInviteAllowlist = "Alex, Beta-OtherRealm"
function GetNormalizedRealmName() return "Realm" end
C_FriendList = { IsFriend = function(guid) return guid == "friend" end }
function BNGetNumFriends() return 1 end
C_BattleNet = {
    GetFriendNumGameAccounts = function() return 1 end,
    GetFriendGameAccountInfo = function() return { playerGuid = "bnet" } end,
}
function IsInGuild() return true end
function GetNumGuildMembers() return 1 end
function GetGuildRosterInfo() return unpack({ [17] = "guild" }, 1, 17) end
local function invite(name, native, guid)
    frames[1]:callback("PARTY_INVITE_REQUEST", name, false, false, false, native, false, false, guid)
end
invite("Alex-OtherRealm", false, "stranger")
invite("Alex", false, "stranger")
assert(accepted == 1)
invite("Alex", true, "stranger")
invite("beta-OtherRealm", false, "stranger")
invite("Friend", true, "friend")
invite("BattleNet", true, "bnet")
invite("Guildmate", true, "guild")
assert(accepted == 6)

local questAction, shift, choices = nil, false, 2
function IsShiftKeyDown() return shift end
function AcceptQuest() questAction = "accept" end
function IsQuestCompletable() return true end
function CompleteQuest() questAction = "complete" end
function GetNumQuestChoices() return choices end
function GetQuestReward(index) questAction = index end
C_GossipInfo = {
    GetAvailableQuests = function() return {{ questID = 10 }} end,
    GetActiveQuests = function() return {{ questID = 11 }, { questID = 12, isComplete = true }} end,
    SelectAvailableQuest = function(id) questAction = id end,
    SelectActiveQuest = function(id) questAction = id end,
}
frames[1]:callback("QUEST_DETAIL")
assert(questAction == nil)
MejiToolsDB.qolAutoAcceptQuests = true
frames[1]:callback("GOSSIP_SHOW")
assert(questAction == 10)
frames[1]:callback("QUEST_DETAIL")
assert(questAction == "accept")
MejiToolsDB.qolAutoTurnInQuests = true
frames[1]:callback("GOSSIP_SHOW")
assert(questAction == 12)
frames[1]:callback("QUEST_PROGRESS")
assert(questAction == "complete")
frames[1]:callback("QUEST_COMPLETE")
assert(questAction == "complete")
choices = 1
frames[1]:callback("QUEST_COMPLETE")
assert(questAction == 1)
shift = true
frames[1]:callback("QUEST_DETAIL")
assert(questAction == 1)
assert(GT.LootWatch.Import("|cffa335ee|Hitem:19:0|h[Some Item]|h|r, 17:2, 18:3"))
assert(GT.LootWatch.Export() == "17:2, 18:3, 19:1")
assert(not GT.LootWatch.Import("20, invalid") and GT.LootWatch.Export() == "17:2, 18:3, 19:1")
local loot = frames[2]
local function drop(id, name)
    loot:callback("CHAT_MSG_LOOT", ("|Hitem:%d:0|h[%s]|h"):format(id, name), "Alex", nil, nil, nil,
        nil, nil, nil, nil, nil, nil, "player-1")
end

loot:callback("CHALLENGE_MODE_START")
drop(17, "Test Ring")
assert(#GT.LootWatch.Inbox() == 1 and #sent == 0)
local ring = GT.LootWatch.Inbox()[1]
GT.LootWatch.Whisper(ring)
assert(draft == "/w Alex-Realm Hi! If you don't need Test Ring, could I use it for off-spec?")
GT.LootWatch.AdvanceStatus(ring)
assert(GT.LootWatch.statuses[ring.status] == "Asked")
GT.LootWatch.AdvanceStatus(ring)
assert(GT.LootWatch.statuses[ring.status] == "Passed")
GT.LootWatch.AdvanceStatus(ring)
assert(GT.LootWatch.statuses[ring.status] == "Traded")

loot:callback("CHALLENGE_MODE_COMPLETED")
loot:callback("CHALLENGE_MODE_COMPLETED")
assert(#sent == 1 and sent[1][1] == "gg, thanks for the run :)" and sent[1][2] == "INSTANCE_CHAT")
local mainHistory = GT.LootWatch.RunHistory("Main-Realm")
local run = mainHistory[1]
assert(#mainHistory == 1 and run.name == "Test Dungeon" and run.level == 10)
assert(run.time == 901000 and run.timeLimit == 900 and not run.onTime)
assert(run.season == 15 and run.score == 1225 and run.completedAt == completedAt)
local points = GT.LootWatch.RatingPoints(mainHistory, 15)
assert(#points == 2 and points[1].score == 1200 and points[1].at == completedAt - 901)
assert(points[2].score == 1225 and points[2].at == completedAt)
assert(run.drops[1].name == "Test Ring" and run.drops[1].link == "item:17:0")

drop(18, "Test Hat")
drop(18, "Test Hat")
assert(#sent == 2 and sent[2][2] == "WHISPER" and sent[2][4] == "Alex-Realm")
assert(sent[2][1] == "Hi! If you don't need Test Hat, could I have it for transmog?")
assert(#run.drops == 2 and run.drops[2].name == "Test Hat" and run.drops[2].link == "item:18:0")

loot:callback("CHALLENGE_MODE_START")
assert(#GT.LootWatch.Inbox() == 0)
local localMessage
GT.Print = function(message) localMessage = message end
locked = true
loot:callback("CHALLENGE_MODE_COMPLETED")
assert(#sent == 2 and localMessage == "gg, thanks for the run :)")
character = "Alt"
loot:callback("CHALLENGE_MODE_START")
loot:callback("CHALLENGE_MODE_COMPLETED")
assert(#GT.LootWatch.RunHistory("Alt-Realm") == 1 and #mainHistory == 2)
assert(GT.LootWatch.Export() == "")
assert(GT.LootWatch.Import("19:3", "Alt-Realm"))
local wanted = GT.LootWatch.WishCharacters(19)
assert(#wanted == 2 and wanted[1] == "Alt-Realm" and wanted[2] == "Main-Realm")
local legacy = { name = "Old Dungeon", drops = {} }
MejiToolsDB.runHistory[1] = legacy
local characters = GT.LootWatch.HistoryCharacters()
assert(#characters == 3 and characters[1] == "Alt-Realm" and characters[2] == "Main-Realm")
assert(characters[3] == "" and GT.LootWatch.RunHistory(characters[3])[1] == legacy)
loot:callback("CHALLENGE_MODE_START")
GT.db.lootEnabled = false
drop(17, "Test Ring")
assert(#GT.LootWatch.Inbox() == 1 and #sent == 2)

character, locked = "Main", false
GT.db.thanksEnabled, GT.db.lootEnabled = false, true
GT.LootWatch.SaveDungeonNote(5, "Test Dungeon", "Bloodlust on first pull")
loot:callback("CHALLENGE_MODE_START", 5)
assert(localMessage == "Dungeon note: Bloodlust on first pull")
level, duration, timed, oldScore, newScore = 9, 800000, true, 1225, 1300
completedAt = completedAt + 3600
loot:callback("CHALLENGE_MODE_COMPLETED")
local highest, highestTimed, fastest = GT.LootWatch.DungeonRecord(mainHistory, 15, 5, "Test Dungeon")
assert(highest == 10 and highestTimed == 9 and fastest == 800000)
assert(localMessage == "Personal record: Test Dungeon +9")

season, level, oldScore, newScore = 16, 11, 0, 150
loot:callback("CHALLENGE_MODE_START", 5)
loot:callback("CHALLENGE_MODE_COMPLETED")
assert(table.concat(GT.LootWatch.Seasons("Main-Realm"), ",") == "16,15")
assert(GT.LootWatch.DungeonRecord(mainHistory, 15, 5, "Test Dungeon") == 10)
assert(GT.LootWatch.DungeonRecord(mainHistory, 16, 5, "Test Dungeon") == 11)
assert(#GT.LootWatch.RatingPoints(mainHistory, 15) == 3)
assert(GT.LootWatch.Import("20", "Alt-Realm"))
drop(20, "Alt-only Cape")
assert(#sent == 2 and #GT.LootWatch.Inbox() == 1, "alt-only drops must not trigger automatic whispers")
