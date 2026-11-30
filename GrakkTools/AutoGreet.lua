-- Group-join greeting based on the supplied AutoGreet 1.3 by Thule1291.
local _, GT = ...
GT.AutoGreet = {}
local Greet = GT.AutoGreet
local frame = CreateFrame("Frame")
local ready, wasInGroup, eligible, pending = false, false, false, nil
local generation = 0

local function Cancel()
    generation = generation + 1
    if pending then pending:Cancel(); pending = nil end
end

local function Schedule()
    if not eligible or pending or not GT.db.greetEnabled then return end
    if not IsInGroup() or GetNumGroupMembers() < 2 then return end
    local token = generation
    pending = C_Timer.NewTimer(GT.db.greetDelay, function()
        if token ~= generation then return end
        pending = nil
        if not eligible or not GT.db.greetEnabled or not IsInGroup()
            or GetNumGroupMembers() < 2 then return end
        eligible = false
        local message = GT.db.greetMessage
        if not message:find("%S") then return end
        local channel = GT.ResolveChannel(GT.db.greetChannel)
        if not channel then GT.Print("[Only me] " .. message); return end
        local ok = pcall(C_ChatInfo.SendChatMessage, message, channel)
        if not ok then GT.Print("[Chat unavailable] " .. message) end
    end)
end

function Greet.SettingsChanged()
    Cancel()
    if not GT.db.greetEnabled then eligible = false end
    Schedule()
end

function Greet.Test()
    if GT.db.greetMessage:find("%S") then
        GT.Print("[AutoGreet test] " .. GT.db.greetMessage)
    else
        GT.Print("AutoGreet message is blank; no greeting will be sent.")
    end
end

function Greet.Initialize()
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
end

frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        Cancel()
        ready, wasInGroup, eligible = true, IsInGroup(), false
        return -- Logging in or reloading in a group must not greet again.
    end
    if not ready then return end
    local inGroup = IsInGroup()
    if not inGroup then
        Cancel()
        eligible = false
    elseif not wasInGroup then
        eligible = GT.db.greetEnabled
    end
    wasInGroup = inGroup
    Schedule()
end)
