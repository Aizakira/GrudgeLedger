-- Owner, 01/12: a winning claim heard long after the moment it gives, when a rival claim dated after
-- it had come first. The payers are told; nothing is blocked. An honest late claim with no rival, or
-- a rival heard after it, says nothing.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, issuer, first, late = mock.units.player.guid, "Player-1-issuer", "Player-1-first", "Player-1-late"
local roster = { { "Testeur-Realm", me, true }, { "Issuer-Realm", issuer, true }, { "First-Realm", first, true },
    { "Late-Realm", late, true } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function() return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function(_, fn) fn() end }
mock.Fire("GUILD_ROSTER_UPDATE")
local printed = {}
GL.Print = function(text) printed[#printed + 1] = text end
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLBounty1", text, "GUILD", from) end
local function warned()
    for _, text in ipairs(printed) do if text:find("est arrivée", 1, true) then return text end end
end

local function bounty(target, seq)
    hear(table.concat({ "O", issuer, seq, now, target, 100000, "Cible" }, ";"), "Issuer-Realm")
    local id = issuer .. ":" .. seq
    now = now + 10
    assert(GL.Bounties.Pledge(id, 50000))
    return id
end

-- The rival's claim comes first; ten minutes later, a claim dated a minute before it wins.
local id = bounty("Player-1-target01", now * 1000 + 1)
now = now + 100
local rivalTime = now
hear(table.concat({ "K", first, rivalTime * 1000 + 2, rivalTime, id, "", "" }, ";"), "First-Realm")
now = now + 600
local lateSeq = (rivalTime - 60) * 1000 + 3
hear(table.concat({ "K", late, lateSeq, rivalTime - 60, id, "", "" }, ";"), "Late-Realm")
now = now + 5
hear(table.concat({ "F", issuer, now * 1000 + 4, now, id, late .. ":" .. lateSeq, "" }, ";"), "Issuer-Realm")
local o = GL.Bounties.List()[id]
assert(o and o.winner and o.winner.actor == late, "the earliest claim still wins: nothing is blocked")
local text = assert(warned(), "the payer is told the winning claim came late")
assert(text:find("Late", 1, true) and text:find("First", 1, true) and text:find("11 min", 1, true), text)

-- A late claim with no rival heard before it: an honest disconnection, nothing said.
printed = {}
local quiet = bounty("Player-1-target02", now * 1000 + 5)
now = now + 100
local quietTime = now
now = now + 900
local quietSeq = quietTime * 1000 + 6
hear(table.concat({ "K", late, quietSeq, quietTime, quiet, "", "" }, ";"), "Late-Realm")
now = now + 30
hear(table.concat({ "K", first, now * 1000 + 7, now, quiet, "", "" }, ";"), "First-Realm")
now = now + 5
hear(table.concat({ "F", issuer, now * 1000 + 8, now, quiet, late .. ":" .. quietSeq, "" }, ";"), "Issuer-Realm")
assert(GL.Bounties.List()[quiet].winner.actor == late)
assert(not warned(), "no rival came before the late claim: nothing to say")
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS bounty claim late: a winning claim heard long after its moment, behind a rival's, is told to the payers")
