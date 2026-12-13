-- Audit 13/12, point 13: every withdrawal of a guild card ever made left again at every login. A
-- withdrawal is now told at each catch-up for 38 days, then only to a member who still asks about
-- the card ("V"). It is never forgotten: the card stays withdrawn, and a member back after a long
-- absence who still holds it is told at his own login.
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
local tick
C_Timer = {
    NewTicker = function(every, fn)
        if every == 0.5 then tick = fn end
        return { Cancel = function() end }
    end,
    After = function() end,
}
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
local function pass(seconds)
    for _ = 1, seconds do
        now = now + 1
        if tick then tick() tick() end
    end
end
local G, s = GL.GuildProfiles, GL.Bounties.GuildScope()
s.journal = s.journal or { cards = {}, hidden = {}, withdrawn = {}, secrets = {}, seq = 0 }
local j = s.journal

-- Three withdrawals of cards by the mate, heard from the wire.
local function token(n) return ("%032x"):format(n):sub(-32) end
local keys = {}
for n, target in ipairs({ "Player-1-fresh", "Player-1-old", "Player-1-legacy" }) do
    G.Receive(s, me, mate, table.concat({ "D", mate, target, token(n) }, ";"))
    local key = mate .. ":" .. target .. ":" .. GL.RevocationDigest(token(n)):sub(1, 32)
    assert(j.withdrawn[key] == token(n), "withdrawal kept: " .. target)
    assert(j.withdrawnAt[key] == now, "withdrawal dated: " .. target)
    keys[target] = key
end
-- One made 40 days ago, one saved by an older version without its date.
j.withdrawnAt[keys["Player-1-old"]] = now - 40 * 86400
j.withdrawnAt[keys["Player-1-legacy"]] = nil

local function told(target)
    for _, text in ipairs(sent) do
        if text:find("^J;D;" .. mate:gsub("%-", "%%-") .. ";" .. target:gsub("%-", "%%-") .. ";") then return true end
    end
    return false
end
sent = {}
G.CatchUp(s, me, true)
pass(30)
assert(told("Player-1-fresh"), "a recent withdrawal is told at login")
assert(told("Player-1-legacy"), "an undated withdrawal is told, and dated now")
assert(j.withdrawnAt[keys["Player-1-legacy"]], "the undated withdrawal got its date")
assert(not told("Player-1-old"), "a withdrawal older than 38 days no longer leaves at every login")
assert(j.withdrawn[keys["Player-1-old"]], "the old withdrawal is never forgotten")

-- A member back after a long absence still holds the old card and asks about it: he is told.
sent = {}
G.Receive(s, me, mate, "V;" .. keys["Player-1-old"])
pass(5)
assert(told("Player-1-old"), "a member who asks about an old withdrawn card is told")
-- The old card cannot come back.
G.Receive(s, me, mate, table.concat({ "C", "Player-1-old", GL.RevocationDigest(token(2)):sub(1, 32), now, ("a"):rep(16), "Old Example" }, ";"))
assert(not G.ForTarget("Player-1-old"), "an old withdrawn card is refused")

assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS guild withdrawn age: told at login for 38 days, never forgotten, told to whoever asks")
