local _, GT = ...
local Defensives = {}
GT.Defensives = Defensives

local ICON_SIZE, GAP = 44, 5
local bar = CreateFrame("Frame", nil, UIParent)
bar:SetPoint("TOP", UIParent, "CENTER", 0, -250)
bar:Hide()
local events = CreateFrame("Frame")
local icons = {}

local function CreateIcon(index)
    local icon = CreateFrame("Frame", nil, bar)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("TOPLEFT", (index - 1) * (ICON_SIZE + GAP), 0)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.texture:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    local cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    cooldown:SetCountdownAbbrevThreshold(3600)
    cooldown:SetMinimumCountdownDuration(0)
    icon.cooldown = cooldown

    local overlay = CreateFrame("Frame", nil, icon)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    local charges = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    charges:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.charges = charges
    icons[index] = icon
    return icon
end

local function UpdateCooldowns()
    if not bar:IsShown() then return end
    for _, icon in ipairs(icons) do
        if icon:IsShown() then
            local spellID = icon.spellID
            local duration = C_Spell.GetSpellChargeDuration(spellID) or C_Spell.GetSpellCooldownDuration(spellID, true)
            if duration then icon.cooldown:SetCooldownFromDurationObject(duration)
            else icon.cooldown:Clear() end

            local info = C_Spell.GetSpellCharges(spellID)
            local maxCharges = not (issecretvalue and issecretvalue(info)) and info and info.maxCharges
            if not (issecretvalue and issecretvalue(maxCharges)) and maxCharges and maxCharges > 1 then
                -- Pass the count directly to the display. It can be secret in combat.
                icon.charges:SetText(info.currentCharges)
            else
                icon.charges:SetText("")
            end
        end
    end
end

function Defensives.Refresh()
    if not GT.db.defensiveBarEnabled then bar:Hide(); return end
    local count = 0
    for _, entry in ipairs(GT.db.defensiveSpells) do
        if not entry.hidden then
            local spellID = C_Spell.GetOverrideSpell(entry.id)
            if C_SpellBook.IsSpellKnown(entry.id) or C_SpellBook.IsSpellKnown(spellID) then
                count = count + 1
                local icon = icons[count] or CreateIcon(count)
                icon.spellID = spellID
                icon.texture:SetTexture(C_Spell.GetSpellTexture(spellID))
                icon:Show()
            end
        end
    end
    for index = count + 1, #icons do icons[index]:Hide() end
    if count > 0 then
        local width = count * (ICON_SIZE + GAP) - GAP
        bar:SetSize(width, ICON_SIZE)
        bar:SetScale(math.min(1, (UIParent:GetWidth() - 24) / width))
    end
    bar:SetShown(count > 0)
    UpdateCooldowns()
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_CHARGES", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "DISPLAY_SIZE_CHANGED" }) do
    events:RegisterEvent(event)
end
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
events:SetScript("OnEvent", function(_, event)
    if not GT.db then return end
    if event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES"
        or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        UpdateCooldowns()
    else
        Defensives.Refresh()
    end
end)
