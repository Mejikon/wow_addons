local _, GT = ...
local Defensives = {}
GT.Defensives = Defensives

local ICON_SIZE, GAP = 44, 5
local bar = CreateFrame("Button", nil, UIParent)
bar:SetPoint("TOP", UIParent, "CENTER", 0, -250)
bar:SetMovable(true)
bar:SetClampedToScreen(true)
bar:RegisterForDrag("LeftButton")
bar:Hide()
local events = CreateFrame("Frame")
local icons = {}
local moving = false

local function PlaceBar()
    bar:ClearAllPoints()
    local position = GT.db.defensiveBarPosition
    if position then
        local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
        bar:SetPoint("CENTER", UIParent, "CENTER", position.x / scale, position.y / scale)
    else
        bar:SetPoint("TOP", UIParent, "CENTER", 0, -250)
    end
end

bar:SetScript("OnDragStart", function(self)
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
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if x and y and parentX and parentY then
        GT.db.defensiveBarPosition = { x = x * scale - parentX, y = y * scale - parentY }
    end
    PlaceBar()
end
bar:SetScript("OnDragStop", SavePosition)
bar:SetScript("OnHide", SavePosition)

local function BaseSpell(spellID)
    return C_SpellBook.FindBaseSpellByID(spellID) or spellID
end

local function UpdateHotkeys()
    if not bar:IsShown() then return end
    local keys = {}
    for _, prefix in ipairs(ActionButtonUtil.ActionBarButtonNames) do
        for index = 1, NUM_ACTIONBAR_BUTTONS do
            local button = _G[prefix .. index]
            if button and button.action and button:IsVisible() then
                local kind, id = GetActionInfo(button.action)
                if kind == "macro" and id then id = GetMacroSpell(id)
                elseif kind ~= "spell" then id = nil end
                if type(id) == "number" and not (issecretvalue and issecretvalue(id)) then
                    local spellID = BaseSpell(id)
                    if not keys[spellID] then
                        keys[spellID] = (button.bindingAction and GetBindingKey(button.bindingAction))
                            or GetBindingKey("CLICK " .. button:GetName() .. ":LeftButton")
                    end
                end
            end
        end
    end
    for _, icon in ipairs(icons) do
        if icon:IsShown() then
            local key = keys[BaseSpell(icon.spellID)]
            icon.hotkey:SetText(key and GetBindingText(key, 1) or "")
        end
    end
end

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
    icon.hotkey = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    icon.hotkey:SetPoint("TOPLEFT", 2, -2)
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
        if not moving then PlaceBar() end
    end
    bar:SetShown(count > 0)
    UpdateCooldowns()
    UpdateHotkeys()
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_CHARGES", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "DISPLAY_SIZE_CHANGED",
    "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_MACROS" }) do
    events:RegisterEvent(event)
end
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
events:SetScript("OnEvent", function(_, event)
    if not GT.db then return end
    if event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES"
        or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        UpdateCooldowns()
    elseif event == "UPDATE_BINDINGS" or event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED"
        or event == "UPDATE_BONUS_ACTIONBAR" or event == "UPDATE_MACROS" then
        UpdateHotkeys()
    else
        Defensives.Refresh()
    end
end)
