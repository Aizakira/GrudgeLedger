-- The developers' census (GrudgeLedgerDev/Census.lua): players seen in game, kept for the survey of the
-- public sheets. Invented players only.
local file = assert(io.open(TEST_WORK .. "/GrudgeLedgerDev/Census.lua", "r"))
local source = file:read("*a")
file:close()

local secret = {}
local env = setmetatable({}, { __index = _G })
local handler, registered = nil, {}
local units = {
    nameplate1 = { name = "Alpha", surname = "Lune", guid = "Player-1-0000000A", guild = "Les Essais" },
    nameplate2 = { name = "Beta", guid = "Player-1-0000000B" },
    nameplate3 = { name = "Garde", guid = "Creature-0-1-2-3-4", npc = true },
    nameplate4 = { name = secret, guid = "Player-1-0000000C" },
    target = { name = "Alpha", surname = "Lune", guid = "Player-1-0000000A" },
}
local function clean(value, kind)
    if value == secret then return nil end
    if kind and type(value) ~= kind then return nil end
    return value
end
local region = "eu"
env.GrudgeLedger = {
    Clean = clean,
    Safe = function(fn, ...) if type(fn) == "function" then return fn(...) end end,
    ArmoryRegion = function() return region end,
    IdentityFromName = function(name, _, guid)
        if not name or not guid then return nil end
        return { fullName = (name:gsub("%-.*$", "")) }
    end,
}
env.UNKNOWNOBJECT = "Inconnu"
env.UnitIsPlayer = function(unit) return units[unit] ~= nil and not units[unit].npc end
env.UnitGUID = function(unit) return units[unit] and units[unit].guid end
env.UnitName = function(unit) local u = units[unit] return u and u.name, u and u.surname end
env.GetGuildInfo = function(unit) return units[unit] and units[unit].guild end
env.IsInRaid = function() return false end
local who = { { fullName = "Zeta Brume", fullGuildName = "Autre Guilde" }, { fullName = "Eta", fullGuildName = "" } }
env.C_FriendList = { GetNumWhoResults = function() return #who end, GetWhoInfo = function(i) return who[i] end }
env.CreateFrame = function()
    return { SetScript = function(_, _, fn) handler = fn end, RegisterEvent = function(_, event) registered[event] = true end }
end
setfenv(assert(loadstring(source, "Census.lua")), env)()
local GL = env.GrudgeLedger
assert(registered.NAME_PLATE_UNIT_ADDED and registered.WHO_LIST_UPDATE and registered.CHAT_MSG_CHANNEL, "listens to what the game shows")
assert(env.GrudgeLedgerDevCensus == nil, "nothing is written before a player is seen")

for i = 1, 4 do handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
local book = env.GrudgeLedgerDevCensus.eu
assert(book.players["0000000A"] == "Alpha Lune\tLes Essais", "name, surname and guild")
assert(book.players["0000000B"] == "Beta", "a player without guild")
local n = 0
for _ in pairs(book.players) do n = n + 1 end
assert(n == 2, "neither a creature nor a hidden name")

-- The guild was not loaded this time: the one already known stays.
handler(nil, "PLAYER_TARGET_CHANGED")
assert(book.players["0000000A"] == "Alpha Lune\tLes Essais", "a known guild is kept")
units.target.guild = "Nouvelle Guilde"
handler(nil, "PLAYER_TARGET_CHANGED")
assert(book.players["0000000A"] == "Alpha Lune\tNouvelle Guilde", "a new guild replaces the old one")

-- The chat: the twelfth value is the speaker's number.
handler(nil, "CHAT_MSG_CHANNEL", "bonjour", "Gamma Pluie", "", "2. Commerce", "", "", 0, 2, "Commerce", 0, 77, "Player-1-0000000D")
assert(book.players["0000000D"] == "Gamma Pluie", "a speaker in the chat")
handler(nil, "CHAT_MSG_SAY", "salut", "Beta", "", "", "", "", 0, 0, "", 0, 78, secret)
assert(book.players["0000000B"] == "Beta", "a hidden number is left alone")

handler(nil, "WHO_LIST_UPDATE")
assert(book.names["zeta brume"] == "Autre Guilde" and book.names.eta == "", "what /who gives, without numbers")
local players, names, guilds = GL.CensusInfo()
assert(players == 3 and names == 2 and guilds == 2, ("%s %s %s"):format(players, names, guilds))

-- One book per region.
assert(env.GrudgeLedgerDevCensus.format == 1 and env.GrudgeLedgerDevCensus.us == nil)
print("PASS census: players seen on screen, in the chat and by /who, per region, guilds kept")
