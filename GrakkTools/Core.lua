local addonName, GT = ...

GT.defaults = {
    greetEnabled = true,
    greetMessage = "hello :)",
    greetCyrillicMessage = "privet :)",
    greetDelay = 2.5,
    greetChannel = "AUTO",
    bloodlustEnabled = true,
    bloodlustMessage = "Bloodlust Ready",
    lootEnabled = true,
    lootSkipOwned = true,
    lootDelay = 3,
    lootItemIDs = "",
    lootMessage = "Hi! Do you need %item? I'd love to use it if you don't.",
}

GT.channels = { "AUTO", "PARTY", "RAID", "INSTANCE_CHAT", "SAY", "LOCAL" }
GT.channelLabels = {
    AUTO = "Automatic", PARTY = "Party", RAID = "Raid",
    INSTANCE_CHAT = "Instance group", SAY = "Say (inside instances)", LOCAL = "Only me",
}

function GT.Print(message)
    print("|cff8cceffGrakkTools:|r " .. message)
end

function GT.SaveMessage(text)
    return (text:gsub("[\r\n|]", ""):sub(1, 180))
end

function GT.NormalizeDelay(value, default, maximum)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(0, math.min(maximum, value))
end

local function InitializeDB()
    local saved = type(GrakkToolsDB) == "table" and GrakkToolsDB or {}
    local db = {}
    for key, default in pairs(GT.defaults) do
        local value = saved[key]
        if type(value) ~= type(default) then value = default end
        db[key] = value
    end
    if not GT.channelLabels[db.greetChannel] then db.greetChannel = GT.defaults.greetChannel end
    db.greetDelay = GT.NormalizeDelay(db.greetDelay, GT.defaults.greetDelay, 30)
    db.lootDelay = GT.NormalizeDelay(db.lootDelay, GT.defaults.lootDelay, 60)
    db.greetMessage = GT.SaveMessage(db.greetMessage)
    db.greetCyrillicMessage = GT.SaveMessage(db.greetCyrillicMessage)
    db.bloodlustMessage = GT.SaveMessage(db.bloodlustMessage)
    db.lootMessage = GT.SaveMessage(db.lootMessage)
    GrakkToolsDB, GT.db = db, db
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

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    InitializeDB()
    GT.AutoGreet.Initialize()
    GT.LootWatch.Initialize()
    GT.Bloodlust.Initialize()
end)

SLASH_GRAKKTOOLS1 = "/grakktools"
SLASH_GRAKKTOOLS2 = "/gt"
SlashCmdList.GRAKKTOOLS = function()
    GT.ToggleSettings()
end
