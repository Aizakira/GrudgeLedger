-- Friends (0.64.0, owner 01/12): news between the players of your friend list who run the addon.
-- Greeting, who has the addon, a stranger refused, your fights told to those who answered, theirs
-- in the Journal des amis and in the chat, a friend's killer, a call for help, the limits, the box
-- unticked, and the "no player named" line hidden for a friend who just logged off.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local now = 1800000000
GetServerTime = function() return now end
GetNormalizedRealmName = function() return "Realm" end
local list = {
    { name = "Bob", connected = true, guid = "Player-1-bob" },
    { name = "Lea", connected = true, guid = "Player-1-lea" },
    { name = "Max-Other", connected = false, guid = "Player-2-max" },
}
C_FriendList = {
    GetNumFriends = function() return #list end,
    GetFriendInfoByIndex = function(i) return list[i] end,
}
local sent = {}
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function(prefix, text, chatType, target)
    sent[#sent + 1] = { prefix = prefix, text = text, chatType = chatType, target = target }
    return 0
end
C_ChatInfo.InChatMessagingLockdown = function() return false end
local tick
C_Timer = { NewTicker = function(_, fn) tick = fn return { Cancel = function() end } end, After = function(_, fn) fn() end }
local filter
ChatFrame_AddMessageEventFilter = function(event, fn) if event == "CHAT_MSG_SYSTEM" then filter = fn end end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
mock.Fire("PLAYER_LOGIN")
local F = assert(GL.Friends)
local function drain() for _ = 1, 30 do now = now + 1 if tick then tick() end end end
local function whispersTo(name, kind)
    local n = 0
    for _, m in ipairs(sent) do
        if m.prefix == "GLAmis1" and m.chatType == "WHISPER" and m.target == name and (not kind or m.text:sub(1, #kind) == kind) then n = n + 1 end
    end
    return n
end
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLAmis1", text, "WHISPER", from) end
local function printed(pattern)
    for _, message in ipairs(mock.messages) do if message:find(pattern, 1, true) then return true end end
end

-- At login every connected friend is greeted, the offline one is not, nothing goes to the guild.
drain()
assert(whispersTo("Bob", "H;1;") == 1 and whispersTo("Lea", "H;1;") == 1 and whispersTo("Max-Other") == 0)
for _, m in ipairs(sent) do assert(m.prefix ~= "GLAmis1" or m.chatType == "WHISPER", "friends' news only by whisper") end
assert(select(1, F.Count()) == 0, "nobody answered yet")

-- Bob answers: he has the addon. Lea never does.
hear("R;1;0.64.0", "Bob-Realm")
local with, online = F.Count()
assert(with == 1 and online == 1, "one friend with the addon, online")

-- A stranger is not heard, whatever they say.
hear("E;1;d;" .. now .. ";Player-9-foe;1429;Foe Example;Elwynn", "Eve")
assert(#F.Points() == 0 and F.Stats().refused == 1, "a stranger is refused")

-- Your victory goes to Bob, who has the addon, not to Lea.
sent = {}
GL.Emit("BOUNTY_KILL", "Player-9-foe01")
drain()
assert(whispersTo("Bob", "E;1;k;") == 1 and whispersTo("Lea") == 0, "your fight to the friends who have the addon")

-- Bob dies: his journal line, a line in the chat, and his killer known.
hear("E;1;d;" .. (now - 5) .. ";Player-9-killer;1429;Killer Example;Elwynn", "Bob")
local points = F.Points()
assert(#points == 1 and points[1].kind == "death" and points[1].label == "Bob" and points[1].friend, "the friend's death is in the journal")
assert(printed("Bob a été tué par Killer Example"), "and in the chat")
local killer = assert(F.Killer("Player-9-killer"))
assert(killer.label == "Bob" and killer.deaths == 1, "the friend's killer is known")
-- The same news twice is kept once.
hear("E;1;d;" .. (now - 5) .. ";Player-9-killer;1429;Killer Example;Elwynn", "Bob")
assert(#F.Points() == 1, "a news heard twice is kept once")
-- The journal reads it as the guild's journal does.
assert(#GL.RelationsPages.GuildLog({ view = "death", friends = true }) == 1)
assert(#GL.RelationsPages.GuildLog({ view = "kill", friends = true }) == 0)

-- A call for help from Bob: the guild's alert, in his name.
local sighting
GL.On("GUILD_SIGHTING", function(target, sight) sighting = { target = target, sight = sight } end)
hear("A;1;Player-9-killer;1429;Killer Example;Elwynn", "Bob")
assert(sighting and sighting.target == "Player-9-killer" and sighting.sight.help and sighting.sight.member == "Bob")
-- Your own call reaches Bob too.
sent = {}
local result = {}
GL.Emit("CALL_FOR_HELP", { guid = "Player-9-other", fullName = "Other Example" }, nil, nil, result)
drain()
assert(result.friends == 1 and whispersTo("Bob", "A;1;Player-9-other;") == 1, "your call for help reaches your friends")

-- Numbers that are not numbers never reach the saved variables.
for _, bad in ipairs({ "nan", "inf", "-inf", "1e999", "12.5" }) do
    hear("E;1;k;" .. bad .. ";Player-9-nan;1429;Nan Example;Elwynn", "Bob")
    hear("E;1;k;" .. now .. ";Player-9-nan;" .. bad .. ";Nan Example;Elwynn", "Bob")
end
for _, point in ipairs(F.Points()) do assert(point.target ~= "Player-9-nan", "a fight with a broken number is refused") end
for _, entry in ipairs(GL.db.friends.log) do
    assert(entry.time == entry.time and entry.mapID == entry.mapID and entry.target ~= "Player-9-nan", "no NaN kept")
end
-- A friend cannot make us read more than twelve messages a minute.
for i = 1, 20 do hear("E;1;k;" .. now .. ";Player-9-f" .. i .. ";1429;Foe " .. i .. ";Elwynn", "Bob") end
local kills = #GL.RelationsPages.GuildLog({ view = "kill", friends = true })
assert(kills > 0 and kills <= 12, "intake bounded: " .. kills)

-- The game's "no player named" line is hidden for a friend whispered a moment ago, not for others.
assert(filter, "the chat filter is installed")
assert(F.Tell("H;1;test") == 1)
now = now + 1
tick()
assert(filter(nil, "CHAT_MSG_SYSTEM", "No player named 'Bob' is currently playing.") == true)
assert(filter(nil, "CHAT_MSG_SYSTEM", "No player named 'Zed' is currently playing.") == false)

-- The box unticked: nothing leaves, nothing is read.
GL.SetSetting("friendSharing", false)
sent = {}
GL.Emit("BOUNTY_KILL", "Player-9-foe02")
drain()
assert(whispersTo("Bob") == 0, "nothing leaves")
now = now + 120
hear("E;1;k;" .. now .. ";Player-9-late;1429;Late Example;Elwynn", "Bob")
for _, point in ipairs(F.Points()) do assert(point.target ~= "Player-9-late", "nothing is read") end
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS friends: greeting, friends with the addon, stranger refused, fights told and heard, friend's killer, call for help, limits, box, offline line")
