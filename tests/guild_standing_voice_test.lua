-- Owner, 01/12: a member never heard speaking for itself cannot answer a line made up in its name.
-- Such a line, passed on by another member, keeps its fights but not its voice. The member's first
-- message of the addon, whatever it says, gives it back, and that is remembered.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, relayer, silent = mock.units.player.guid, "Player-1-relayer", "Player-1-silent"
local roster = { { "Testeur-Realm", me, true }, { "Relayer-Realm", relayer, true }, { "Silent-Realm", silent, false } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function() return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
local B, V = GL.Bounties, GL.GuildStandings
local s = B.GuildScope()
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLBounty1", text, "GUILD", from) end
local function said(at, guild, f)
    return table.concat({ at, "Realm", guild, "H", f.deaths or 0, 0, 0, f.suffered or 0, 0, 0, f.grudges or 0, 0, f.vote or "-",
        0, "", 0, 0, 0, 0, 0, 0, "", 0 }, ";")
end
local function entry(guild)
    for _, g in ipairs((V.Summary())) do if g.name == guild then return g end end
end

-- The relayer speaks for itself and says the Wolves are at war with it: one voice against.
hear("GS;1;" .. relayer .. ";" .. said(now - 60, "Wolves", { vote = "w", deaths = 1, suffered = 100 }), "Relayer-Realm")
-- It passes on, in the name of a member never heard, a war on the Lambs and two deaths.
hear("R;GS;1;" .. silent .. ";" .. said(now - 30, "Lambs", { vote = "w", grudges = 3, deaths = 2, suffered = 200 }), "Relayer-Realm")
local wolves, lambs = assert(entry("Wolves")), assert(entry("Lambs"))
assert(wolves.contre == 1, "a member heard for itself has a voice")
assert(lambs.deaths == 2 and lambs.suffered > 0, "the line of a member never heard keeps its fights")
assert(lambs.contre == 0 and lambs.pour == 0 and lambs.grudges == 0, "and has no say")
assert(lambs.members == 1, "the member still counts as one who shares, without an opinion")

-- The silent member runs the addon at last: any message of its own gives it its voice back.
hear("Q", "Silent-Realm")
assert(s.standingHeard[silent] == true)
assert(assert(entry("Lambs")).contre == 1, "heard once, its line is its voice")
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS guild standing voice: a member never heard keeps its fights, not its voice, until it speaks for itself")
