-- Audit 02/12 (0.64.2): what the guild lost in silence. Each block plays one loss found by reading both
-- ends of the message, with the mock's roster saying who is online (the older tests never did).
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, hunter, mate, third = mock.units.player.guid, "Player-1-hunter", "Player-1-mate", "Player-1-third"
local roster = { { "Testeur-Realm", me, true }, { "Hunter-Realm", hunter, false }, { "Mate-Realm", mate, true }, { "Third-Realm", third, true } }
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
local B = GL.Bounties

-- A claim first learned from a third member, then heard from its hunter, names the winner.
local foe = GL.IdentityFromName("Target", "Example", "Player-1-target")
foe.faction = "Horde"
GL.Remember(foe)
local order = assert(B.Post(foe.guid, foe.fullName, 50000))
now = now + 100
local claim = table.concat({ "K", hunter, now * 1000, now, order, "", "" }, ";")
hear("R;" .. claim, "Mate-Realm")
pass(5)
assert(B.List()[order].state ~= "fulfilled", "a relay never names a winner")
roster[2][3] = true
mock.Fire("GUILD_ROSTER_UPDATE")
pass(60)
hear(claim, "Hunter-Realm")
pass(3)
assert(B.List()[order].state == "fulfilled", "the hunter says it, the winner is named: " .. tostring(B.List()[order].state))

-- The totals of a connected member, passed on by another, reach whoever logs in.
hear("R;G;" .. mate .. ";Player-1-target;7;2", "Third-Realm")
local wins, losses = B.GuildFights("Player-1-target")
assert(wins == 7 and losses == 2, tostring(wins) .. " " .. tostring(losses))

-- The horn right after the automatic report of the same enemy.
pass(60)
B.GuildScope().shareSightings = { [me] = true }
local prowler = GL.IdentityFromName("Vex", "Night", "Player-1-vex")
sent = {}
GL.Emit("THREAT_SEEN", prowler, "enemy", false)
pass(3)
assert(sent[1] and sent[1]:find(";e;", 1, true), "the automatic report left: " .. tostring(sent[1]))
local result = {}
GL.Emit("CALL_FOR_HELP", prowler, nil, nil, result)
assert(result.sent, "a call for help does not wait for the automatic reports")
result = {}
GL.Emit("CALL_FOR_HELP", prowler, nil, nil, result)
assert(not result.sent, "one call every ten seconds")
-- A zone in an alphabet that takes three times its room no longer makes the call leave nowhere.
pass(12)
local zone = GetRealZoneText
GetRealZoneText = function() return ("\208\159"):rep(24) end
local far = GL.IdentityFromName(("\208\159"):rep(10), ("\208\159"):rep(10), "Player-1-far")
result = {}
GL.Emit("CALL_FOR_HELP", far, nil, nil, result)
assert(result.sent, "a long zone gives way")
GetRealZoneText = zone

-- What a caller believes heard is heard: three calls, eleven seconds apart.
local heard = 0
GL.On("GUILD_SIGHTING", function() heard = heard + 1 end)
pass(60)
for i = 1, 3 do
    hear("J;S2;V;Player-1-enemy" .. i .. ";1;h;Foe;Zone", "Mate-Realm")
    pass(11)
end
assert(heard == 3, "calls shown: " .. heard)
hear("J;S2;V;Player-1-enemy3;1;h;Foe;Zone", "Mate-Realm")
assert(heard == 3, "the same call again is not")

-- Someone who logs in while a catch-up is already leaving gets its beginning too.
pass(900)
roster[2][3] = false
mock.Fire("GUILD_ROSTER_UPDATE")
for i = 1, 40 do
    hear(table.concat({ "R;O", hunter, (now - i * 60) * 1000, now - i * 60, ("Player-1-t%04d"):format(i), 10000, "Cible " .. i }, ";"), "Mate-Realm")
end
pass(61)
sent = {}
hear("Q", "Mate-Realm")
local function relayed(from)
    local seen, n = {}, 0
    for i = from, #sent do
        if sent[i]:find("^R;O") and not seen[sent[i]] then seen[sent[i]], n = true, n + 1 end
    end
    return n
end
local second
for _ = 1, 600 do
    pass(1)
    if not second and relayed(1) >= 25 then
        second = #sent + 1
        hear("Q", "Third-Realm")
    end
end
assert(second and relayed(second) == 40, "bounties sent after the second login: " .. tostring(second and relayed(second)))

-- A player known by the first name alone keeps the guild's card about them.
GL.Remember(GL.IdentityFromName("Solo", nil, "Player-1-solo"))
hear("J;C;Player-1-solo;" .. ("a"):rep(32) .. ";" .. now .. ";" .. ("b"):rep(16) .. ";Solo Familyname", "Mate-Realm")
assert(GL.GuildProfiles.ForTarget("Player-1-solo"), "the card of a player known by the first name")
hear("J;C;Player-1-solo;" .. ("c"):rep(32) .. ";" .. now .. ";" .. ("d"):rep(16) .. ";Autre Familyname", "Third-Realm")
assert(GL.NamesAgree("Solo", "Solo-Familyname") and not GL.NamesAgree("Solo", "Solomon Grundy") and not GL.NamesAgree("Solo Un", "Solo Deux"))

-- A character that left the guild no longer silences the others of the account.
GL.db.characterFactions[me] = "Alliance"
GL.db.characterFactions["Player-1-oldmain"] = "Alliance"
local s = B.GuildScope()
s.socialPublisher = "Player-1-oldmain"
pass(60)
sent = {}
assert(B.Post(foe.guid, foe.fullName, 100))
GL.AdjustReputation(foe, -5, "x", "manual")
pass(200)
hear("J;S2;Q;Player-1-target;0,0,0,0,0,0,0,0,0,0,0", "Mate-Realm")
pass(30)
assert(s.socialPublisher == me, "the character you play speaks: " .. tostring(s.socialPublisher))

assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS guild late arrivals: winner after a relay, totals, calls, a second login, first names, a main gone")
