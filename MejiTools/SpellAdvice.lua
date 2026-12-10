local _, GT = ...
local Advice = {}
GT.SpellAdvice = Advice

local BLOOD = 250
local opener = {
    { 43265, "Death and Decay", "Place it where you expect to fight." },
    { 195292, "Death's Caress", "Use just before the pull for Bone Shield and Blood Plague." },
    { 49028, "Dancing Rune Weapon", "With Deathbringer, cast Reaper's Mark first if both are ready." },
    { 46585, "Raise Dead" },
    { 50842, "Blood Boil", "Spread Blood Plague." },
}
local step
local displayedSpell
local accuracy
local elapsed = 0
local events = CreateFrame("Frame")
local panel = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
panel:SetSize(58, 58)
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:SetClampRectInsets(0, 0, 0, -22)
panel:EnableMouse(true)
panel:SetFrameStrata("FULLSCREEN_DIALOG")
panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
panel:SetBackdropColor(0, 0, 0, 1)
panel:RegisterForClicks("LeftButtonUp", "RightButtonUp")
panel:RegisterForDrag("LeftButton")
panel:Hide()

local icon = panel:CreateTexture(nil, "ARTWORK")
icon:SetPoint("TOPLEFT", 5, -5)
icon:SetPoint("BOTTOMRIGHT", -5, 5)

local percent = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
percent:SetPoint("TOP", panel, "BOTTOM", 0, -4)
percent:SetTextColor(1, 1, 1)

local function IsBlood()
    local index = C_SpecializationInfo.GetSpecialization()
    return index and C_SpecializationInfo.GetSpecializationInfo(index) == BLOOD
end

local function PlacePanel()
    local position = GT.db.spellAdvicePosition
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", UIParent, "CENTER", position and position.x or 0, position and position.y or -184)
end

local moving = false
panel:SetScript("OnDragStart", function(self)
    if not IsShiftKeyDown() then return end
    moving = true
    self:StartMoving()
end)
local function SavePosition(self)
    if not moving then return end
    moving = false
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if x and y and parentX and parentY then
        GT.db.spellAdvicePosition = { x = x - parentX, y = y - parentY }
    end
    PlacePanel()
end
panel:SetScript("OnDragStop", SavePosition)
panel:SetScript("OnHide", SavePosition)

local function UpdateIcon()
    local spell
    local enabled = GT.db.spellAdviceEnabled and IsBlood()
    if enabled then
        if step then
            spell = opener[step][1]
        elseif C_AssistedCombat and C_AssistedCombat.IsAvailable() then
            spell = C_AssistedCombat.GetNextCastSpell(false)
        end
        if issecretvalue and issecretvalue(spell) then spell = nil end
    else
        step = nil
    end
    local texture = spell and C_Spell.GetSpellTexture(spell)
    if issecretvalue and issecretvalue(texture) then texture = nil end
    displayedSpell = texture and spell or nil
    icon:SetTexture(texture)
    local showAccuracy = enabled and accuracy ~= nil
    percent:SetShown(showAccuracy)
    panel:SetShown(texture ~= nil or showAccuracy)
end

local function TrackAccuracy(mode)
    accuracy = mode and { mode = mode, correct = 0, total = 0, pending = {} } or nil
    percent:SetText("—%")
end

function Advice.ToggleAccuracyTest()
    if C_ChallengeMode.IsChallengeModeActive() then return end
    if not GT.db.spellAdviceEnabled or not IsBlood() then
        GT.Print("Enable spell recommendations in Blood specialization to test accuracy.")
        return
    end
    local testing = accuracy and accuracy.mode == "test"
    if testing then TrackAccuracy() else TrackAccuracy("test") end
    UpdateIcon()
end

local function BaseSpell(spell)
    return C_SpellBook.FindBaseSpellByID(spell) or spell
end

local function IsRotationSpell(spell, recommended)
    if spell == recommended then return true end
    if not C_AssistedCombat then return false end
    for _, rotationSpell in ipairs(C_AssistedCombat.GetRotationSpells()) do
        if BaseSpell(rotationSpell) == spell then return true end
    end
    return false
end

local function RecordCast(event, castGUID, spell)
    if not accuracy or accuracy.mode == "finished" or not GT.db.spellAdviceEnabled or not IsBlood() then return end
    if (issecretvalue and issecretvalue(castGUID)) or not castGUID then return end
    if event == "UNIT_SPELLCAST_SENT" then
        if not displayedSpell or (issecretvalue and issecretvalue(spell)) or not spell then return end
        spell = BaseSpell(spell)
        local recommended = BaseSpell(displayedSpell)
        if IsRotationSpell(spell, recommended) then
            accuracy.pending[castGUID] = spell == recommended
        end
        return
    end
    local correct = accuracy.pending[castGUID]
    accuracy.pending[castGUID] = nil
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" or correct == nil then return end
    accuracy.total = accuracy.total + 1
    if correct then accuracy.correct = accuracy.correct + 1 end
    percent:SetText(("%d%%"):format(math.floor(100 * accuracy.correct / accuracy.total + 0.5)))
end

function Advice.Refresh()
    UpdateIcon()
    if GT.db.spellAdviceEnabled then events:Show() else events:Hide() end
end

function Advice.StartOpener()
    if not GT.db.spellAdviceEnabled then GT.Print("Enable spell recommendations first."); return end
    if not IsBlood() then GT.Print("Switch to Blood specialization to start the opener."); return end
    step = 1
    UpdateIcon()
end

local function ShowOpenerTooltip(self)
    if not step then return end
    local entry = opener[step]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(("Opener %d/%d: %s"):format(step, #opener, entry[2]))
    if entry[3] then GameTooltip:AddLine(entry[3], 1, 1, 1, true) end
    GameTooltip:AddLine("Left-click to advance. Right-click to end the opener.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

panel:SetScript("OnEnter", ShowOpenerTooltip)
panel:SetScript("OnLeave", function() GameTooltip:Hide() end)
panel:SetScript("OnClick", function(self, button)
    if not step or IsShiftKeyDown() then return end
    step = button == "LeftButton" and step < #opener and step + 1 or nil
    UpdateIcon()
    if GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
        ShowOpenerTooltip(self)
    end
end)

events:Hide()
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET" }) do
    events:RegisterEvent(event)
end
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
    events:RegisterUnitEvent(event, "player")
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SENT" then
        local _, _, castGUID, spell = ...
        RecordCast(event, castGUID, spell)
        return
    elseif event:find("^UNIT_SPELLCAST_") then
        local _, castGUID = ...
        RecordCast(event, castGUID)
        return
    elseif event == "PLAYER_LOGIN" then
        PlacePanel()
    elseif event == "CHALLENGE_MODE_START" then
        TrackAccuracy("key")
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        if accuracy and accuracy.mode == "key" then
            accuracy.mode, accuracy.pending = "finished", {}
        end
    elseif event == "CHALLENGE_MODE_RESET" or event == "PLAYER_LEAVING_WORLD" then
        TrackAccuracy()
    elseif event == "PLAYER_ENTERING_WORLD" then
        TrackAccuracy(C_ChallengeMode.IsChallengeModeActive() and "key" or nil)
    end
    Advice.Refresh()
end)
events:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.15 then return end
    elapsed = 0
    UpdateIcon()
end)
