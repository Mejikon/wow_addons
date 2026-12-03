-- Run from the repository root with luajit tests/bloodlust.lua.
local onEvent, timer, update, panelText, panelShown, mouseEnabled, anchor
local dragStop
local now, auras, messages = 0, {}, {}
local channel = "PARTY"
local GT = {
    db = { bloodlustEnabled = true, bloodlustMessage = "Bloodlust Ready", bloodlustPanel = true,
        bloodlustPanelLocked = true },
    channelLabels = { PARTY = "Party" },
    ResolveChannel = function(mode)
        assert(mode == "AUTO")
        return channel
    end,
    Print = function(message) messages[#messages + 1] = { message, "LOCAL" } end,
}

function CreateFrame(_, _, _, template)
    if template == "BackdropTemplate" then
        local function noop() end
        return {
            SetSize = noop, SetBackdrop = noop, SetBackdropColor = noop, SetMovable = noop,
            SetClampedToScreen = noop, RegisterForDrag = noop, ClearAllPoints = noop,
            StopMovingOrSizing = noop,
            GetCenter = function() return 500, 300 end,
            SetPoint = function(_, ...) anchor = { ... } end,
            EnableMouse = function(_, enabled) mouseEnabled = enabled end,
            SetShown = function(_, shown) panelShown = shown end,
            CreateFontString = function()
                return { SetPoint = noop, SetText = function(_, text) panelText = text end }
            end,
            SetScript = function(_, event, callback)
                if event == "OnUpdate" then update = callback end
                if event == "OnDragStop" then dragStop = callback end
            end,
        }
    end
    return {
        RegisterEvent = function() end,
        RegisterUnitEvent = function(_, event, unit)
            assert(event == "UNIT_AURA" and unit == "player")
        end,
        SetScript = function(_, _, callback) onEvent = callback end,
    }
end

function IsInGroup() return true end
UIParent = { GetCenter = function() return 400, 250 end }
local activeKey = false
C_ChallengeMode = { IsChallengeModeActive = function() return activeKey end }
function GetTime() return now end
local restricted, restrictedSpell, chatLocked
C_Timer = {
    NewTimer = function(delay, callback)
        assert(delay > 0)
        timer = callback
        return { Cancel = function() timer = nil end }
    end,
}
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
        if restricted or id == restrictedSpell then error("Aura access restricted") end
        return auras[id]
    end,
}
C_ChatInfo = {
    InChatMessagingLockdown = function() return chatLocked end,
    SendChatMessage = function(message, destination)
        messages[#messages + 1] = { message, destination }
    end,
}

assert(loadfile("GrakkTools/Bloodlust.lua"))("GrakkTools", GT)
GT.Bloodlust.Initialize()
onEvent()
assert(#messages == 0, "login without a lockout must be silent")

for index, id in ipairs({ 57724, 57723, 80354, 95809, 160455, 264689, 390435 }) do
    auras[id] = { expirationTime = now + 600 }
    onEvent()
    now = now + 600
    auras[id] = nil
    onEvent()
    onEvent()
    assert(#messages == index, "expected exactly one message for spell " .. id)
    assert(messages[index][1] == "Bloodlust Ready" and messages[index][2] == "PARTY")
end

messages = {}
GT.db.bloodlustMessage = "Lust again!"
channel = nil
auras[57724] = { expirationTime = now + 10 }
auras[80354] = { expirationTime = now + 20 }
onEvent()
now = now + 10
auras[57724] = nil
onEvent()
assert(#messages == 0, "another lockout is still active")
now = now + 10
auras[80354] = nil
restricted = true
onEvent()
assert(#messages == 0, "unreadable auras must not trigger an announcement")
restricted = false
onEvent()
assert(#messages == 1 and messages[1][1] == "Lust again!" and messages[1][2] == "LOCAL")

auras[57724] = { expirationTime = now + 600 }
onEvent()
auras[57724] = nil
onEvent()
assert(#messages == 1, "an early removal must not count as expiry")

for _, enabled in ipairs({ false, true }) do
    GT.db.bloodlustEnabled = enabled
    GT.db.bloodlustMessage = enabled and " " or "Bloodlust Ready"
    auras[57724] = { expirationTime = now + 600 }
    onEvent()
    auras[57724] = nil
    now = now + 600
    onEvent()
    assert(#messages == 1, "disabled or blank announcements must be silent")
end

GT.db.bloodlustMessage = "Bloodlust Ready"
channel, chatLocked, restrictedSpell = "INSTANCE_CHAT", true, 57724
auras[80354] = { expirationTime = now + 600 }
onEvent()
assert(timer, "an unreadable variant must not hide a readable lockout")
update(nil, 1)
assert(panelShown and panelText == "Bloodlust  10:00")
now = now + 599.9
auras[80354] = nil
onEvent()
assert(#messages == 1, "an aura update just before expiry must wait for the deadline")
now = now + 0.2
timer()
onEvent()
assert(#messages == 2 and messages[2][2] == "LOCAL",
    "expiry must alert once even when group chat is restricted")
update(nil, 1)
assert(panelText == "Bloodlust ready")
GT.db.bloodlustPanel = false
GT.Bloodlust.RefreshPanel()
assert(not panelShown)

GT.db.bloodlustPanel = true
GT.db.bloodlustPanelLocked = false
GT.db.bloodlustPanelMythicOnly = true
GT.Bloodlust.RefreshPanel()
assert(not panelShown and mouseEnabled)
activeKey = true
onEvent(nil, "CHALLENGE_MODE_START")
assert(panelShown)
dragStop({ StopMovingOrSizing = function() end, GetCenter = function() return 500, 300 end })
assert(GT.db.bloodlustPanelPosition.x == 100 and GT.db.bloodlustPanelPosition.y == 50)
assert(anchor[1] == "CENTER" and anchor[4] == 100 and anchor[5] == 50)
GT.Bloodlust.ResetPanel()
assert(not GT.db.bloodlustPanelPosition and anchor[1] == "TOP")

channel, chatLocked = "PARTY", false
GT.Bloodlust.Test(false)
assert(messages[3][1]:find("Party", 1, true) and messages[3][2] == "LOCAL")
GT.Bloodlust.Test(true)
assert(messages[4][1] == "[Bloodlust test] Bloodlust Ready" and messages[4][2] == "PARTY")
