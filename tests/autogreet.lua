-- Run from the repository root with luajit tests/autogreet.lua.
local onEvent, timer, party, messages
local GT = {}

function CreateFrame()
    return {
        RegisterEvent = function() end,
        SetScript = function(_, _, callback) onEvent = callback end,
    }
end

C_Timer = {
    NewTimer = function(_, callback)
        timer = callback
        return { Cancel = function() timer = nil end }
    end,
}
C_ChatInfo = {
    SendChatMessage = function(message, channel)
        assert(channel == "PARTY")
        messages[#messages + 1] = message
    end,
}

LE_PARTY_CATEGORY_INSTANCE = 2
function IsInGroup(category) return category == nil and #party > 0 end
function IsInRaid() return false end
function GetNumGroupMembers() return #party + 1 end
function GetNumSubgroupMembers() return #party end
function UnitName(unit) return party[tonumber(unit:match("^party(%d+)$"))] end

SlashCmdList = {}
assert(loadfile("GrakkTools/Core.lua"))("GrakkTools", GT)
assert(loadfile("GrakkTools/AutoGreet.lua"))("GrakkTools", GT)
GT.db = GT.defaults

local function greet(names)
    party, messages = {}, {}
    onEvent(nil, "PLAYER_LOGIN")
    party = names
    onEvent(nil, "GROUP_ROSTER_UPDATE")
    timer()
    onEvent(nil, "GROUP_ROSTER_UPDATE")
    return table.concat(messages, "\n")
end

assert(greet({ "Élodie", "山田" }) == "hello :)")
assert(greet({ "Alex", "Иван", "Ольга" }) == "hello :)\nprivet :)")
GT.db.greetCyrillicMessage = " "
assert(greet({ "Иван" }) == "hello :)")
GT.db.greetCyrillicMessage = "Привет!"
GT.db.greetMessage = ""
assert(greet({ "Иван" }) == "Привет!")
