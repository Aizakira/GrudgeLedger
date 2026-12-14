-- Audit 13/12, point 10: an error in a reader of guild or friend messages is noted for /gl debug and
-- never reaches the game (an error window at every message). The next message is still read.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, mate = mock.units.player.guid, "Player-1-mate"
local roster = { { "Testeur-Realm", me, true }, { "Mate-Realm", mate, true } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function() return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")

-- A guild card reader that fails, through the bounties' own receiver.
local read = 0
GL.GuildProfiles.Receive = function()
    read = read + 1
    error("broken reader")
end
local errorsBefore = #GL.errors
for _ = 1, 3 do
    local ok, err = pcall(mock.Fire, "CHAT_MSG_ADDON", "GLBounty1", "J;X;anything", "GUILD", "Mate-Realm")
    assert(ok, "a reader's error reached the game: " .. tostring(err))
end
assert(read == 3, "every message is still read after an error: " .. read)
assert(#GL.errors == errorsBefore + 3, "each error is noted for the session: " .. #GL.errors)
assert(GL.errors[#GL.errors].text:find("broken reader", 1, true), GL.errors[#GL.errors].text)
local log = GL.db.errorLog
assert(type(log) == "table" and log[#log].count == 3, "the saved log counts the same error once, three times")

-- A friend reader that fails.
GL.Transport.OnWhisper(function() error("broken friend reader") end)
local ok, err = pcall(mock.Fire, "CHAT_MSG_ADDON", "GLAmis1", "H;1", "WHISPER", "Bob")
assert(ok, "a friend reader's error reached the game: " .. tostring(err))
assert(GL.errors[#GL.errors].text:find("broken friend reader", 1, true), GL.errors[#GL.errors].text)
print("PASS receive errors: a broken reader is noted for /gl debug, never raised at every message")
