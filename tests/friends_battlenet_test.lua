-- Owner's report, 02/12: a friend with the addon never showed. Forever's friends are Battle.net's, the
-- game's older list by character is empty, and names come with or without a realm that the client
-- itself may not be able to name.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
GetNormalizedRealmName = function() return nil end
GetRealmName = function() return nil end
UnitFactionGroup = function() return "Alliance", "Alliance" end
BNET_CLIENT_WOW, WOW_PROJECT_ID = "WoW", 1
C_FriendList = { GetNumFriends = function() return 0 end, GetFriendInfoByIndex = function() end }
local function game(id, name, more)
    local g = { gameAccountID = id, clientProgram = "WoW", isOnline = true, wowProjectID = 18, characterName = name, factionName = "Alliance" }
    for k, v in pairs(more or {}) do g[k] = v end
    return g
end
local offline = { gameAccountID = 0, clientProgram = "App", isOnline = false }
local accounts = {
    { battleTag = "Ami#1001", games = { game(11, "Aubin Clairval") } },
    { battleTag = "Ennemi#1002", games = { game(12, "Krogan Sombrelame", { factionName = "Horde" }) } },
    { battleTag = "Absent#1003", games = {} },
    { battleTag = "Autre#1004", games = { game(14, "Léa", { clientProgram = "Pro" }) } },
}
BNGetNumFriends = function() return #accounts, 3 end
C_BattleNet = {
    GetFriendAccountInfo = function(i) return { battleTag = accounts[i].battleTag, gameAccountInfo = accounts[i].games[1] or offline } end,
    GetFriendNumGameAccounts = function(i) return #accounts[i].games end,
    GetFriendGameAccountInfo = function(i, j) return accounts[i].games[j] end,
}
local sent = {}
C_BattleNet.SendGameData = function(id, prefix, text) sent[#sent + 1] = { way = "bn", to = id, prefix = prefix, text = text } return 0 end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function(prefix, text, chatType, to) sent[#sent + 1] = { way = chatType, to = to, prefix = prefix, text = text } return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
local tick
C_Timer = { NewTicker = function(_, fn) tick = fn return { Cancel = function() end } end, After = function(_, fn) fn() end }
mock.Fire("PLAYER_LOGIN")
local F = GL.Friends
local function drain() for _ = 1, 30 do now = now + 1 if tick then tick() end end end
local function count(way, to, kind)
    local n = 0
    for _, m in ipairs(sent) do
        if m.prefix == "GLAmis1" and m.way == way and m.to == to and m.text:sub(1, #kind) == kind then n = n + 1 end
    end
    return n
end

-- Greeted by both ways; the other faction, the other game and the absent are not.
drain()
assert(count("bn", 11, "H;1;") == 1 and count("WHISPER", "Aubin Clairval", "H;1;") == 1, "a Battle.net friend is greeted by both ways")
for _, m in ipairs(sent) do assert(m.to ~= 12 and m.to ~= 14 and m.to ~= "Krogan Sombrelame" and m.to ~= "Léa", "nobody else") end

-- The answer comes back by whisper, with a realm this client cannot name: the friend is recognised.
mock.Fire("CHAT_MSG_ADDON", "GLAmis1", "R;1;0.64.1", "WHISPER", "Aubin Clairval-CAMWOWEU5Realm2PvP")
assert(F.Stats().refused == 0)
local with, online = F.Count()
assert(with == 1 and online == 1, "the friend with the addon is counted")
sent = {}
GL.Emit("BOUNTY_KILL", "Player-9-foe01")
drain()
assert(count("WHISPER", "Aubin Clairval", "E;1;k;") == 1 and count("bn", 11, "E") == 0, "told once, by the way that answered")

-- Heard by Battle.net: that way is used from then on, and their death is in the journal.
mock.Fire("BN_CHAT_MSG_ADDON", "GLAmis1", "E;1;d;" .. now .. ";Player-9-killer;1429;Vexa Nuit;Elwynn", "WHISPER", 11)
assert(#F.Points() == 1 and F.Points()[1].label == "Aubin Clairval", "a death told by Battle.net is in the journal")
sent = {}
GL.Emit("BOUNTY_KILL", "Player-9-foe02")
drain()
assert(count("bn", 11, "E;1;k;") == 1 and count("WHISPER", "Aubin Clairval", "E") == 0)

-- The other faction and a stranger are not heard.
mock.Fire("BN_CHAT_MSG_ADDON", "GLAmis1", "R;1;0.64.1", "WHISPER", 12)
mock.Fire("CHAT_MSG_ADDON", "GLAmis1", "R;1;0.64.1", "WHISPER", "Parfait Inconnu")
assert(F.Stats().refused == 2 and (F.Count()) == 1)

-- The same friend on another character is the same person; away, they still have the addon.
accounts[1].games = { game(21, "Isabeau Clairval") }
mock.Fire("BN_FRIEND_INFO_CHANGED", 1)
with, online = F.Count()
assert(with == 1 and online == 1, "one person, whichever character")
accounts[1].games = {}
mock.Fire("BN_FRIEND_ACCOUNT_OFFLINE", 1)
with, online = F.Count()
assert(with == 1 and online == 0, "away, still counted")
for key in pairs(GL.db.friends.heard) do assert(not key:find("#", 1, true) and not key:lower():find("ami"), "no BattleTag is saved") end

-- A friend who logs in is greeted, and a call for help goes before the greetings still waiting.
accounts[3].games = { game(31, "Gaspard Rougelune") }
accounts[1].games = { game(11, "Aubin Clairval") }
sent = {}
mock.Fire("BN_FRIEND_ACCOUNT_ONLINE", 3)
GL.Emit("CALL_FOR_HELP", { guid = "Player-9-foe03", fullName = "Vexa Nuit" }, nil, nil, {})
drain()
assert(count("bn", 31, "H;1;") == 1, "a friend who logs in is greeted")
assert(sent[1].text:sub(1, 4) == "A;1;", "a call for help goes first")

-- However the game writes a name, it is one friend.
for _, name in ipairs({ "Aubin Clairval", "aubin clairval", "Aubin-Clairval", "Aubin Clairval-Realm", "Aubin-Clairval-CAMWOWEU4Realm12PvP" }) do
    assert(F.KeyOf(name) == "aubin clairval", name)
end
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS friends battlenet: both lists read, both ways, names without realm, one person, own faction, urgent first")
