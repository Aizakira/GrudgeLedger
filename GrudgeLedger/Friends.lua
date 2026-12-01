-- Friends (0.64.0, owner 01/12): news shared with the players of your friend list who run the addon,
-- whatever their guild. Your victories and deaths, and your calls for help, reach them; theirs reach
-- you, in the Journal des amis (Relations) and as the alerts the guild already gives.
--
-- Forever refuses addon messages on custom channels since its launch (read in Overlord, 01/12), so
-- nothing reaches a group of friends at once: each friend gets their own whisper. Hence:
--   * only friends of your friend list are heard, and only those who answered our greeting are told;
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

local whispered, intake, helpFrom, greeted = {}, {}, {}, {}
local stats = { sent = 0, wait = 0, offline = 0, failed = 0, heard = 0, refused = 0 }
local lastHelp, lastDeath = 0, {}
local cache, cachedAt

local function now() return GL.Now() end
local function settings() return GL.Settings and GL.Settings() or {} end
function F.Enabled() return settings().friendSharing ~= false end

local function realm()
    local name = GL.Clean(GL.Safe(GetNormalizedRealmName), "string")
    if name and name ~= "" then return name end
    return ((GL.Clean(GL.Safe(GetRealmName), "string") or ""):gsub("[%s%-]", ""))
end
-- "Name" or "Name-Realm", as the friend list and the chat give them, to one key.
local function keyOf(name)
    if type(name) ~= "string" or name == "" or #name > 80 then return nil end
    local base, server = name:match("^([^%-]+)%-(.+)$")
    if not base then base, server = name, realm() end
    return (base .. "-" .. server):lower()
end
local function baseName(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end
F.KeyOf = keyOf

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

-- Your friend list, read again at most every few seconds: key -> name, connected.
local function friends()
    local t = now()
    if cache and cachedAt and t - cachedAt < 5 then return cache end
    local list, api = {}, C_FriendList
    local count = api and GL.Safe(api.GetNumFriends)
    for i = 1, math.min(tonumber(count) or 0, 200) do
        local info = api and GL.Safe(api.GetFriendInfoByIndex, i)
        if type(info) == "table" then
            local name = GL.Clean(info.name, "string")
            local key = keyOf(name)
            if key then list[key] = { name = name, connected = info.connected == true } end
        end
    end
    cache, cachedAt = list, t
    return list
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

-- Who of your friends has the addon: heard within sixty days, and still in your list.
function F.Count()
    local s, list = store(), friends()
    local with, online = 0, 0
    if not s then return 0, 0 end
    for key, friend in pairs(list) do
        local heard = s.heard[key]
        if type(heard) == "table" and type(heard.at) == "number" and now() - heard.at < 60 * DAY then
            with = with + 1
            if friend.connected then online = online + 1 end
        end
    end
    return with, online
end

-- The whispers leave through the transport (Transport.lua), one a second, on a queue of their own.
local function enqueue(to, text)
    return GL.Transport ~= nil and GL.Transport.Whisper(to, text) == true
end
-- One message to every connected friend who has the addon; returns how many will be told.
local function tell(text)
    local s = store()
    if not s or not F.Enabled() or GL.IsPvPInstance() then return 0 end
    local told = 0
    for key, friend in pairs(friends()) do
        if told >= RECIPIENTS then break end
        local heard = s.heard[key]
        if friend.connected and type(heard) == "table" and now() - (heard.at or 0) < 60 * DAY then
            if enqueue(friend.name, text) then told = told + 1 end
        end
    end
    return told
end
F.Tell = tell
local function greet(friend, kind)
    local key = keyOf(friend.name)
    if not key or (greeted[key] and now() - greeted[key] < GREET_AGAIN and kind == "H") then return end
    greeted[key] = now()
    enqueue(friend.name, table.concat({ kind, PROTOCOL, plain(tostring(GL.version)) }, ";"))
end
-- Every connected friend, at your login: who answers has the addon.
-- A friend without the addon never sees these whispers: the game shows addon messages to no one.
local function greetAll()
    if not F.Enabled() or GL.IsPvPInstance() then return end
    for _, friend in pairs(friends()) do
        if friend.connected then greet(friend, "H") end
    end
end

-- Greets every connected friend now, whenever they were last greeted (developers' /gl amisonde salut).
function F.GreetAll()
    greeted = {}
    greetAll()
end

-- What became of each whisper, told by the transport.
local function sent(to, outcome)
    if outcome ~= "wait" then
        local key = keyOf(to)
        if key then whispered[key] = now() end
    end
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
    local key = keyOf(sender)
    local friend = key and friends()[key]
    -- Only the players of your own friend list are heard.
    if not friend then
        stats.refused = stats.refused + 1
        return
    end
    local t = now()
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
    -- Any message of theirs says they have the addon.
    local first = not s.heard[key]
    local old = type(s.heard[key]) == "table" and s.heard[key] or {}
    local greeting = f[1] == "H" or f[1] == "R"
    s.heard[key] = { at = t, version = greeting and plain(f[3]):sub(1, 16) or old.version }
    if f[1] == "H" then
        greet(friend, "R")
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
        notFound = "^" .. format:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
    end
    local name = message:match(notFound)
    local key = name and keyOf(name)
    return key ~= nil and whispered[key] ~= nil and now() - whispered[key] < 10
end
function F.Stats()
    local with, online = F.Count()
    return { sent = stats.sent, waited = stats.wait, offline = stats.offline, failed = stats.failed, heard = stats.heard,
        refused = stats.refused, queued = GL.Transport and GL.Transport.Whispers() or 0, with = with, online = online }
end

if GL.Transport and GL.Transport.OnWhisper then GL.Transport.OnWhisper(F.Receive, sent) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("FRIENDLIST_UPDATE")
local wasConnected = {}
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if not (C_Timer and C_Timer.After) then return end
        if ChatFrame_AddMessageEventFilter then ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", hideOffline) end
        -- After the login's own rush of messages. Later, a friend who logs in is greeted when the
        -- friend list says so (and greets us at their own login).
        C_Timer.After(20, greetAll)
        return
    end
    cachedAt = nil
    -- A friend who just logged in is greeted (and greets us: either way, both know).
    for key, friend in pairs(friends()) do
        if friend.connected and wasConnected[key] == false and F.Enabled() then greet(friend, "H") end
        wasConnected[key] = friend.connected
    end
end)
