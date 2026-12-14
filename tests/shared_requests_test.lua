-- Audit 13/12, point 8: answers to "J;S2;Q" leave on the guild channel, so a member who hears another
-- member ask about the same player, with nothing fresher than what it knows, does not ask again.
-- A request that already holds fresher data than ours would not bring us what we lack: we still ask.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, mate = mock.units.player.guid, "Player-1-mate"
local roster = { { "Testeur-Realm", me, true }, { "Mate-Realm", mate, true } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
local sent = {}
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
local tick, timers = nil, {}
C_Timer = {
    NewTicker = function(every, fn)
        if every == 0.5 then tick = fn end
        return { Cancel = function() end }
    end,
    After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end,
}
local function pass(seconds)
    for _ = 1, seconds do
        now = now + 1
        local due = timers
        timers = {}
        for _, timer in ipairs(due) do
            if timer.at <= now then timer.fn() else timers[#timers + 1] = timer end
        end
        if tick then tick() end
    end
end
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
pass(1)
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLBounty1", text, "GUILD", from) end
local B, S = GL.Bounties, GL.SharedDossiers
local function asked(target)
    local n = 0
    for _, text in ipairs(sent) do
        if text:find("J;S2;Q;" .. target .. ";", 1, true) then n = n + 1 end
    end
    return n
end

local covered = GL.IdentityFromName("Target", "Example", "Player-1-target")
local fresher = GL.IdentityFromName("Other", "Example", "Player-1-other")
for _, foe in ipairs({ covered, fresher }) do
    foe.faction = "Horde"
    GL.Remember(foe)
    assert(B.Post(foe.guid, foe.fullName, 50000))
end
pass(10)
assert(asked(covered.guid) == 1 and asked(fresher.guid) == 1, "both open bounties are asked about once")

-- Five minutes later both are due again. Another member asks first.
pass(300)
sent = {}
hear("J;S2;Q;" .. covered.guid .. ";0,0,0,0,0,0,0,0,0,0,0", "Mate-Realm")
hear("J;S2;Q;" .. fresher.guid .. ";" .. now .. ",0,0,0,0,0,0,0,0,0,0", "Mate-Realm")
S.Refresh()
pass(10)
assert(asked(covered.guid) == 0, "the guild already hears the answers to the same request")
assert(asked(fresher.guid) == 1, "a request fresher than what we know does not bring what we lack")

-- The heard request counts like ours: five minutes later we ask again.
pass(300)
sent = {}
S.Refresh()
pass(10)
assert(asked(covered.guid) == 1, "asked again once the heard request is five minutes old")

assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS shared requests: a request heard on the guild channel counts as ours when it covers what we know")
