-- Run by public_sheets_test.py, which packs the invented players this file reads back.
local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
local now = TEST_NOW
GetServerTime = function() return now end
assert(loadfile(TEST_ROOT .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(TEST_ROOT .. "/UITheme.lua"))()
assert(loadfile(TEST_ROOT .. "/UI.lua"))()
for _, n in ipairs({ "Tags", "Transport", "Bounties", "DossierEquipment", "DossierTalentData", "DossierTalents", "DossierInspect",
    "PublicSheets", "SharedDossiers", "CharacterHistory", "DossierPanels", "PlayerDossier" }) do
    assert(loadfile(TEST_ROOT .. "/" .. n .. ".lua"))("GrudgeLedger")
end
local GL = GrudgeLedger
GL.Now = function() return now end
GL.InitDB()
local region, asked = 3, nil
GetCurrentRegion = function() return region end
local loaded = {}
C_AddOns = C_AddOns or {}
C_AddOns.LoadAddOn = function(name)
    asked = name
    if name ~= "GrudgeLedgerData_EU" then return false, "MISSING" end
    assert(loadfile(TEST_DATA))()
    return true
end
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", ROGUE = "Voleur", WARRIOR = "Guerrier" }
C_CreatureInfo = { GetRaceInfo = function(id) return id == 1 and { raceName = "Humain", clientFileString = "Human" } or nil end }
local cached = false
C_Item = C_Item or {}
C_Item.GetItemIconByID = function(id) return id + 5 end
C_Item.GetItemInfo = function(ref) if cached then return "Objet " .. ref:match("%d+"), "|Hitem:1|h", 4 end end
local function guid(id) return ("Player-6001-%08X"):format(id) end
local mage = { guid = guid(320517) }

-- Without the folder of this region, nothing changes.
region = 1
GL.LoadPublicSheets()
assert(asked == "GrudgeLedgerData_US" and GL.PublicSheetsInfo() == nil and GL.ArmoryProfile(mage) == nil)
region = 3
GL.LoadPublicSheets()
assert(asked == "GrudgeLedgerData_EU" and GL.PublicSheetsInfo() == 2502, tostring(GL.PublicSheetsInfo()))

-- A whole sheet comes back as the Armory pages read it.
local p = assert(GL.ArmoryProfile(mage))
assert(p.level == 60 and p.honorableKills == 3623 and p.pvpRank == 9 and p.updated <= now - 2 * 86400 and p.updated > now - 2 * 86400 - 3600)
local who = p.identity
assert(who.classFile == "MAGE" and who.class == "Mage" and who.race == "Humain" and who.raceID == 1 and who.sex == 3)
assert(who.faction == "Alliance" and who.guild == "Les Corbeaux d’Été", tostring(who.guild))
for name, value in pairs({ HEALTH = 3535, MANA = 5838, ARMOR = 929, BONUSARMOR = 40, ATTACKPOWER = 20, SPELLPOWER = 311, ATTACKDPS = 30.1,
    STRENGTH = 30, AGILITY = 35, INTELLECT = 327, STAMINA = 163, SPIRIT = 178, CRITICALSTRIKE = 8.68, DODGE = 5 }) do
    assert(math.abs((p.stats[name] or -1) - value) < 0.011, name .. " " .. tostring(p.stats[name]))
end
assert(p.stats.ENERGY == nil and p.stats.PARRY == nil)
-- The fields of a game link by their place: 1 item, 2 enchantment, 12 context, 13 number of bonuses, then them.
local function fields(ref)
    local list = {}
    for value in (ref:sub(6) .. ":"):gmatch("([^:]*):") do list[#list + 1] = value end
    return list
end
local head, wrist = fields(p.gear.head.ref), fields(p.gear.wrist.ref)
assert(p.gear.head.id == 226935 and head[1] == "226935" and head[2] == "2544" and head[12] == "11" and #head == 12, p.gear.head.ref)
assert(wrist[2] == "" and wrist[12] == "1" and wrist[13] == "2" and wrist[14] == "12975" and wrist[15] == "13899" and #wrist == 15, p.gear.wrist.ref)
assert(p.gear.neck.ref == "item:22403")
assert(p.gear.head.look == "item:134110" and p.gear.weapon.look == "item:19019" and p.gear.neck.look == nil)
assert(p.gear.leftfinger.id == 17045 and p.gear.rightfinger == nil and p.gear.weapon.ref == "item:276632:8217")
assert(p.gear.head.icon == 226940 and p.gear.head.name == nil and p.gear.head.quality == nil)
cached = true
assert(p.gear.head.name == "Objet 226935" and p.gear.head.quality.type == "EPIC")
assert(#p.trees == 3 and p.trees[1].points == 8 and p.trees[3].points == 1 and p.trees[1].talents[1][3] == 5 and p.trees[1].talents[2][3] == 3)
assert(GL.ArmoryProfile(mage) == p, "read once")

-- Every player of every block, and none who is not there.
for i = 0, 2499 do
    local one = assert(GL.PublicSheet({ guid = guid(1000000 + 7 * i) }), i)
    assert(one.stats.HEALTH == i and one.stats.ENERGY == 100 and one.gear.chest.id == 1000 + i and one.identity.guild == "Guilde " .. i % 40, i)
    assert(one.trees == nil and one.identity.classFile == "ROGUE")
    assert(not GL.PublicSheet({ guid = guid(1000001 + 7 * i) }))
end
for _, id in ipairs({ 0, 1, 5, 6, 7, 320516, 181292038, 181292040, 4294967295 }) do assert(not GL.PublicSheet({ guid = guid(id) }), id) end
local last = assert(GL.PublicSheet({ guid = guid(181292039) }))
assert(last.identity.raceID == 95 and last.identity.faction == "Horde" and last.identity.guild == nil and last.level == 12)
assert(last.stats.HEALTH == 91 ^ 3 - 2 and not next(last.gear))

-- The class the game says decides; a malformed or foreign identity finds nothing.
assert(not GL.PublicSheet({ guid = mage.guid, class = "PRIEST" }) and GL.PublicSheet({ guid = mage.guid, class = "MAGE" }))
assert(not GL.PublicSheet({}) and not GL.PublicSheet({ guid = "Creature-0-1-2-3-4" }) and not GL.PublicSheet({ guid = "Player-1-XYZ" }))

-- Never saved, never sent: only the reader's own snapshots leave this client or enter the history.
local id = GL.IdentityFromName("Alma", "Vive", mage.guid)
local record = assert(GL.RecordPvP(id, "kill", "confirmed", "fixture", "once", { opponentLevel = 60, playerLevel = 60 }))
assert(record.class == nil or record.class == "MAGE", tostring(record.class))
p = GL.PublicSheet(mage)
assert(GL.ArmoryProfile(record, true) == p and record.armorySnapshot == nil)
assert(GL.ArmoryProfile(record, false, "own") == nil and GL.ArmoryProfile(record, false, "shared") == nil)
assert(GL.ArmoryItem(record, "head").id == 226935 and GL.ArmoryItem(record, "head", "shared") == nil)

-- With a snapshot of one's own: the newer one wins, the older fills what is missing.
local own = { level = 58, updated = (now - 86400) * 1000, gear = { head = { id = 1, ref = "item:1" } }, identity = { name = "Alma Vive", race = "Humaine" },
    stats = {}, reputations = { { name = "Forge" } } }
record.armorySnapshot = own
local both = GL.ArmoryProfile(record)
assert(both.level == 58 and both.gear.head.id == 1 and both.stats.HEALTH == 3535 and both.statsAt == p.updated and both.trees == p.trees)
assert(own.statsAt == nil and not next(own.stats), "the saved snapshot is left alone")
own.updated = (now - 10 * 86400) * 1000
both = GL.ArmoryProfile(record)
assert(both.level == 60 and both.gear == p.gear and both.updated == p.updated and both.identity.name == "Alma Vive" and both.identity.race == "Humain")
assert(both.reputations[1].name == "Forge" and both.reputationsAt == own.updated)
assert(GL.ArmoryProfile(record, false, "own") == own)
record.armorySnapshot = nil

-- The dossier: gear, its names when the client has them, talents, and Blizzard named as the source.
cached = false
assert(GL.OpenPlayerDossier(mage.guid))
local f = GrudgeLedgerPlayerDossier
local function text(frame, wanted, seen)
    seen = seen or {}
    if seen[frame] then return false end
    seen[frame] = true
    for _, key in ipairs({ "text" }) do if type(frame[key]) == "string" and frame[key]:find(wanted, 1, true) then return true end end
    for _, value in pairs(frame) do if type(value) == "table" and text(value, wanted, seen) then return true end end
    return false
end
assert(text(f, "3535") or text(f, "3 535"), "health in the key figures")
f.tabs.gear.scripts.OnClick(f.tabs.gear)
assert(text(f, "Armurerie Blizzard, relevé du "), "the source is named")
local view
for _, frame in pairs(f.equipment) do if type(frame) == "table" and rawget(frame, "buttons") then view = frame end end
view = view or f.equipment
local first = view.buttons[1]
assert(first.item.id == 226935 and first.title:GetText() == "—", tostring(first.title:GetText()))
cached = true
view.scripts.OnEvent(view, "ITEM_DATA_LOAD_RESULT", 226935, true)
assert(first.title:GetText() == "Objet 226935" and view.buttons[2].title:GetText() == "—", "a name arrives with its item")
f.tabs.talents.scripts.OnClick(f.tabs.talents)
assert(text(f, "8 pts"), "the first tree")

-- The developers' count, on this book.
assert(loadfile(TEST_WORK .. "/GrudgeLedgerDev/DevTools.lua"))("GrudgeLedgerDev")
local printed = {}
GL.Print = function(line) printed[#printed + 1] = line end
record.faction = UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde"
GL.DevCommands.armurerie()
assert(printed[1]:find("2502 fiches", 1, true) and printed[2]:find("combattus : 1, dont 1 avec", 1, true), printed[2])
assert(printed[3] == nil, "nothing to explain when every enemy has a sheet")
-- An enemy whose sheet says another class: told apart from one absent from the sheets.
local class = record.class
record.class = GL.PublicSheet(record).identity.classFile == "MAGE" and "ROGUE" or "MAGE"
printed = {}
GL.DevCommands.armurerie()
assert(printed[3] and printed[3]:find("0 absents", 1, true) and printed[3]:find("1 d’une autre classe", 1, true), tostring(printed[3]))
record.class = class

-- Ten days after the packing, the player is told to update the addon, once a day.
local made = select(2, GL.PublicSheetsInfo())
printed, now = {}, made + 11 * 86400
GL.LoadPublicSheets()
assert(printed[1] and printed[1]:find("ont 11 jours", 1, true) and printed[1]:find("CurseForge", 1, true), tostring(printed[1]))
GL.LoadPublicSheets()
assert(#printed == 1 and GL.PublicSheetsInfo() == 2502, "once a day, and the sheets are still there")

-- Thirty days: the sheet goes, then the whole folder is dropped at login.
now = p.updated + 30 * 86400 + 1
assert(not GL.PublicSheet(mage) and GL.PublicSheet({ guid = guid(1000000) }))
now = now + 40 * 86400
GL.LoadPublicSheets()
assert(GL.PublicSheetsInfo() == nil and GrudgeLedgerPublicData == nil and not GL.PublicSheet({ guid = guid(1000000) }))
assert(printed[2] and printed[2]:find("plus de 30 jours", 1, true), "why the sheets are gone")
print("PASS public sheets: packed, found, read, never saved nor sent, gone after thirty days")
