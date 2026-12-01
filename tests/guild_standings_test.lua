-- Guild standings (0.63.0, plan of 28/11): what each member lived with the other guilds, shared.
-- The line of a member is read in its own book, travels, is passed on, replaced and forgotten;
-- the lines add up to one entry a guild, one voice a player.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local DAY = 86400
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, ally, alt, away, gone = mock.units.player.guid, "Player-1-ally", "Player-1-allyalt", "Player-1-away", "Player-1-gone"
local roster = { { "Testeur-Realm", me, true }, { "Ally-Realm", ally, true }, { "Allyalt-Realm", alt, true },
    { "Away-Realm", away, false }, { "Gone-Realm", gone, false } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
local sent = {}
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
local tick
-- Nothing runs on its own: the test reads the book when it says so.
local later = {}
C_Timer = { NewTicker = function(_, fn) tick = fn return { Cancel = function() end } end, After = function(_, fn) later[#later + 1] = fn end }
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
local B, V = GL.Bounties, GL.GuildStandings
local s = B.GuildScope()
assert(V and s and B.Online(ally) and not B.Online(away))
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLBounty1", text, "GUILD", from) end
local function drain(seconds)
    for _ = 1, seconds or 60 do
        now = now + 1
        tick()
    end
end
local function count(pattern)
    local n = 0
    for _, text in ipairs(sent) do if text:find(pattern, 1, true) then n = n + 1 end end
    return n
end
local function near(a, b) return math.abs(a - b) < 0.02 end
local function foe(first, id, guild, faction)
    local identity = GL.IdentityFromName(first, "Test", "Player-9-" .. id)
    identity.guild, identity.realm, identity.faction = guild, "Realm", faction or "Horde"
    return identity
end
-- A line as a member's addon writes it.
local function said(at, guild, f)
    f = f or {}
    return table.concat({ at, "Realm", guild, f.faction or "H", f.deaths or 0, f.kills or 0, f.aggressions or 0, f.suffered or 0,
        f.dealt or 0, f.friends or 0, f.grudges or 0, f.groups or 0, f.vote or "-", f.last or 0, f.mark or "", f.week or 0,
        f.killers or 0, f.provoked or 0, f.packed or 0, f.since or 0, f.map or 0, f.top or "", f.topn or 0 }, ";")
end
local function lineOf(actor, guild)
    for _, p in ipairs(V.Lines()) do
        if p.actor == actor and p.name == guild then return p end
    end
end
local function entry(guild)
    for _, g in ipairs((V.Summary())) do
        if g.name == guild then return g end
    end
end

-- 1. Your line is read in your book: a death a week ago, an aggression six days ago, a victory
-- yesterday against the same guild; a group and a declared opinion for another one.
local start = now
now = start - 7 * DAY - 3600
GL.RecordPvP(foe("Corbeau", "0001", "Les Corbeaux"), "death", "confirmed", "fixture", "d1")
now = start - 6 * DAY
GL.RecordAggression(foe("Corneille", "0002", "Les Corbeaux"), "confirmed", "fixture", "a1")
-- A grudge is what you decided yourself: the aggressor is marked by hand.
GL.SetReaction(foe("Corneille", "0002", "Les Corbeaux"), "enemy")
now = start - 1 * DAY
GL.RecordPvP(foe("Corbeau", "0001", "Les Corbeaux"), "kill", "confirmed", "fixture", "k1")
-- The book keeps a group only with a player it knows, or of a guild you judged: the opinion first.
assert(GL.SetGuildReaction("Les Veilleurs", "friend", nil, "Realm"))
GL.RecordGroup(foe("Veilleur", "0003", "Les Veilleurs", "Alliance"), "g1", "Tanaris")
now = start
-- A fight signed by another character of the account is not this character's.
local record = GL.Get(foe("Corbeau", "0001", "Les Corbeaux"))
table.insert(record.history, { time = now - DAY, kind = "death", confidence = "confirmed", actorGUID = "Player-1-myalt",
    guild = "Les Corbeaux", guildRealm = "Realm", eventId = "alt-death" })
assert(V.Publish() == 2, "two guilds, two lines")
local crows, watch = lineOf(me, "Les Corbeaux"), lineOf(me, "Les Veilleurs")
assert(crows and crows.mine and crows.deaths == 1 and crows.kills == 1 and crows.aggressions == 1 and crows.faction == "H",
    "the fights of thirty days, the alt's death left out")
assert(near(crows.suffered, 0.5 ^ (7 / 21) + 0.4 * 0.5 ^ (6 / 21)), "suffered: " .. crows.suffered)
assert(near(crows.dealt, 0.5 ^ (1 / 21)), "dealt: " .. crows.dealt)
assert(crows.grudges == 1 and crows.friends == 0 and crows.last == start - DAY, "grudges: " .. crows.grudges)
-- What gives the line its character: who killed you most, how many of them, since when.
assert(crows.killers == 1 and crows.top == "Player-9-0001" and crows.topn == 1 and crows.since == start - 7 * DAY - 3600)
assert(crows.provoked == 0 and crows.packed == 0 and crows.map == 0 and crows.week == 0, "a week and an hour ago: not this week's")
assert(watch and watch.groups == 1 and watch.vote == "f" and watch.faction == "A" and watch.deaths == 0)
assert(watch.friends == 0, "a member liked only through your rule on the guild is not counted twice")
assert(crows.player == GL.GuildMap.OwnMark() and #crows.player == 8, "the line carries the player's mark")
-- Your own guild is never judged.
assert(not lineOf(me, "Guild"))

-- 2. The lines leave once, and only what changed is said again.
drain()
assert(count("GS;1;" .. me .. ";") == 2, "two lines sent: " .. count("GS;1;" .. me .. ";"))
sent = {}
assert(V.Publish() == 0, "nothing changed, nothing said")
now = now + 3 * DAY
assert(V.Publish() == 0, "time alone wears the weights the same way everywhere: nothing said")
assert(near(lineOf(me, "Les Corbeaux").dealt, 0.5 ^ (4 / 21)), "the reader wears the weight until now")
GL.RecordPvP(foe("Corbeau", "0001", "Les Corbeaux"), "death", "confirmed", "fixture", "d2")
assert(V.Publish() == 1 and lineOf(me, "Les Corbeaux").deaths == 2, "a new death, one line")
-- The same member killed again weighs less: 1 for the latest, half for the one before.
assert(near(lineOf(me, "Les Corbeaux").suffered, 1 + 0.5 ^ (10 / 21) / 2 + 0.4 * 0.5 ^ (9 / 21)))
drain()
assert(count("GS;1;" .. me .. ";") == 1)
sent = {}
-- A death against a player whose guild nobody saw goes to no guild: it is counted apart.
local errant = GL.IdentityFromName("Errant", "Test", "Player-9-0009")
errant.faction = "Horde"
GL.RecordPvP(errant, "death", "confirmed", "fixture", "d-errant")
assert(V.Publish() == 1)
local _, _, nobody = V.Summary()
assert(nobody.deaths == 1 and not entry("?"), "the death without a guild is counted apart")
drain()
sent = {}

-- 3. A member's line, heard from its author; malformed or out of bounds lines are refused.
local events = 0
for _ in pairs(s.events or {}) do events = events + 1 end
local printed = #mock.messages
hear("GS;1;" .. ally .. ";" .. said(now, "La Meute", { deaths = 1, suffered = 80, last = now - 7 * DAY, mark = "aaaaaaaa" }), "Ally-Realm")
assert(lineOf(ally, "La Meute") and near(lineOf(ally, "La Meute").suffered, 0.8) and lineOf(ally, "La Meute").player == "aaaaaaaa")
for _, bad in ipairs({
    said(now, "Trop", { deaths = 301 }), said(now, "Lourd", { suffered = 30001 }), said(now + 3600, "Futur", { deaths = 1 }),
    said(now - 61 * DAY, "Vieux", { deaths = 1 }), said(now, "Marque", { deaths = 1, mark = "abc" }),
    said(now, "Couleur|cffff0000", { deaths = 1 }), said(now, "Champ", { deaths = 1 }) .. ";1", said(now, "Vote", { vote = "x" }),
    said(now, "Dernier", { deaths = 1, last = now + 10 }),
}) do
    hear("GS;1;" .. ally .. ";" .. bad, "Ally-Realm")
end
local kept = 0
for _ in pairs(s.standings[ally]) do kept = kept + 1 end
assert(kept == 1, "nine bad lines refused: " .. kept)
-- A line in another member's name, sent straight: refused.
hear("GS;1;" .. away .. ";" .. said(now, "La Meute", { deaths = 5 }), "Ally-Realm")
assert(not s.standings[away])
-- It is no bounty event and no word in the chat: an older version sees nothing of it.
local after = 0
for _ in pairs(s.events or {}) do after = after + 1 end
assert(after == events and #mock.messages == printed)

-- 4. Relays: kept for a member of the guild, away or connected; refused for a stranger; the
-- latest said wins.
hear("R;GS;1;" .. away .. ";" .. said(now - DAY, "La Meute", { deaths = 1, suffered = 80, last = now - 8 * DAY }), "Ally-Realm")
hear("R;GS;1;Player-1-stranger;" .. said(now, "La Meute", { deaths = 9 }), "Ally-Realm")
assert(lineOf(away, "La Meute") and not s.standings["Player-1-stranger"])
hear("R;GS;1;" .. away .. ";" .. said(now - 2 * DAY, "La Meute", { deaths = 7 }), "Ally-Realm")
assert(lineOf(away, "La Meute").deaths == 1, "an older line does not replace a newer one")

-- 5. The lines add up, one entry a guild: two members killed once weigh more than twice one.
local pack = entry("La Meute")
assert(pack and pack.touched == 2 and pack.members == 2 and pack.deaths == 2, "two members touched")
local both = 0.8 + 0.8 * 0.5 ^ (1 / 21)
assert(near(pack.threat, both * 1.5), "threat: " .. pack.threat)
assert(pack.faction == "Horde" and pack.hold == 0)
-- One voice a player: the alt of a member carries the same mark. Its fights add up, its ties do not.
hear("GS;1;" .. ally .. ";" .. said(now + 1, "La Meute", { deaths = 1, suffered = 80, friends = 2, vote = "e", mark = "aaaaaaaa" }), "Ally-Realm")
hear("GS;1;" .. alt .. ";" .. said(now + 1, "La Meute", { deaths = 2, suffered = 150, friends = 2, vote = "e", mark = "aaaaaaaa" }), "Allyalt-Realm")
pack = entry("La Meute")
assert(pack.members == 2 and pack.touched == 2 and pack.deaths == 4, "the alt is the same player: " .. pack.members)
assert(pack.friends == 2 and pack.contre == 1 and pack.pour == 0, "ties and opinion counted once a player")
local list, sharing = V.Summary()
assert(sharing == 3 and list[1].name == "La Meute", "three players share; the heaviest threat first")

-- 6. A member who left the guild no longer counts; back in the guild, they count again.
local awayRow = table.remove(roster, 4)
mock.Fire("GUILD_ROSTER_UPDATE")
assert(not lineOf(away, "La Meute") and entry("La Meute").members == 1)
table.insert(roster, 4, awayRow)
mock.Fire("GUILD_ROSTER_UPDATE")
assert(lineOf(away, "La Meute") and entry("La Meute").members == 2)

-- 7. A line that says nothing any more replaces the old one, and an older copy passed on does not
-- bring it back.
hear("GS;1;" .. alt .. ";" .. said(now + 2, "La Meute", { mark = "aaaaaaaa" }), "Allyalt-Realm")
assert(not lineOf(alt, "La Meute"))
hear("R;GS;1;" .. alt .. ";" .. said(now + 1, "La Meute", { deaths = 2, suffered = 150, mark = "aaaaaaaa" }), "Ally-Realm")
assert(not lineOf(alt, "La Meute"), "the empty line holds its place")

-- 8. A member unticks its sharing: its lines leave, and an older relay does not bring them back.
hear("R;GSX", "Allyalt-Realm")
assert(lineOf(ally, "La Meute"), "a withdrawal is never taken from a relay")
hear("GSX", "Ally-Realm")
assert(not s.standings[ally] and s.standingForgot[ally] == now)
hear("R;GS;1;" .. ally .. ";" .. said(now - 10, "La Meute", { deaths = 1, suffered = 80 }), "Allyalt-Realm")
assert(not s.standings[ally], "said before the withdrawal: refused")
hear("GS;1;" .. ally .. ";" .. said(now + 5, "La Meute", { deaths = 1, suffered = 80, mark = "aaaaaaaa" }), "Ally-Realm")
assert(lineOf(ally, "La Meute") and not s.standingForgot[ally], "sharing again")

-- 9. A member arrives: the lines are passed on, yours included, unless another member does it first.
sent = {}
now = now + 60
hear("Q", "Ally-Realm")
drain(120)
assert(count("R;GS;1;" .. me .. ";") == 3 and count("R;GS;1;" .. away .. ";") == 1, "the relay holds every member's lines")
sent = {}
now = now + 60
hear("Q", "Allyalt-Realm")
hear("R;GS;1;" .. away .. ";" .. said(now, "La Meute", { deaths = 1, suffered = 80 }), "Ally-Realm")
drain(120)
assert(count("R;GS;1;") == 0, "another member's relay cancels ours")
-- An older line of yours passed on by someone: you say today's, yourself.
sent = {}
hear("R;GS;1;" .. me .. ";" .. said(now - 30 * DAY, "Les Corbeaux", { deaths = 9 }), "Ally-Realm")
drain(10)
assert(count("GS;1;" .. me .. ";") == 1 and count("R;GS;1;" .. me) == 0 and lineOf(me, "Les Corbeaux").deaths == 2,
    "nobody speaks for you")
-- Audit 01/12: a line in your name dated a minute ahead, not yours. Once that minute has come, you
-- say yours again, dated after it, once however many forgeries arrive: the latest said wins.
sent, later = {}, {}
local forged = said(now + 60, "Les Corbeaux", { deaths = 40, vote = "e" })
hear("R;GS;1;" .. me .. ";" .. forged, "Ally-Realm")
hear("R;GS;1;" .. me .. ";" .. forged, "Ally-Realm")
assert(#later == 1 and count("GS;1;" .. me .. ";") == 0, "one answer, when the forged moment has come")
now = now + 61
later[1]()
drain(5)
local again = lineOf(me, "Les Corbeaux")
assert(count("GS;1;" .. me .. ";") == 1 and again.deaths == 2 and again.at >= now - 6, "your own line, dated after the forgery: " .. count("GS;1;" .. me .. ";") .. " " .. tostring(again.deaths) .. " " .. tostring(again.at - now))
later = {}

-- 10. The boxes. Without the sharing of fights the line keeps the ties and the opinion only.
sent = {}
assert(B.ShareFights(false))
V.Publish()
crows = lineOf(me, "Les Corbeaux")
assert(crows.deaths == 0 and crows.kills == 0 and crows.suffered == 0 and crows.last == 0, "no fight leaves without the box")
-- The killer is no grudge of yours until you say so: the fights already speak for themselves.
assert(crows.grudges == 1 and lineOf(me, "Les Veilleurs").vote == "f", "grudges: " .. crows.grudges)
-- Without either, the guild is asked to forget your lines.
GL.SharedDossiers.ShareSocial(false)
V.Publish()
assert(not s.standings[me])
drain()
assert(count("GSX") == 1, "one withdrawal")
assert(B.ShareFights(true))
GL.SharedDossiers.ShareSocial(true)
assert(V.Publish() == 3 and lineOf(me, "Les Corbeaux").deaths == 2)

-- 11. An unchanged line is said again after thirty days; unsaid for sixty, a line leaves.
drain()
sent = {}
now = now + 31 * DAY
V.Publish()
assert(lineOf(me, "Les Veilleurs") and lineOf(me, "Les Veilleurs").at >= now, "said again after thirty days")
assert(not entry("La Meute") or entry("La Meute").deaths == 0, "counts of thirty days fall once the line is that old")
now = now + 30 * DAY
assert(not lineOf(ally, "La Meute") and not lineOf(away, "La Meute"), "sixty days without a word: the lines leave")

-- 12. The table in the chat.
printed = #mock.messages
V.Publish()
assert(V.Report() >= 1 and #mock.messages > printed)
assert(mock.messages[printed + 1]:find("Avis de guilde", 1, true))
print("PASS guild standings: lines read in the book, shared, relayed, replaced, forgotten and added up")
