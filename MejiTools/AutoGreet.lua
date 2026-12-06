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

local function HasCyrillicPartyMember()
    -- UTF-8 ranges for Cyrillic, Supplement, and Extended A–D.
    for index = 1, GetNumSubgroupMembers() do
        local name = UnitName("party" .. index)
        if name and (name:find("[\208-\211][\128-\191]")
            or name:find("\212[\128-\175]")
            or name:find("\226\183[\160-\191]")
            or name:find("\234\153[\128-\191]")
            or name:find("\234\154[\128-\159]")
            or name:find("\225\178[\128-\143]")
            or name:find("\240\158\128[\176-\191]")
            or name:find("\240\158\129[\128-\191]")
            or name:find("\240\158\130[\128-\143]")) then
            return true
        end
    end
    return false
end

local function Send(message, channel)
    if not message:find("%S") then return end
    if not channel then GT.Print("[Only me] " .. message); return end
    local ok = pcall(C_ChatInfo.SendChatMessage, message, channel)
    if not ok then GT.Print("[Chat unavailable] " .. message) end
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
        local channel = GT.ResolveChannel(GT.db.greetChannel)
        if GT.db.greetRegularEnabled then Send(GT.db.greetMessage, channel) end
        local extra = GT.db.greetCyrillicMessage
        if GT.db.greetCyrillicEnabled and extra:find("%S") and not IsInRaid() and HasCyrillicPartyMember() then
            Send(extra, channel)
        end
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
        GT.Print("AutoGreet greeting message is blank.")
    end
    if GT.db.greetCyrillicMessage:find("%S") then
        GT.Print("[Cyrillic greeting preview] " .. GT.db.greetCyrillicMessage)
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
