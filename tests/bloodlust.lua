-- Run from the repository root with luajit tests/bloodlust.lua.
local onEvent
local now, auras, messages = 0, {}, {}
local channel = "PARTY"
local GT = {
    db = { bloodlustEnabled = true, bloodlustMessage = "Bloodlust Ready" },
    ResolveChannel = function(mode)
        assert(mode == "AUTO")
        return channel
    end,
    Print = function(message) messages[#messages + 1] = { message, "LOCAL" } end,
}

function CreateFrame()
    return {
        RegisterEvent = function() end,
        RegisterUnitEvent = function(_, event, unit)
            assert(event == "UNIT_AURA" and unit == "player")
        end,
        SetScript = function(_, _, callback) onEvent = callback end,
    }
end

function GetTime() return now end
local restricted
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
        if restricted then error("Aura access restricted") end
        return auras[id]
    end,
}
C_ChatInfo = {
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
