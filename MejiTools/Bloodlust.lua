local _, GT = ...
local Bloodlust = {}
GT.Bloodlust = Bloodlust

-- Shared lockouts for Bloodlust, Heroism, Time Warp, Hunter variants,
-- Fury of the Aspects, and Drums. The haste buffs end much earlier.
local lockouts = { 57724, 57723, 80354, 95809, 160455, 264689, 390435 }
local frame = CreateFrame("Frame")
local previousExpiration, expiryTimer
local observed = {}
local panel
local preview = false
local displayKnown

local function ReadExpiration(spellID)
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
    if not ok or (issecretvalue and issecretvalue(aura)) then return end
    if not aura then return 0 end
    local expiration = aura.expirationTime
    if (issecretvalue and issecretvalue(expiration))
        or type(expiration) ~= "number" or expiration <= 0 then return end
    return expiration
end

local function ReadLockout(now)
    local latest = 0
    local blocked, readable = false, false
    for _, spellID in ipairs(lockouts) do
        local expiration = ReadExpiration(spellID)
        if not expiration then
            -- An unreadable variant only blocks readiness if we saw it active.
            blocked = blocked or observed[spellID] ~= nil
        elseif expiration > now then
            readable = true
            observed[spellID] = true
            latest = math.max(latest, expiration)
        else
            readable = true
            observed[spellID] = nil
        end
    end
    if blocked or not readable then return end
    return latest
end

local function Announce(message, channel)
    if not message:find("%S") then return end
    if C_ChallengeMode.IsChallengeModeActive() or GT.ChatLocked() then
        UIErrorsFrame:AddMessage(message, 0.55, 0.81, 1)
    end
    GT.SendGroupMessage(message, channel)
end

function Bloodlust.Test(send)
    local message = GT.db.bloodlustMessage
    if not message:find("%S") then GT.Print("The Bloodlust message is blank."); return end
    local channel = GT.ResolveChannel(GT.db.bloodlustChannel)
    if send then
        Announce("[Bloodlust test] " .. message, channel)
    else
        local destination = not GT.ChatLocked() and channel and GT.channelLabels[channel] or "Only me"
        GT.Print("[Bloodlust preview • " .. destination .. "] " .. message)
    end
end

local function Check()
    local now = GetTime()
    local expiration = ReadLockout(now)
    displayKnown = expiration ~= nil
    if not expiration then return end

    if expiration == previousExpiration then return end
    -- Aura removal can arrive just before the reported expiration time.
    if expiration == 0 and previousExpiration and now < previousExpiration
        and previousExpiration - now <= 0.25 then return end

    local expired = previousExpiration and expiration == 0 and now >= previousExpiration
    previousExpiration = expiration > 0 and expiration or nil
    if expiryTimer then expiryTimer:Cancel(); expiryTimer = nil end
    if previousExpiration then
        expiryTimer = C_Timer.NewTimer(previousExpiration - now, function()
            expiryTimer = nil
            Check()
        end)
    end
    if not expired or not GT.db.bloodlustEnabled then return end

    Announce(GT.db.bloodlustMessage, GT.ResolveChannel(GT.db.bloodlustChannel))
end

function Bloodlust.RefreshPanel()
    if not panel then return end
    local db = GT.db
    panel:EnableMouse(preview or not db.bloodlustPanelLocked)
    panel:SetShown(preview or (db.bloodlustPanel and IsInGroup()
        and (not db.bloodlustPanelMythicOnly or C_ChallengeMode.IsChallengeModeActive())))
end

function Bloodlust.SetPanelPreview(shown)
    preview = shown
    panel:SetFrameStrata(preview and "FULLSCREEN_DIALOG" or "MEDIUM")
    Bloodlust.RefreshPanel()
end

local function PlacePanel()
    local position = GT.db.bloodlustPanelPosition
    panel:ClearAllPoints()
    if position then
        panel:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    else
        panel:SetPoint("TOP", UIParent, "TOP", 0, -104)
    end
end

function Bloodlust.ResetPanel()
    GT.db.bloodlustPanelPosition = nil
    PlacePanel()
    Bloodlust.RefreshPanel()
end

function Bloodlust.Initialize()
    frame:RegisterUnitEvent("UNIT_AURA", "player")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    frame:RegisterEvent("CHALLENGE_MODE_START")
    frame:RegisterEvent("CHALLENGE_MODE_COMPLETED")
    frame:RegisterEvent("CHALLENGE_MODE_RESET")
    frame:SetScript("OnEvent", function(_, event)
        if event ~= "GROUP_ROSTER_UPDATE" then Check() end
        Bloodlust.RefreshPanel()
    end)

    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:SetSize(150, 28)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        if preview or not GT.db.bloodlustPanelLocked then self:StartMoving() end
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        GT.db.bloodlustPanelPosition = { x = x - parentX, y = y - parentY }
        PlacePanel()
    end)
    PlacePanel()
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    panel:SetBackdropColor(0.06, 0.08, 0.12, 0.85)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER")
    local elapsed = 1
    panel:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.2 then return end
        elapsed = 0
        if preview then
            label:SetText("Bloodlust ready")
            return
        end
        if previousExpiration then
            local seconds = math.ceil(previousExpiration - GetTime())
            if seconds > 0 then
                label:SetText(("Bloodlust  %d:%02d"):format(math.floor(seconds / 60), seconds % 60))
                return
            end
        end
        label:SetText(displayKnown and "Bloodlust ready" or "Bloodlust unavailable")
    end)
    Bloodlust.RefreshPanel()
end
