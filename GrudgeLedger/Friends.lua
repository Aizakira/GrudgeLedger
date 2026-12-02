-- Friends (0.64.0, owner 01/12): news shared with the players of your friend list who run the addon,
-- whatever their guild. Your victories and deaths, and your calls for help, reach them; theirs reach
-- you, in the Journal des amis (Relations) and as the alerts the guild already gives.
--
-- Forever's friends are Battle.net's, the ones added by a character's name included (0.64.1, owner's
-- report 02/12: the game's older list by character was the only one read, and it is empty there).
-- Both lists are read. A friend is greeted by Battle.net and by whisper, then told by the way they
-- answered. Names are compared without their realm: "First Last" comes with or without it.
--
-- Forever refuses addon messages on custom channels since its launch (read in Overlord, 01/12), so
-- nothing reaches a group of friends at once: each friend gets their own message. Hence:
--   * only friends of your lists are heard, and only those who answered our greeting are told;
--   * only friends of your own faction: a Battle.net friend of the other one would learn your place;
--   * no relay and no catch-up: a friend away misses the news, as they would miss an alert;
--   * one whisper a second at most (Transport.lua), RECIPIENTS friends per event;
--   * a friend may make us read INTAKE messages a minute, no more.
-- A whisper to a friend who has just logged off makes the game say "no player named": that line is
-- hidden for the names we whispered a moment ago.
local GL = GrudgeLedger
local L = GL.L
local F = {}
GL.Friends = F

local PROTOCOL = "1"
local DAY = 86400
local KEEP_DAYS, KEEP_MAX = 38, 500
local RECIPIENTS = 25
local INTAKE = 12
-- A friend is greeted at most once every half hour (each login of theirs, or of yours).
local GREET_AGAIN = 1800
local HELP_PAUSE, HELP_HEARD = 10, 30

-- The Battle.net project of Forever: the client may still call itself another one (read in Overlord).
local FOREVER_PROJECT = 18
local HEARD_FOR = 60 * DAY

local whispered, intake, helpFrom, greeted, route = {}, {}, {}, {}, {}
local stats = { sent = 0, battleNet = 0, wait = 0, offline = 0, failed = 0, heard = 0, refused = 0 }
local lastHelp, lastDeath = 0, {}
local cache, cachedAt

local function now() return GL.Now() end
local function settings() return GL.Settings and GL.Settings() or {} end
function F.Enabled() return settings().friendSharing ~= false end

local function realm()
    local name = GL.Clean(GL.Safe(GetNormalizedRealmName), "string")
    if not name or name == "" then name = GL.Clean(GL.Safe(GetRealmName), "string") or "" end
    return (name:gsub("[%s%-']", "")):lower()
end
-- One key for a character, however the game writes it: "First Last", "First Last-Realm" or
-- "First-Last". The realm never counts: Forever's are numbered shards, and a client may not know its own.
local function keyOf(name)
    if type(name) ~= "string" or #name > 80 then return nil end
    name = (name:match("^%s*(.-)%s*$") or ""):lower()
    local character, server = name:match("^(.+)%-([^%-]+)$")
    if character and (character:find("[%s%-]") or server:find("^camwow") or server:gsub("'", "") == realm()) then
        name = character
    end
    name = name:gsub("[%s%-]+", " ")
    return name ~= "" and name or nil
end
local function baseName(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end
F.KeyOf = keyOf
-- A Battle.net friend between sessions: a mark of their tag, never the tag itself.
local function markOf(tag)
    if type(tag) ~= "string" or tag == "" then return nil end
    local a, b = 5381, 52711
    for i = 1, #tag do
        local c = tag:byte(i)
        a, b = (a * 33 + c) % 4294967291, (b * 31 + c) % 4294967279
    end
    return ("bn:%.0f:%.0f"):format(a, b)
end

-- Words from the network: no formatting, no separator, no control byte, 48 bytes cut on a character.
local function plain(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[|;%c]", "")
    if #text <= 48 then return text end
    text = text:sub(1, 48)
    local last = #text
    while last > 0 do
        local c = text:byte(last)
        if c < 128 then break end
        if c >= 192 then
            local need = c >= 240 and 4 or c >= 224 and 3 or 2
            if #text - last + 1 < need then text = text:sub(1, last - 1) end
            break
        end
        last = last - 1
    end
    return text
end
local function player(guid) return type(guid) == "string" and #guid <= 32 and guid:match("^Player%-%w+%-%w+$") ~= nil end
local function mapID()
    return GL.Clean(C_Map and GL.Safe(C_Map.GetBestMapForUnit, "player"), "number") or 0
end

-- A Battle.net game account playing this game, in your faction.
local function playing(game)
    if type(game) ~= "table" or GL.Clean(game.isOnline) ~= true then return false end
    if GL.Clean(game.clientProgram) ~= (BNET_CLIENT_WOW or "WoW") then return false end
    local project = GL.Clean(game.wowProjectID, "number")
    if project and project ~= WOW_PROJECT_ID and project ~= FOREVER_PROJECT then return false end
    local mine, theirs = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string"), GL.Clean(game.factionName, "string")
    return not (mine and theirs and theirs ~= "" and mine ~= theirs)
end
local function readBattleNet(list)
    local api = C_BattleNet
    if not (api and api.GetFriendAccountInfo) then return end
    -- Only the total: the game also gives the online and favourite counts.
    local total = GL.Safe(BNGetNumFriends)
    for i = 1, math.min(tonumber(total) or 0, 400) do
        local account = GL.Safe(api.GetFriendAccountInfo, i)
        if type(account) == "table" then
            local id, found = markOf(GL.Clean(account.battleTag, "string")), false
            local games = GL.Safe(api.GetFriendNumGameAccounts, i)
            games = math.min(tonumber(games) or 0, 10)
            for j = 1, math.max(games, 1) do
                local game = games > 0 and GL.Safe(api.GetFriendGameAccountInfo, i, j) or account.gameAccountInfo
                local name = playing(game) and GL.Clean(game.characterName, "string")
                local key = name and keyOf(name)
                if key then
                    found = true
                    list[key] = { key = key, id = id or key, name = name, connected = true, account = GL.Clean(game.gameAccountID, "number") }
                end
            end
            -- Away: no character to name, only someone who may have the addon.
            if not found and id then list[id] = { key = id, id = id, connected = false } end
        end
    end
end
-- Your friends, by character: the game's older list, then Battle.net's, which also reaches any realm.
-- Read again when a list says it changed, and at most every few seconds for a sender not found.
local function friends(again)
    local t = now()
    if cache and t - cachedAt < (again and 5 or 60) then return cache end
    local list, api = {}, C_FriendList
    for i = 1, math.min(tonumber(api and GL.Safe(api.GetNumFriends)) or 0, 200) do
        local info = GL.Safe(api.GetFriendInfoByIndex, i)
        local name = type(info) == "table" and GL.Clean(info.name, "string")
        local key = name and keyOf(name)
        if key then list[key] = { key = key, id = key, name = name, connected = GL.Clean(info.connected) == true } end
    end
    readBattleNet(list)
    cache, cachedAt = list, t
    return list
end
-- Who spoke: a character's name, or a Battle.net game account.
local function friendOf(sender, again)
    local list = friends(again)
    if type(sender) ~= "number" then
        local friend = list[keyOf(sender) or ""]
        return friend and friend.name and friend or nil
    end
    for _, friend in pairs(list) do
        if friend.account == sender then return friend end
    end
end
local function store()
    local db = GL.db
    if not db then return nil end
    if type(db.friends) ~= "table" then db.friends = {} end
    local s = db.friends
    if type(s.heard) ~= "table" then s.heard = {} end
    if type(s.log) ~= "table" then s.log = {} end
    return s
end

local function hasAddon(s, friend)
    local heard = s.heard[friend.id]
    return type(heard) == "table" and type(heard.at) == "number" and now() - heard.at < HEARD_FOR
end
-- Who of your friends has the addon: heard within sixty days, and still in your lists. A friend is
-- one person, whichever character they play.
function F.Count()
    local s = store()
    if not s then return 0, 0 end
    local people = {}
    for _, friend in pairs(friends()) do
        if hasAddon(s, friend) then people[friend.id] = people[friend.id] or friend.connected end
    end
    local with, online = 0, 0
    for _, connected in pairs(people) do
        with = with + 1
        if connected then online = online + 1 end
    end
    return with, online
end

-- The messages leave through the transport (Transport.lua), one a second, on a queue of their own.
local function enqueue(to, text, urgent)
    return to ~= nil and GL.Transport ~= nil and GL.Transport.Whisper(to, text, urgent) == true
end
-- One message to every connected friend who has the addon, by the way they were last heard; returns
-- how many will be told.
local function tell(text)
    local s = store()
    if not s or not F.Enabled() or GL.IsPvPInstance() then return 0 end
    local told = 0
    for key, friend in pairs(friends()) do
        if told >= RECIPIENTS then break end
        if friend.connected and hasAddon(s, friend) then
            local to = route[key] ~= "whisper" and friend.account or friend.name
            if enqueue(to, text, true) then told = told + 1 end
        end
    end
    return told
end
F.Tell = tell
local function hello(kind) return table.concat({ kind, PROTOCOL, plain(tostring(GL.version)) }, ";") end
-- By both ways: a Battle.net message may not arrive, and a whisper may not reach another realm.
local function greet(friend)
    if greeted[friend.key] and now() - greeted[friend.key] < GREET_AGAIN then return end
    greeted[friend.key] = now()
    enqueue(friend.account, hello("H"))
    enqueue(friend.name, hello("H"))
end
-- Every connected friend, at your login, then each one who logs in: who answers has the addon.
-- A friend without the addon never sees these messages: the game shows addon messages to no one.
local started
local function greetAll()
    started = true
    if not F.Enabled() or GL.IsPvPInstance() then return end
    for _, friend in pairs(friends()) do
        if friend.connected then greet(friend) end
    end
end

-- Greets every connected friend now, whenever they were last greeted (developers' /gl amisonde salut).
function F.GreetAll()
    greeted, cachedAt = {}, 0
    greetAll()
end

-- What became of each whisper, told by the transport.
local function sent(to, outcome)
    local battleNet = type(to) == "number"
    if outcome ~= "wait" and not battleNet then
        local key = keyOf(to)
        if key then whispered[key] = now() end
    end
    if outcome == "sent" and battleNet then outcome = "battleNet" end
    if stats[outcome] then stats[outcome] = stats[outcome] + 1 end
end

-- The friends' fights, kept 38 days, 500 at most, the latest first when read.
local function remember(entry)
    local s = store()
    if not s then return false end
    local id = table.concat({ entry.actor, entry.time, entry.kind, entry.target or entry.name or "" }, "/")
    for _, old in ipairs(s.log) do
        if old.id == id then return false end
    end
    entry.id = id
    s.log[#s.log + 1] = entry
    local cutoff = now() - KEEP_DAYS * DAY
    local kept = {}
    for _, old in ipairs(s.log) do
        if type(old) == "table" and type(old.time) == "number" and old.time >= cutoff then kept[#kept + 1] = old end
    end
    table.sort(kept, function(a, b) return a.time < b.time end)
    while #kept > KEEP_MAX do table.remove(kept, 1) end
    s.log = kept
    return true
end
-- The friends' fights in the guild journal's shape (Relations.lua reads both the same way).
function F.Points()
    local s = store()
    local out = {}
    if not s then return out end
    local cutoff = now() - KEEP_DAYS * DAY
    for _, e in ipairs(s.log) do
        if type(e) == "table" and type(e.time) == "number" and e.time >= cutoff and (e.kind == "kill" or e.kind == "death") then
            out[#out + 1] = { actor = e.actor, label = e.label, time = e.time, kind = e.kind, target = e.target, name = e.name,
                mapID = e.mapID, zone = e.zone, friend = true }
        end
    end
    table.sort(out, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        return a.actor < b.actor
    end)
    return out
end
-- The latest friend this player killed, and how many deaths among your friends (38 days).
function F.Killer(guid)
    if not player(guid) then return nil end
    local found
    for _, point in ipairs(F.Points()) do
        if point.kind == "death" and point.target == guid then
            found = found or { deaths = 0, time = point.time, actor = point.actor, label = point.label, mapID = point.mapID }
            found.deaths = found.deaths + 1
        end
    end
    return found
end

local function refresh()
    if GL.RelationsPages and GL.RelationsPages.Refresh then GL.RelationsPages.Refresh() end
end
-- A friend's fight: "E;1;k|d;time;foe guid;map;foe name;zone".
local function heardFight(key, friend, f)
    local kind = f[3] == "k" and "kill" or f[3] == "d" and "death" or nil
    local at, map = tonumber(f[4]), tonumber(f[6])
    if not kind or not at or not map or map < 0 or map > 100000 then return end
    -- The friend's clock: a fight told late or ahead is dated when it arrives.
    if at > now() + 60 or at < now() - 600 then at = now() end
    local target = player(f[5]) and f[5] or nil
    local name = plain(f[7])
    if not target and name == "" then return end
    local entry = { actor = key, label = baseName(friend.name), time = math.floor(at), kind = kind, target = target,
        name = name ~= "" and name or nil, mapID = map, zone = plain(f[8]) }
    if not remember(entry) then return end
    if settings().friendNews ~= false and GL.Print then
        local zone = entry.zone ~= "" and entry.zone or "?"
        local foe = (entry.name or L("un joueur inconnu")):gsub("|", "||")
        local who = entry.label:gsub("|", "||")
        GL.Print(kind == "kill" and L("Votre ami %s a vaincu %s (%s)."):format(who, foe, zone)
            or L("Votre ami %s a été tué par %s (%s)."):format(who, foe, zone))
    end
    refresh()
end
-- A friend's call for help: "A;1;foe guid;map;foe name;zone". The guild's alert shows it.
local function heardHelp(key, friend, f)
    if helpFrom[key] and now() - helpFrom[key] < HELP_HEARD then return end
    local map = tonumber(f[4])
    if not player(f[3]) or not map then return end
    helpFrom[key] = now()
    local sight = { at = now(), actor = key, map = map, relation = "enemy", help = true, name = plain(f[5]), zone = plain(f[6]),
        member = baseName(friend.name), friend = true }
    GL.Emit("GUILD_SIGHTING", f[3], sight, map > 0 and map == mapID())
end
function F.Receive(text, sender)
    if type(text) ~= "string" or #text > 255 or not F.Enabled() then return end
    -- A friend who just logged in may not be read yet: the lists are read again once.
    local friend = friendOf(sender) or friendOf(sender, true)
    -- Only the players of your own lists are heard.
    if not friend then
        stats.refused = stats.refused + 1
        return
    end
    local t, key = now(), friend.key
    local window = intake[key]
    if not window or t - window.at >= 60 then
        window = { at = t, n = 0 }
        intake[key] = window
    end
    window.n = window.n + 1
    if window.n > INTAKE then return end
    if GL.ContainsControlOrMarkup and GL.ContainsControlOrMarkup(text) then return end
    local f = {}
    for v in (text .. ";"):gmatch("(.-);") do f[#f + 1] = v end
    if f[2] ~= PROTOCOL then return end
    stats.heard = stats.heard + 1
    local s = store()
    if not s then return end
    -- Any message of theirs says they have the addon, and by which way they are reached.
    local battleNet = type(sender) == "number"
    if battleNet or not route[key] then route[key] = battleNet and "battlenet" or "whisper" end
    local first = not s.heard[friend.id]
    local old = type(s.heard[friend.id]) == "table" and s.heard[friend.id] or {}
    local greeting = f[1] == "H" or f[1] == "R"
    s.heard[friend.id] = { at = t, version = greeting and plain(f[3]):sub(1, 16) or old.version }
    if f[1] == "H" then
        enqueue(battleNet and sender or friend.name, hello("R"))
    elseif f[1] == "E" and #f == 8 then
        heardFight(key, friend, f)
    elseif f[1] == "A" and #f == 6 then
        heardHelp(key, friend, f)
    end
    if first then refresh() end
end

-- What you live, told to your friends.
local function foeOf(guid, name)
    local record = GL.Get and GL.Get("guid:" .. tostring(guid))
    return plain(record and record.fullName or name or "")
end
GL.On("BOUNTY_KILL", function(target)
    if not player(target) then return end
    tell(table.concat({ "E", PROTOCOL, "k", now(), target, mapID(), foeOf(target), plain(GL.Where()) }, ";"))
end)
GL.On("BOUNTY_DEATH", function(target, name)
    if not player(target) then return end
    -- The tracker may confirm the same death twice: one message.
    if lastDeath[target] and now() - lastDeath[target] < 30 then return end
    lastDeath[target] = now()
    tell(table.concat({ "E", PROTOCOL, "d", now(), target, mapID(), foeOf(target, name), plain(GL.Where()) }, ";"))
end)
-- The horn of the gestures: the guild (SharedDossiers.lua) and your friends.
GL.On("CALL_FOR_HELP", function(identity, _, _, result)
    local guid = type(identity) == "table" and identity.guid
    if not player(guid) or GL.IsPvPInstance() or now() - lastHelp < HELP_PAUSE then return end
    local told = tell(table.concat({ "A", PROTOCOL, guid, mapID(), foeOf(guid, identity.fullName), plain(GL.Where()) }, ";"))
    if told > 0 then
        lastHelp = now()
        if type(result) == "table" then result.friends = told end
    end
end)

-- The game's "no player named" line, for a friend we whispered a moment ago, is not shown.
local notFound
local function hideOffline(_, _, message)
    if type(message) ~= "string" then return false end
    if not notFound then
        local format = GL.Clean(ERR_CHAT_PLAYER_NOT_FOUND_S, "string")
        if not format then return false end
        notFound = "^" .. format:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%%d%%%$s", "(.+)"):gsub("%%%%s", "(.+)") .. "$"
    end
    local name = message:match(notFound)
    local key = name and keyOf(name)
    return key ~= nil and whispered[key] ~= nil and now() - whispered[key] < 10
end
function F.Stats()
    local with, online = F.Count()
    return { sent = stats.sent, battleNet = stats.battleNet, waited = stats.wait, offline = stats.offline, failed = stats.failed, heard = stats.heard,
        refused = stats.refused, queued = GL.Transport and GL.Transport.Whispers() or 0, with = with, online = online }
end

-- Each friend read, for the developers' /gl amisonde: the character, the way, the addon's version.
function F.List()
    local s, out = store(), {}
    for key, friend in pairs(friends()) do
        local heard = s and hasAddon(s, friend) and s.heard[friend.id]
        out[#out + 1] = { name = friend.name, connected = friend.connected, battleNet = friend.account ~= nil,
            route = route[key], version = heard and (heard.version or "?") or nil }
    end
    table.sort(out, function(a, b)
        if a.connected ~= b.connected then return a.connected end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

if GL.Transport and GL.Transport.OnWhisper then GL.Transport.OnWhisper(F.Receive, sent) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_INFO_CHANGED",
    "BN_FRIEND_LIST_SIZE_CHANGED" }) do
    pcall(frame.RegisterEvent, frame, event)
end
-- Battle.net tells every change of every friend: the lists are read once for a burst of them.
-- The open page is painted again only when its own figures changed.
local pending, shown
local function changed()
    pending = nil
    cachedAt = 0
    if started then greetAll() end
    local figures = table.concat({ F.Count() }, "/")
    if figures ~= shown then
        shown = figures
        refresh()
    end
end
frame:SetScript("OnEvent", function(_, event)
    if not (C_Timer and C_Timer.After) then return end
    if event == "PLAYER_LOGIN" then
        if ChatFrame_AddMessageEventFilter then ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", hideOffline) end
        -- After the login's own rush of messages. Later, a friend who logs in is greeted when the
        -- lists say so (and greets us at their own login).
        C_Timer.After(20, greetAll)
    elseif not pending then
        pending = true
        C_Timer.After(5, changed)
    end
end)
