local _, GT = ...
local Bloodlust = {}
GT.Bloodlust = Bloodlust

-- Shared lockouts for Bloodlust, Heroism, Time Warp, Hunter variants,
-- Fury of the Aspects, and Drums. The haste buffs end much earlier.
local lockouts = { 57724, 57723, 80354, 95809, 160455, 264689, 390435 }
local frame = CreateFrame("Frame")
local previousExpiration

local function ReadLockout()
    local latest = 0
    for _, spellID in ipairs(lockouts) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if not ok or (issecretvalue and issecretvalue(aura)) then return end
        if aura then
            local expiration = aura.expirationTime
            if (issecretvalue and issecretvalue(expiration))
                or type(expiration) ~= "number" or expiration <= 0 then return end
            latest = math.max(latest, expiration)
        end
    end
    return latest
end

local function Check()
    local expiration = ReadLockout()
    if not expiration then return end

    local expired = previousExpiration and expiration == 0 and GetTime() >= previousExpiration
    previousExpiration = expiration > 0 and expiration or nil
    if not expired or not GT.db.bloodlustEnabled then return end

    local message = GT.db.bloodlustMessage
    if not message:find("%S") then return end
    local channel = GT.ResolveChannel("AUTO")
    if channel and pcall(C_ChatInfo.SendChatMessage, message, channel) then return end
    GT.Print(message)
end

function Bloodlust.Initialize()
    frame:RegisterUnitEvent("UNIT_AURA", "player")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", Check)
end
