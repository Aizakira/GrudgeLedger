-- An enemy player targets you, then casts (0.66.0, owner 03/12): when the alert comes, when it stays
-- silent, and a spell's name the addon may show but never read.
local mock, _, sounds = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
SOUNDKIT.UI_RAID_BOSS_WHISPER_WARNING, SOUNDKIT.RAID_BOSS_EMOTE_WARNING = 7, 8
local now = 1800000000
GetServerTime = function() return now end
GL.Now = function() return now end
GetTime = function() return now end
-- Two players of the other side, on their name plates.
local foes = {
    nameplate1 = { name = "Bastian", surname = "Griseforge", guid = "Player-1-0000000A" },
    nameplate2 = { name = "Oriane", surname = "Noirval", guid = "Player-1-0000000B" },
    nameplate3 = { name = "Ulric", surname = "Vif", guid = "Player-1-0000000C" },
    nameplate4 = { name = "Marek", surname = "Gris", guid = "Player-1-0000000D" },
}
local targeting, casting, channel, attack, dead, combat = {}, {}, {}, true, false, false
local function foe(unit) return foes[unit] end
UnitExists = function(unit) return unit == "player" or foe(unit) ~= nil end
UnitIsPlayer = UnitExists
UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or foe(unit) and foe(unit).guid or nil end
UnitName = function(unit) if unit == "player" then return "Moi", "Même" end local f = foe(unit) if f then return f.name, f.surname end end
UnitFactionGroup = function(unit) return unit == "player" and "Alliance" or foe(unit) and (foe(unit).faction or "Horde") or nil end
UnitLevel = function() return 42 end
UnitClass = function() return "Mage", "MAGE" end
GetGuildInfo = function(unit) if foe(unit) then return "Les Crocs" end end
local mine
UnitIsUnit = function(a, b)
    if a == b then return true end
    local unit = a:match("^(nameplate%d)target$")
    if unit and b == "player" then return targeting[unit] == true end
    return b == "target" and a == mine
end
UnitCanAttack = function(a, b) return attack and foe(a) ~= nil and b == "player" end
UnitIsDeadOrGhost = function(unit) return unit == "player" and dead end
UnitAffectingCombat = function(unit) return unit == "player" and combat end
-- Returned in the game's order: the sixth value says "craft".
UnitCastingInfo = function(unit) local c = casting[unit] if c then return c.name, c.name, 1, 1, 2, c.craft or false end end
UnitChannelInfo = function(unit) local c = channel[unit] if c then return c.name, c.name, 1, 1, 2, false end end
for unit in pairs(foes) do mock.Fire("NAME_PLATE_UNIT_ADDED", unit) end

local frame = assert(GrudgeLedgerThreats)
local function tick(seconds)
    now = now + (seconds or 0)
    frame.scripts.OnUpdate(frame, 1)
    GrudgeLedgerDisplayEvents.scripts.OnUpdate(GrudgeLedgerDisplayEvents, 1)
end
local function alertShown() return GrudgeLedgerNearbyAlert and GrudgeLedgerNearbyAlert:IsShown() end
local function title() return alertShown() and GrudgeLedgerNearbyAlert.title:GetText() or nil end
local function name() return GrudgeLedgerNearbyAlert.name:GetText() end

-- Nobody targets you: nothing.
tick()
assert(not alertShown() and #sounds == 0)
-- One of them does: told once, with their level and class, the guild and the call for help.
targeting.nameplate1 = true
mock.Fire("UNIT_TARGET", "nameplate1")
assert(title() == "Vous prend pour cible" and name() == "Bastian Griseforge", tostring(title()))
assert(#sounds == 1 and sounds[1] == 7, "the sound of a boss that targets you")
local alert = GrudgeLedgerNearbyAlert
assert(alert.guild:GetText() == "<Les Crocs>" and alert.context:GetText() == "Niveau 42 · Mage", tostring(alert.context:GetText()))
assert(alert.look == "Ennemi" and alert.action:GetText() == "Appel à l’aide" and alert.action:IsShown())
assert(not alert.spell:IsShown())
tick()
tick(1)
assert(#sounds == 1, "told once")
-- They cast: the same alert says it, with the spell, and the other sound.
casting.nameplate1 = { name = "Boule de feu" }
mock.Fire("UNIT_SPELLCAST_START", "nameplate1")
assert(#sounds == 1, "not before the game had time to tell a change of target")
tick(0.5)
assert(title() == "Vous cible et lance un sort" and alert.spell:IsShown() and alert.spell:GetText() == "Sort : Boule de feu")
assert(#sounds == 2 and sounds[2] == 8)
mock.Fire("UNIT_SPELLCAST_START", "nameplate1")
tick(0.5)
assert(#sounds == 2, "one cast told per encounter")
-- The call for help is about this player, not about your target.
local called
GL.On("CALL_FOR_HELP", function(identity) called = identity end)
alert.action.scripts.OnClick(alert.action)
assert(called and called.guid == foes.nameplate1.guid, "the alert's own player")

-- They keep targeting you for a long fight: silence. They leave for a while and come back: told again.
for _ = 1, 10 do tick(10) end
assert(#sounds == 2 and not alertShown())
casting.nameplate1, targeting.nameplate1 = nil, nil
tick(40)
targeting.nameplate1 = true
tick()
assert(#sounds == 3 and title() == "Vous prend pour cible")

-- A second player two seconds later at least, so each alert is read; a cast is never lost meanwhile.
targeting.nameplate2 = true
tick()
assert(name() == "Bastian Griseforge" and #sounds == 3)
tick(2)
assert(name() == "Oriane Noirval" and #sounds == 4)
-- A crowd: three players in thirty seconds, no more.
targeting.nameplate3 = true
tick(3)
assert(name() == "Ulric Vif" and #sounds == 5)
targeting.nameplate4 = true
tick(3)
assert(name() == "Ulric Vif" and #sounds == 5, "the fourth is silent")
targeting = {}
tick(60)
assert(not alertShown())

-- A spell's name the addon may not read: it is shown as it is, never compared nor joined.
local secret = setmetatable({}, { __eq = function() error("read") end, __concat = function() error("read") end,
    __tostring = function() return "Éclair de givre" end })
issecretvalue = function(value) return rawequal(value, secret) end
local lineText
getmetatable(alert.spell).__index.SetFormattedText = function(self, text, ...) lineText = text self.text = "?" assert(rawequal((...), secret)) end
targeting.nameplate1, channel.nameplate1 = true, { name = secret }
tick()
assert(not alertShown(), "one alert in a moment, not two")
tick(0.5)
assert(title() == "Vous cible et lance un sort" and lineText == "Sort : %s" and alert.spell:IsShown(), "a channelled spell too")
targeting, channel = {}, {}
tick(60)

-- What never alerts: a craft, a player who cannot attack you, your own side (a duel), a player you
-- fight already, a friend of your book, when you are dead, and the box unticked.
local heard = #sounds
local function silent(why, set, unset)
    set()
    targeting.nameplate1 = true
    tick(1)
    -- A friend of the book may still have their own "nearby" alert.
    for i = heard + 1, #sounds do assert(sounds[i] ~= 7 and sounds[i] ~= 8, why) end
    heard = #sounds
    assert(title() ~= "Vous prend pour cible" and title() ~= "Vous cible et lance un sort", why)
    targeting = {}
    unset()
    tick(60)
end
silent("no PvP flag", function() attack = false end, function() attack = true end)
silent("your side", function() foes.nameplate1.faction = "Alliance" end, function() foes.nameplate1.faction = nil end)
silent("your own target", function() combat, mine = true, "nameplate1" end, function() combat, mine = false, nil end)
silent("you are dead", function() dead = true end, function() dead = false end)
silent("the box unticked", function() GL.SetSetting("targetAlerts", false) end, function() GL.SetSetting("targetAlerts", true) end)
local relation = GL.Relation
silent("a friend", function() GL.Relation = function() return "friend" end end, function() GL.Relation = relation end)
casting.nameplate1 = { name = "Couture", craft = true }
targeting.nameplate1 = true
mock.Fire("UNIT_SPELLCAST_START", "nameplate1")
tick(0.5)
assert(title() == "Vous prend pour cible", "a craft is no spell on you")
targeting, casting = {}, {}
tick(60)

-- A spell for someone else (0.66.1, seen in game). They targeted you, take a monster and cast at once:
-- the cast is told while the game still says they target you.
heard = #sounds
targeting.nameplate1 = true
tick()
assert(title() == "Vous prend pour cible" and #sounds == heard + 1)
casting.nameplate1 = { name = "Boule de feu" }
mock.Fire("UNIT_SPELLCAST_START", "nameplate1")
tick(0.1)
targeting.nameplate1 = nil
mock.Fire("UNIT_TARGET", "nameplate1")
tick(0.5)
assert(title() == "Vous prend pour cible" and #sounds == heard + 1, "their spell is for the monster")
-- They pick you again before that spell ends: still the monster's.
targeting.nameplate1 = true
mock.Fire("UNIT_TARGET", "nameplate1")
tick(0.5)
tick(0.5)
assert(title() == "Vous prend pour cible" and #sounds == heard + 1, "a spell started on a monster stays the monster's")
-- The next one, cast while they target you, is told.
mock.Fire("UNIT_SPELLCAST_START", "nameplate1")
tick(0.5)
assert(title() == "Vous cible et lance un sort" and #sounds == heard + 2, "the next spell is")
targeting, casting = {}, {}
tick(60)
-- Never seen before, casting on a monster, then they pick you: "targets you", without the spell.
heard = #sounds
casting.nameplate2 = { name = "Boule de feu" }
mock.Fire("UNIT_SPELLCAST_START", "nameplate2")
tick(0.5)
targeting.nameplate2 = true
tick(0.1)
assert(title() == "Vous prend pour cible" and not alert.spell:IsShown() and #sounds == heard + 1)
targeting, casting = {}, {}
tick(60)

-- A story on screen gives way, then comes back.
GL.ShowStoryBanner("test:story", "friend", "Compte réglé", "Alma", "note")
targeting.nameplate1 = true
tick()
assert(title() == "Vous prend pour cible")
targeting = {}
tick(7)
tick()
assert(title():find("Compte réglé", 1, true), "the story is told afterwards: " .. tostring(title()))
print("PASS target alert: targeted then casting, once per encounter, a crowd, a hidden spell name, a spell for another, the silences")
