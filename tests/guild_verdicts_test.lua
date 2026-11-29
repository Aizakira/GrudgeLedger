-- The guild's opinion of the other guilds (0.63.0; plan and review of 28/11), on the owner's own
-- cases: nobody decrees, the fights come first, one voice alone names no ally and no enemy, new
-- members move the opinion, time wears it, and a large guild is not at war with everyone it meets.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local DAY = 86400
local now = 1800000000
GetServerTime = function() return now end
UnitFactionGroup = function() return "Alliance" end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me = mock.units.player.guid
local roster = { { "Testeur-Realm", me, true } }
for i = 1, 20 do roster[#roster + 1] = { ("Membre%02d-Realm"):format(i), ("Player-1-m%02d"):format(i), true } end
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function() return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
local V = GL.GuildStandings
local stamp = 0
-- Member i says its line on a guild. Each word is later than the one before.
local function tell(i, guild, f)
    f = f or {}
    stamp = stamp + 1
    -- Forty-five messages in ten seconds at most are heard from one member.
    now = now + 1
    local text = table.concat({ now, "Realm", guild, f.faction or "H", f.deaths or 0, f.kills or 0, f.aggressions or 0, f.suffered or 0,
        f.dealt or 0, f.friends or 0, f.grudges or 0, f.groups or 0, f.vote or "-", f.last or 0, "", f.week or 0,
        f.killers or 0, f.provoked or 0, f.packed or 0, f.since or 0, f.map or 0, f.top or "", f.topn or 0 }, ";")
    mock.Fire("CHAT_MSG_ADDON", "GLBounty1", "GS;1;" .. roster[i + 1][2] .. ";" .. text, "GUILD", roster[i + 1][1])
end
local function guild(name)
    for _, g in ipairs((V.Guilds())) do
        if g.name == name then return g end
    end
end
local function state(name) return guild(name).verdict.state end
local function tagged(name, tag)
    for _, key in ipairs(guild(name).verdict.tags) do
        if key == tag then return true end
    end
    return false
end
local function sharing() return (select(2, V.Guilds())) end
local killed = { deaths = 1, suffered = 80, week = 1, killers = 1 }

-- 1. Two members killed once this week: hostile, and the reason says so.
tell(1, "La Meute", killed)
assert(state("La Meute") == "disliked", "one member killed once: ill seen, not hostile yet")
tell(2, "La Meute", killed)
assert(sharing() == 2 and state("La Meute") == "hostile", state("La Meute"))
local reason = V.Reason(guild("La Meute"), guild("La Meute").verdict)
assert(reason == "2 morts en 30 jours, dont 2 cette semaine, 2 membres touchés.", reason)
-- Nobody decrees: a member who declares them friends moves a voice, not the state.
tell(3, "La Meute", { vote = "f" })
assert(state("La Meute") == "hostile" and guild("La Meute").pour == 1, "the fights come first")

-- 2. Every member who has a word for them likes them: an ally, on its own.
for i = 1, 3 do tell(i, "Les Bergers", { faction = "A", friends = 1 }) end
assert(state("Les Bergers") == "allied", state("Les Bergers"))
reason = V.Reason(guild("Les Bergers"), guild("Les Bergers").verdict)
assert(reason == "3 membres l’apprécient, 3 amis parmi eux, aucun accrochage.", reason)
-- One voice alone names no ally and no enemy.
tell(1, "Solo", { faction = "A", vote = "f" })
tell(1, "Bouc", { vote = "e" })
assert(state("Solo") == "liked" and state("Bouc") == "disliked", state("Solo") .. " " .. state("Bouc"))

-- 3. New members arrive with their grudges: the opinion turns.
tell(1, "Girouette", { friends = 1 })
assert(state("Girouette") == "liked")
for i = 4, 6 do tell(i, "Girouette", { vote = "e" }) end
assert(state("Girouette") == "hostile" and guild("Girouette").contre == 3, state("Girouette"))
-- As many for as against: shared.
tell(1, "Mitigée", { vote = "f" })
tell(2, "Mitigée", { vote = "f" })
tell(3, "Mitigée", { vote = "e" })
tell(4, "Mitigée", { vote = "w" })
assert(state("Mitigée") == "split")
assert(V.Reason(guild("Mitigée"), guild("Mitigée").verdict) == "2 membres l’apprécient, 2 membres lui en veulent.")

-- 4. One member alone cannot start a war, whatever its line says.
tell(7, "Fantôme", { deaths = 300, suffered = 30000, week = 300 })
assert(sharing() == 7 and guild("Fantôme").suffered == 6 and state("Fantôme") == "hostile", "one voice weighs six at most")
-- Four members killed twice each: war.
for i = 1, 4 do tell(i, "Le Fléau", { deaths = 2, suffered = 150, week = 2, killers = 2, packed = 1, top = "Player-9-chef", topn = i <= 2 and 2 or 0 }) end
assert(state("Le Fléau") == "war", state("Le Fléau"))
-- The labels that give a guild its character.
assert(tagged("Le Fléau", "heating") and tagged("Le Fléau", "pack") and tagged("Le Fléau", "hunter"))
assert(guild("Le Fléau").hunter == "Player-9-chef" and guild("Le Fléau").hunterDeaths == 4)
tell(1, "Gibier", { deaths = 1, suffered = 50, kills = 5, dealt = 400 })
tell(2, "Gibier", { kills = 5, dealt = 400 })
assert(tagged("Gibier", "prey") and guild("Gibier").hold > 0.75)
tell(1, "Revanchards", { deaths = 3, suffered = 150, provoked = 2 })
assert(tagged("Revanchards", "answering"))
tell(1, "Aboyeurs", { aggressions = 5, suffered = 60, kills = 3, dealt = 200 })
assert(tagged("Aboyeurs", "barkers"))
tell(1, "Voisins", { faction = "A", groups = 3 })
assert(tagged("Voisins", "neighbours") and state("Voisins") == "liked", "three groups: a voice for them")
tell(1, "Arrivants", { deaths = 1, suffered = 100, since = now - 2 * DAY })
assert(tagged("Arrivants", "newcomer") and not tagged("La Meute", "newcomer"))
tell(1, "Anciens", { suffered = 150, last = now - 25 * DAY, since = now - 80 * DAY })
tell(2, "Anciens", { suffered = 150, last = now - 30 * DAY })
assert(state("Anciens") == "hostile" and tagged("Anciens", "cold"))
assert(V.Reason(guild("Anciens"), guild("Anciens").verdict) == "plus rien depuis 25 jours.")

-- 5. A large guild is not hostile to everyone it meets: the same two deaths, twenty players sharing.
for i = 8, 20 do tell(i, "Bruit", { faction = "A", groups = 1 }) end
assert(sharing() == 20 and V.Scale(20) > 2.2)
assert(state("La Meute") == "split", "two deaths among twenty, and one member likes them: " .. state("La Meute"))
assert(state("Le Fléau") == "war" or state("Le Fléau") == "hostile")
-- An ally needs a tenth of the players: three of twenty still do.
assert(state("Les Bergers") == "allied")

-- 6. The verdict alone, on the thresholds. Alone, a player's book names no war and no ally.
local function entry(f)
    local g = { threat = 0, touched = 0, pour = 0, contre = 0, deaths = 0, kills = 0, aggressions = 0, week = 0, provoked = 0, packed = 0,
        suffered = 0, dealt = 0, groups = 0, since = 0, last = 0 }
    for key, value in pairs(f) do g[key] = value end
    return g
end
assert(V.Verdict(entry({ threat = 20, touched = 3, deaths = 9 }), 1).state == "hostile")
assert(V.Verdict(entry({ threat = 20, touched = 3, deaths = 9 }), 2).state == "war")
assert(V.Verdict(entry({ threat = 20, touched = 1, deaths = 9 }), 2).state == "hostile", "war needs two members touched")
assert(V.Verdict(entry({ pour = 1 }), 1).state == "liked" and V.Verdict(entry({ pour = 2 }), 2).state == "allied")
assert(V.Verdict(entry({ pour = 4, contre = 2 }), 6).state == "split")
assert(V.Verdict(entry({ pour = 8, contre = 2 }), 12).state == "allied", "a few against do not undo an ally")
assert(V.Verdict(entry({ pour = 8, contre = 2, aggressions = 1 }), 12).state == "liked", "an ally hurt nobody this month")
assert(V.Verdict(entry({}), 5).state == "quiet")
assert(V.Reason(entry({}), { state = "quiet" }) == "Rien de marquant ces derniers temps.")
-- Fifty players: sixteen killed once each is war, three is not.
assert(V.Verdict(entry({ threat = 12.8 * 3, touched = 16, deaths = 16 }), 50).state == "war")
assert(V.Verdict(entry({ threat = 2.4 * 2, touched = 3, deaths = 3 }), 50).state == "disliked")

-- 7. Time wears the opinion on its own: six weeks without a fact, the war is over.
now = now + 42 * DAY
assert(state("Le Fléau") ~= "war" and state("Le Fléau") ~= "hostile", state("Le Fléau"))
assert(guild("Le Fléau").deaths == 0, "the counts of thirty days are gone")

-- 8. The table in the chat names the state and the reason.
local printed = #mock.messages
V.Report(3)
local found = false
for i = printed + 1, #mock.messages do
    if mock.messages[i]:find("Mal vue", 1, true) or mock.messages[i]:find("Hostile", 1, true) then found = true end
end
assert(found, "the report names a state")
print("PASS guild verdicts: fights first, one voice a player, scaled to the guild, worn by time, explained")
