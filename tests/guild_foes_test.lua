-- The guild's killers, known by the whole guild (0.67.0, owner 04/12). B dies to a player A never met:
-- without a card nor a bounty, A receives what B knows (race, class, level, guild, the dated fight), then
-- the gear and the talents as soon as a member holds an Armory sheet, and both ask the companion for it.
local clients, wire, now = {}, {}, 1800000000
local function client(i)
    local env = setmetatable({ _G = false }, { __index = _G })
    env._G = env
    env.loadfile = function(p) return setfenv(assert(loadfile(p)), env) end
    local mock = env.loadfile(TEST_WORK .. "/tests/addon_mock.lua")()
    local c = { env = env, GL = env.GrudgeLedger, m = mock, id = "Player-1-f" .. i, name = "Foes" .. i .. "-Realm" }
    clients[i] = c
    mock.units.player = { guid = c.id, name = "Foes" .. i, surname = "Example", guild = "Guild", realm = "Realm" }
    env.GetServerTime = function() return now end
    env.GetNormalizedRealmName = function() return "Realm" end
    env.GetNumGuildMembers = function() return #clients end
    env.GetGuildRosterInfo = function(index) return unpack({ [1] = clients[index].name, [17] = clients[index].id }, 1, 17) end
    env.C_Map = { GetBestMapForUnit = function() return 1448 end,
        GetPlayerMapPosition = function() return { GetXY = function() return 0.4, 0.6 end } end }
    env.C_ChatInfo.RegisterAddonMessagePrefix = function() end
    env.C_ChatInfo.SendAddonMessage = function(prefix, msg, channel)
        assert(#msg <= 255)
        wire[#wire + 1] = { prefix, msg, channel, c.name }
        return 0
    end
    env.C_Timer = { NewTicker = function(delay, fn) if delay == 0.5 then c.tick = fn end return { Cancel = function() end } end,
        After = function(_, fn) fn() end }
    mock.Fire("PLAYER_LOGIN")
    for _, p in ipairs(clients) do p.m.Fire("GUILD_ROSTER_UPDATE") end
    return c
end
local function flush(seconds)
    for _ = 1, seconds do
        now = now + 1
        for _, p in ipairs(clients) do p.tick() end
        local packets = wire
        wire = {}
        for _, m in ipairs(packets) do
            for _, p in ipairs(clients) do p.m.Fire("CHAT_MSG_ADDON", unpack(m)) end
        end
    end
end
local a, b = client(1), client(2)
for _, p in ipairs({ a, b }) do p.GL.GuildMap.Join() end
flush(120)

-- B meets a player and dies to them.
local killer = "Player-1-0000ABCD"
local foe = b.GL.IdentityFromName("Enkidu", "Warhawk", killer)
foe.race, foe.raceName, foe.class, foe.className, foe.sex, foe.level, foe.faction = "Troll", "Troll", "HUNTER", "Chasseur", 3, 57, "Horde"
foe.guild, foe.guildKnown = "Les Crocs", true
b.GL.RecordPvP(foe, "death", "confirmed", "test", "foe-death")
b.GL.Get(foe).lastSeen = b.GL.Get(foe).lastSeen or now
-- Another player B knows, who killed nobody: nothing about them leaves.
local quiet = b.GL.IdentityFromName("Quiet", "Someone", "Player-1-0000EEEE")
quiet.level, quiet.class = 42, "MAGE"
b.GL.Remember(quiet)
b.GL.RecordSeen(quiet, true)
if not b.GL.GuildMap.Foe(killer) then b.GL.GuildMap.Fight("d", killer, "Enkidu Warhawk") end
flush(120)
assert(a.GL.GuildMap.Foe(killer) and a.GL.GuildMap.Foe(killer).name == "Enkidu Warhawk", "A heard of the killer")
assert(not a.GL.Get("guid:" .. killer), "never met: not in A's journal")
for _ = 1, 4 do
    now = now + 31
    for _, p in ipairs(clients) do p.GL.SharedDossiers.Refresh() end
    flush(40)
end
local stranger = { guid = killer, fullName = "Enkidu Warhawk", name = "Enkidu", surname = "Warhawk" }
local sheet = assert(a.GL.ArmoryProfile(stranger), "A holds a sheet")
assert(sheet.identity.raceID == 8 and sheet.identity.sex == 3 and sheet.identity.classFile == "HUNTER", "race, sex and class")
assert(sheet.identity.guild == "Les Crocs" and sheet.level == 57, "guild and level")
assert(sheet.provenance.identity.by == b.id, "and who says it")
assert(a.GL.MannequinDisplay(stranger, sheet.identity) == 6430, "the poster has a head")
local reports = a.GL.SharedDossiers.SocialReports(killer)
assert(#reports == 1 and reports[1].actor == b.id and reports[1].relation == "enemy", "B's opinion")
local death
for _, e in ipairs(reports[1].events) do death = death or e.kind == "death" end
assert(death, "B's dated death")
assert(not a.GL.Get("guid:" .. killer), "still nothing written in A's own journal")
assert(not a.GL.ArmoryProfile({ guid = quiet.guid }), "a player who killed nobody stays B's business")

-- Both ask the companion; A runs it and, after a reload, holds the Armory's sheet: B receives it.
for _, p in ipairs({ a, b }) do
    assert(p.GL.db.armoryRequests["guid:" .. killer .. "|enkidu warhawk"], "the companion is asked")
end
now = now + 3600
a.env.GrudgeLedgerArmory = { items = { { id = 11, ref = "item:11", name = "Arc long" } }, profiles = { [killer] = {
    updated = now - 60, level = 58, identity = { name = "Enkidu Warhawk", raceID = 8, sex = 3, classFile = "HUNTER" },
    gear = { ranged = 1 }, stats = { STAMINA = { value = 210 } },
    trees = { { id = 1, name = "Précision", points = 31, talents = { { 19434, "Visée", 1 } } } } } } }
for _ = 1, 4 do
    now = now + 301
    for _, p in ipairs(clients) do p.GL.SharedDossiers.Request(killer) end
    flush(90)
end
local known = assert(b.GL.ArmoryProfile(b.GL.Get("guid:" .. killer)))
assert(known.gear.ranged and known.gear.ranged.id == 11 and known.stats.STAMINA.value == 210, "the gear and the statistics")
assert(known.trees[1].points == 31 and known.trees[1].talents[1][2] == "Visée", "the talents")
assert(known.level == 58 and known.provenance.trees.by == a.id)

-- Sharing unticked: the killer is no longer the guild's, nothing is asked nor answered.
b.GL.GuildMap.Enable(false)
assert(not b.GL.GuildMap.Foe(killer))
flush(60)
assert(not a.GL.GuildMap.Foe(killer), "B's fights are forgotten, the killer with them")
for _, c in ipairs(clients) do assert(#c.GL.errors == 0, (c.GL.errors[1] or {}).text) end
print("PASS guild foes: a member's killer known by the guild without a card, Armory gear and talents passed on, others stay private")
