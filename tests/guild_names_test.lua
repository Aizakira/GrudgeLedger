-- 0.64.2 (owner, 02/12: look for other bugs like the friends' one). Forever writes the same character
-- several ways: the guild list, the sender of a message, the sender of a mail and the chat's links do
-- not agree on the separator, nor on the realm. The guild's messages, the payments by mail and the menus
-- must know the player behind each of them, and two namesakes must never be taken for one another.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "CAMWOWEU5Realm2PvP"
local ownRealm
GetNormalizedRealmName = function() return ownRealm end
GetRealmName = function() return ownRealm end

-- One key, one split, whatever the writing.
for _, writing in ipairs({ "Aqua Water", "Aqua-Water", "aqua water", "Aqua Water-CAMWOWEU5Realm2PvP", "Aqua-Water-CAMWOWEU5Realm2PvP",
    "Aqua Water-Autre Royaume" }) do
    assert(GL.NameKey(writing) == "aqua water", "key of " .. writing .. ": " .. tostring(GL.NameKey(writing)))
    local first, last = GL.SplitName(writing)
    assert(first:lower() == "aqua" and last and last:lower() == "water", "split of " .. writing)
end
assert(GL.NameKey("Bob-CAMWOWEU4Realm12PvE") == "bob", "a single name keeps no realm")
assert(GL.NameKey("") == nil and GL.NameKey(nil) == nil and GL.NameKey("   ") == nil)

local me, mate = mock.units.player.guid, "Player-1-mate"
local roster = { { "Testeur", me, true }, { "", mate, true } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function() return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }
mock.Fire("PLAYER_LOGIN")
local B, n = GL.Bounties, 0
local function heard(listed, sender)
    roster[2][1] = listed
    mock.Fire("GUILD_ROSTER_UPDATE")
    -- A minute between messages: a member's allowance is not what is tested here.
    n, now = n + 1, now + 61
    local id = now * 1000 + n
    mock.Fire("CHAT_MSG_ADDON", "GLBounty1",
        table.concat({ "O", mate, id, now, ("Player-1-t%05d"):format(n), 10000, "Cible " .. n }, ";"), "GUILD", sender)
    for _, raw in pairs(B.GuildScope().events) do
        if raw:find(";" .. id .. ";", 1, true) then return true end
    end
    return false
end
local writings = { "Aqua Water", "Aqua-Water", "Aqua Water-CAMWOWEU5Realm2PvP", "Aqua-Water-CAMWOWEU5Realm2PvP" }
for _, realm in ipairs({ false, "CAMWOWEU5Realm2PvP", "Realm2PvP" }) do
    ownRealm = realm or nil
    for _, listed in ipairs(writings) do
        for _, sender in ipairs(writings) do
            assert(heard(listed, sender), ("guild message lost: listed %s, sent by %s, own realm %s"):format(listed, sender, tostring(realm)))
        end
    end
end
assert(not heard("Aqua Water", "Autre Joueur"), "someone who is not in the list is not heard")

-- Two members with the same two names, on two realms: only the exact writing speaks for each.
roster[3] = { "Aqua Water-CAMWOWEU5Realm3PvP", "Player-1-namesake", true }
assert(heard("Aqua Water-CAMWOWEU5Realm2PvP", "Aqua Water-CAMWOWEU5Realm2PvP"))
assert(not heard("Aqua Water-CAMWOWEU5Realm2PvP", "Aqua-Water"), "namesakes are never guessed")
print("PASS guild names: messages heard whatever the game's writing of a member's name, namesakes kept apart")
