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
function GetInstanceInfo() return "Test Dungeon", "party", nil, nil, nil, nil, nil, 42 end
function UnitGUID(unit) if unit == "party1" then return "player-1" end end
function UnitFullName(unit) if unit == "party1" then return "Alex", "Realm" end end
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
        return { mapChallengeModeID = 5, level = 10, time = 901000, onTime = false }
    end,
    GetMapUIInfo = function(id)
        assert(id == 5)
        return "Test Dungeon"
    end,
}

local function loadAddon(file)
    assert(loadfile("GrakkTools/" .. file .. ".lua"))("GrakkTools", GT)
end
loadAddon("Core")
loadAddon("LootWatch")
GT.AutoGreet = { Initialize = function() end }
GT.Bloodlust = { Initialize = function() end }
GrakkToolsDB = { lootItemIDs = "17, 18", lootSkipOwned = false, lootDelay = 0 }
frames[1]:callback("ADDON_LOADED", "GrakkTools")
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
local run = GrakkToolsDB.runHistory[1]
assert(#GrakkToolsDB.runHistory == 1 and run.name == "Test Dungeon" and run.level == 10)
assert(run.time == 901000 and not run.onTime and run.drops[1] == "Test Ring")

drop(18, "Test Hat")
drop(18, "Test Hat")
assert(#sent == 2 and sent[2][2] == "WHISPER" and sent[2][4] == "Alex-Realm")
assert(sent[2][1] == "Hi! If you don't need Test Hat, could I have it for transmog?")
assert(#run.drops == 2 and run.drops[2] == "Test Hat")

loot:callback("CHALLENGE_MODE_START")
assert(#GT.LootWatch.Inbox() == 0)
local localMessage
GT.Print = function(message) localMessage = message end
locked = true
loot:callback("CHALLENGE_MODE_COMPLETED")
assert(#sent == 2 and localMessage == "gg, thanks for the run :)")
loot:callback("CHALLENGE_MODE_START")
GT.db.lootEnabled = false
drop(17, "Test Ring")
assert(#GT.LootWatch.Inbox() == 1 and #sent == 2)
