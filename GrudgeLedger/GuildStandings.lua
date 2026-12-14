-- Guild standings (0.63.0): what each member lived with the other guilds, shared with the guild.
-- The addon of each member works out, from its own book, one line a foreign guild: the deaths, the
-- victories and the aggressions of the character playing (thirty days, and their weight worn by
-- time), the friends and the grudges the account holds among that guild's members, the groups
-- shared, and the opinion the player declared on the whole guild. The lines travel and are passed
-- on like the fights of the map: a member who joins receives what the guild knows, authors away
-- included. Nobody sets the guild's opinion: it is worked out from these lines, the same for
-- everyone (owner, 28/11: "personne ne doit pouvoir dire que cette guilde est copine alors que tous
-- les indicateurs montrent que non").
local GL = GrudgeLedger
local V = {}
GL.GuildStandings = V
local DAY = 86400
-- Every setting of the system, in one place (plan of 28/11), to be tuned in game.
local K = {
    halfLife = 21 * DAY, -- a fact weighs half as much every three weeks, like the wanted posters
    aggression = 0.4, -- an aggression beside a death (the book's 2 to 5)
    window = 30 * DAY, -- the counts shown
    fade = 84 * DAY, -- a fact older than four half-lives weighs nothing
    quiet = 60 * DAY, -- a line not said again for that long leaves
    again = 30 * DAY, -- an unchanged line is said again after that long
    pause = 60, -- seconds between two readings of the book
    perMember = 40, -- guilds kept for one member
    members = 150, -- members kept at once
    relayed = 200, -- lines passed on to a member who asks
    count = 300, -- the most a line may count of anything
    weight = 30000, -- the most it may weigh, in hundredths
    provoked = 0.5, -- a death in a fight you opened, beside another death
    voice = 6, -- the most one player's fights may weigh in the guild's sum (review of 28/11)
    breadth = 5, -- players touched beyond which the threat grows no more
    length = 215, -- bytes of a line, so that a relayed message stays under 255
}
V.Knobs = K

local function guid(text)
    return type(text) == "string" and #text <= 32 and text:match("^Player%-%w+%-%w+$") ~= nil
end
local function whole(text, low, high)
    local n = tonumber(text)
    return n and n == math.floor(n) and n >= low and n <= high and n or nil
end
local function plainName(text)
    return type(text) == "string" and #text <= 48 and not text:find(";", 1, true) and not GL.ContainsControlOrMarkup(text)
end
local function scope()
    if not GL.Bounties or not GL.Bounties.GuildScope then return nil end
    return GL.Bounties.GuildScope()
end
local function member(actor)
    local B = GL.Bounties
    return not (B and B.RosterKnown and B.RosterKnown()) or B.IsMember(actor)
end
local function decay(weight, at, now)
    return weight * 0.5 ^ (math.max(0, now - at) / K.halfLife)
end

-- One line, as kept and as sent: its date, the guild (realm, name, side A, H or unknown), the
-- deaths, victories and aggressions of thirty days, what was suffered and what was dealt (weights
-- in hundredths, at the line's date), the friends, grudges and groups, the declared opinion (f, w,
-- e or none), the date of the latest fight, the anonymous mark of the player; then (review of
-- 28/11) the deaths of seven days, how many of their members killed you, the deaths in a fight you
-- opened, those against several of them, the date of the first fact, the map where they hit most,
-- and the one who killed you most (identifier, deaths).
-- The guild named "?" is no guild: it holds the fights whose opponent wore no known guild.
local UNKNOWN = "?"
local NUMBERS = { "deaths", "kills", "aggressions", "suffered", "dealt", "friends", "grudges", "groups" }
local MORE = { "week", "killers", "provoked", "packed", "since", "map" }
local PATTERN = "^(%d+);([^;]*);([^;]+);([AH%-]);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);([fwe%-]);(%d+);(%x*);"
    .. "(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);([^;]*);(%d+)$"
local function line(p)
    return table.concat({ p.at, p.realm, p.name, p.faction, p.deaths, p.kills, p.aggressions, p.suffered, p.dealt,
        p.friends, p.grudges, p.groups, p.vote, p.last, p.mark or "", p.week, p.killers, p.provoked, p.packed, p.since, p.map,
        p.top or "", p.topn }, ";")
end
-- Reads a line back. Anything malformed, in the future, too old or beyond the bounds is refused.
local function read(text)
    if type(text) ~= "string" or #text > K.length then return nil end
    local f = { text:match(PATTERN) }
    local now = GL.Now()
    local at = whole(f[1], 1, now + 60)
    if not at or at < now - K.quiet then return nil end
    if not plainName(f[2]) or not plainName(f[3]) or (f[15] ~= "" and #f[15] ~= 8) then return nil end
    local key = GL.GuildIdentity(f[3], f[2] ~= "" and f[2] or nil)
    if not key then return nil end
    local p = { at = at, key = key, realm = f[2], name = f[3], faction = f[4], vote = f[13], mark = f[15] ~= "" and f[15] or nil }
    for i, field in ipairs(NUMBERS) do
        p[field] = whole(f[4 + i], 0, (field == "suffered" or field == "dealt") and K.weight or K.count)
        if not p[field] then return nil end
    end
    p.last = whole(f[14], 0, at)
    for i, field in ipairs(MORE) do
        p[field] = whole(f[15 + i], 0, field == "since" and at or field == "map" and 999999 or K.count)
        if not p[field] then return nil end
    end
    p.topn = whole(f[23], 0, K.count)
    if not p.last or not p.topn or (f[22] ~= "" and not guid(f[22])) then return nil end
    p.top = f[22] ~= "" and f[22] or nil
    if p.name == UNKNOWN then p.unknown = true end
    return p
end
-- A line that says nothing any more: it takes the place of the one it replaces, so that an older
-- copy passed on by another member does not bring it back.
local function empty(p)
    for _, field in ipairs(NUMBERS) do
        if p[field] ~= 0 then return false end
    end
    return p.vote == "-"
end

-- The lines change only when one is kept or forgotten: until then the views are given again.
local version, views = 0, {}
local function touch()
    version = version + 1
    views = {}
    if not (GL.RelationsPages and GL.RelationsPages.Refresh and C_Timer and C_Timer.After) then return end
    if V.refreshing then return end
    V.refreshing = true
    C_Timer.After(0.2, function()
        V.refreshing = false
        GL.RelationsPages.Refresh()
    end)
end
-- Keeps a member's line on a guild: the latest said wins. False when it was already known.
local function keep(s, me, actor, text)
    local p = read(text)
    if not p then return false end
    s.standings = type(s.standings) == "table" and s.standings or {}
    local theirs = s.standings[actor]
    -- A line's date is its first field: read alone, it costs nothing (audit 01/12: a full read of
    -- every stored line for each new member's line cost 50 ms a message).
    local function dated(text) return tonumber(type(text) == "string" and text:match("^(%d+);") or nil) or 0 end
    if type(theirs) ~= "table" then
        -- A full table drops the member whose latest line is the oldest, never you. Counted first:
        -- the lines are only scanned when the table is full.
        local count = 0
        for _ in pairs(s.standings) do count = count + 1 end
        if count >= K.members then
            local oldest, oldestAt
            for other, lines in pairs(s.standings) do
                local latest = 0
                for _, known in pairs(type(lines) == "table" and lines or {}) do
                    local at = dated(known)
                    if at > latest then latest = at end
                end
                if other ~= me and (not oldestAt or latest < oldestAt) then oldest, oldestAt = other, latest end
            end
            if oldest then s.standings[oldest] = nil end
        end
        theirs = {}
        s.standings[actor] = theirs
    end
    local known = read(theirs[p.key])
    if known and known.at >= p.at then return false end
    if not theirs[p.key] then
        local count = 0
        for _ in pairs(theirs) do count = count + 1 end
        if count >= K.perMember then
            local oldest, oldestAt
            for key, other in pairs(theirs) do
                local at = dated(other)
                if not oldestAt or at < oldestAt then oldest, oldestAt = key, at end
            end
            if oldest then theirs[oldest] = nil end
        end
    end
    theirs[p.key] = text
    touch()
    return true
end

-- What the character playing lived with each guild, read in the book. The book is the account's:
-- the fights and the groups are those this character signed, the friends, the grudges and the
-- declared opinion are the player's. A fight belongs to the guild its opponent wore that day.
local FIGHT = { death = true, kill = true, aggression = true }
local SIDE, VOTE = { Alliance = "A", Horde = "H" }, { friend = "f", warning = "w", enemy = "e" }
local function opened(e)
    return type(e.combat) == "table" and e.combat.opener == "player"
end
-- A list of facts { time, who, half } weighed: each worn by its age, the same opponent again
-- weighing less each time (1, 1/2, 1/3…, like R.Threat), a provoked death half.
local function weigh(facts, now)
    table.sort(facts, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        return tostring(a.who) < tostring(b.who)
    end)
    local again, sum = {}, 0
    for _, f in ipairs(facts) do
        again[f.who] = (again[f.who] or 0) + 1
        sum = sum + decay(f.half and K.provoked or 1, f.time, now) / again[f.who]
    end
    return sum
end
local function book(me, now)
    local own = GL.OwnGuildKey and GL.OwnGuildKey() or nil
    local guilds = {}
    local function get(name, realm)
        local key, clean, server = GL.GuildIdentity(name, realm)
        if not key or key == own or not plainName(clean) or not plainName(server) then return nil end
        if not guilds[key] then
            guilds[key] = { key = key, name = clean, realm = server, deaths = {}, kills = {}, aggressions = {},
                groups = 0, grouped = {}, friends = 0, grudges = 0, alliance = 0, horde = 0, vote = "-", since = 0 }
        end
        return guilds[key]
    end
    for _, rule in pairs(type(GL.db.guilds) == "table" and GL.db.guilds or {}) do
        local g = type(rule) == "table" and VOTE[rule.reaction] and get(rule.name, rule.realm)
        if g then g.vote = VOTE[rule.reaction] end
    end
    local function first(g, at)
        if type(at) == "number" and at > 0 and (g.since == 0 or at < g.since) then g.since = at end
    end
    local function fact(e, record, home)
        if FIGHT[e.kind] and e.confidence == "confirmed" then
            local g = get(e.guild or UNKNOWN, e.guild and e.guildRealm or nil)
            if not g then return end
            first(g, e.time)
            if e.time < now - K.fade then return end
            local who = record.key
            if e.kind == "death" then
                -- One death a guild, whoever of its members took part: it is the killing blow's.
                local id = e.eventId or e
                local known = g.deaths[id]
                if not known or (e.killingBlow and not known.blow) or (not known.blow == not e.killingBlow and who < known.who) then
                    g.deaths[id] = { time = e.time, who = who, guid = record.guid, blow = e.killingBlow and true or false, half = opened(e),
                        packed = type(e.combat) == "table" and (tonumber(e.combat.opponents) or 1) >= 2, map = e.mapID }
                end
            elseif e.kind == "kill" then
                g.kills[#g.kills + 1] = { time = e.time, who = who }
            elseif not opened(e) then
                -- A reply to your own attack is not an aggression of theirs.
                g.aggressions[#g.aggressions + 1] = { time = e.time, who = who, map = e.mapID }
            end
        elseif (e.kind == "grouped" or e.kind == "group") and home then
            first(home, e.time)
            -- One group a session, however many of their members were in it.
            local id = e.sessionId or e
            if e.time >= now - K.window and not home.grouped[id] then
                home.grouped[id] = true
                home.groups = home.groups + 1
            end
        end
    end
    for _, record in pairs(type(GL.db.players) == "table" and GL.db.players or {}) do
        if type(record) == "table" and type(record.key) == "string" then
            local home = record.guild and get(record.guild, record.realm)
            if home then
                if record.faction == "Alliance" then home.alliance = home.alliance + 1 end
                if record.faction == "Horde" then home.horde = home.horde + 1 end
                if not GL.IsGroupOnly(record) then
                    local relation, source = GL.Relation(record), GL.RelationSource(record)
                    -- Only what you decided yourself, by hand or by a gesture. An opinion inherited from
                    -- your rule on the guild is already your declared opinion, one inherited from
                    -- guildmates would echo, and one drawn from the fights would count them twice.
                    if source ~= "guild" and source ~= "guildmates" and source ~= "pvp" then
                        if relation == "friend" then home.friends = home.friends + 1 end
                        if relation == "enemy" or relation == "warning" then home.grudges = home.grudges + 1 end
                        if relation == "friend" or relation == "enemy" or relation == "warning" then first(home, record.firstSeen) end
                    end
                end
            end
            for _, e in ipairs(type(record.history) == "table" and record.history or {}) do
                if type(e) == "table" and e.actorGUID == me and not e.voided and e.voidReason ~= "battleground"
                    and type(e.time) == "number" and e.time <= now + 60 then
                    fact(e, record, home)
                end
            end
        end
    end
    return guilds
end
-- One guild of the book as a line: counts of thirty days, weights, and what gives the line its
-- character (the week, their killers, the map, the one who killed you most).
local function position(g, now, combat, social, mark)
    local recent, week = now - K.window, now - 7 * DAY
    local deaths, kills, aggressions = {}, {}, {}
    local p = { at = now, key = g.key, realm = g.realm, name = g.name, mark = mark, deaths = 0, kills = 0, aggressions = 0, week = 0,
        provoked = 0, packed = 0, killers = 0, last = 0, map = 0, topn = 0,
        faction = g.alliance > g.horde and "A" or g.horde > g.alliance and "H" or "-" }
    local byKiller, maps = {}, {}
    local function seen(f)
        if f.time > p.last then p.last = f.time end
        if f.time >= recent and type(f.map) == "number" and f.map >= 1 and f.map <= 999999 and f.map == math.floor(f.map) then
            maps[f.map] = (maps[f.map] or 0) + 1
        end
    end
    for _, d in pairs(g.deaths) do
        deaths[#deaths + 1] = d
        seen(d)
        if d.time >= recent then
            p.deaths = p.deaths + 1
            if d.time >= week then p.week = p.week + 1 end
            if d.half then p.provoked = p.provoked + 1 end
            if d.packed then p.packed = p.packed + 1 end
            byKiller[d.who] = byKiller[d.who] or { n = 0, guid = d.guid, who = d.who }
            byKiller[d.who].n = byKiller[d.who].n + 1
        end
    end
    for _, a in ipairs(g.aggressions) do
        aggressions[#aggressions + 1] = a
        seen(a)
        if a.time >= recent then p.aggressions = p.aggressions + 1 end
    end
    for _, k in ipairs(g.kills) do
        kills[#kills + 1] = k
        if k.time > p.last then p.last = k.time end
        if k.time >= recent then p.kills = p.kills + 1 end
    end
    local top
    for _, killer in pairs(byKiller) do
        p.killers = p.killers + 1
        if not top or killer.n > top.n or (killer.n == top.n and killer.who < top.who) then top = killer end
    end
    if top and guid(top.guid) then p.top, p.topn = top.guid, top.n end
    for map, n in pairs(maps) do
        if n > (maps[p.map] or 0) or (n == maps[p.map] and map < p.map) then p.map = map end
    end
    p.suffered = math.min(K.weight, math.floor((weigh(deaths, now) + K.aggression * weigh(aggressions, now)) * 100 + 0.5))
    p.dealt = math.min(K.weight, math.floor(weigh(kills, now) * 100 + 0.5))
    for _, field in ipairs({ "deaths", "kills", "aggressions", "week", "provoked", "packed", "killers", "topn" }) do
        p[field] = math.min(K.count, p[field])
    end
    if not combat then
        for _, field in ipairs({ "deaths", "kills", "aggressions", "week", "provoked", "packed", "killers", "topn", "suffered", "dealt", "last", "map" }) do
            p[field] = 0
        end
        p.top = nil
    end
    p.friends, p.grudges = social and math.min(K.count, g.friends) or 0, social and math.min(K.count, g.grudges) or 0
    p.groups, p.vote = social and math.min(K.count, g.groups) or 0, social and g.vote or "-"
    p.since = math.min(now, g.since)
    return p
end
-- Your lines of the moment, by guild: the forty that weigh the most, and the fights against
-- nobody's guild. The fights follow the sharing of fights, the ties and the opinion follow the
-- sharing of your opinions (no new box).
local function positions(s, me, now, combat, social)
    local mark = GL.GuildMap and GL.GuildMap.OwnMark and GL.GuildMap.OwnMark() or nil
    local found = {}
    for _, g in pairs(book(me, now)) do
        local p = position(g, now, combat, social, mark)
        if not empty(p) then
            p.rank = p.suffered + p.dealt + 100 * (p.friends + p.grudges) + 20 * p.groups + (p.vote ~= "-" and 100 or 0)
            if p.name == UNKNOWN then p.rank = math.huge end
            found[#found + 1] = p
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.key < b.key
    end)
    local kept = {}
    for i = 1, math.min(K.perMember, #found) do kept[found[i].key] = found[i] end
    return kept
end
-- Whether a line of yours no longer says what the book says. A weight only worn by time has not
-- changed: the members who hold the line wear it the same way.
local function differs(old, p, now)
    for _, field in ipairs({ "name", "faction", "deaths", "kills", "aggressions", "friends", "grudges", "groups", "vote", "last", "mark",
        "week", "killers", "provoked", "packed", "since", "map", "top", "topn" }) do
        if old[field] ~= p[field] then return true end
    end
    return math.abs(decay(old.suffered, old.at, now) - p.suffered) > 3 or math.abs(decay(old.dealt, old.at, now) - p.dealt) > 3
end

-- Lines waiting for the transport: one or two leave at once, a first reading of the book leaves
-- as a batch behind the urgent messages.
local waiting, waitingFor = {}, nil
local dirty, timer = false, false
local function flush(s)
    if waitingFor ~= s then waiting, waitingFor = {}, s end
    if #waiting == 0 then return end
    local T = GL.Transport
    if #waiting <= 4 then
        for _, text in ipairs(waiting) do T.Send(s, text) end
    elseif not T.SendBatch(s, waiting, { delay = 2 + math.random(0, 6) }) then
        -- The queue is full: they wait for the next reading, which comes by itself.
        V.Changed()
        return
    end
    waiting = {}
end
-- Reads the book again and tells the guild what changed. Returns how many lines were said.
function V.Publish()
    local s, me = scope()
    if type(s) ~= "table" or not guid(me) or not GL.db or not GL.Transport then return 0 end
    dirty = false
    local B = GL.Bounties
    local combat, social = B.Shared(s.shareFights, me), B.Shared(s.shareSocial, me)
    local mine = type(s.standings) == "table" and type(s.standings[me]) == "table" and s.standings[me] or {}
    if not combat and not social then
        -- Nothing is shared any more: the guild is asked to forget your lines.
        if next(mine) ~= nil then
            s.standings[me] = nil
            GL.Transport.Send(s, "GSX")
            touch()
        end
        return 0
    end
    local now = GL.Now()
    local fresh = positions(s, me, now, combat, social)
    if waitingFor ~= s then waiting, waitingFor = {}, s end
    local said = 0
    local function say(p, old)
        -- Always later than the line it replaces, even within the same second.
        p.at = math.max(now, old and old.at + 1 or 0)
        local text = line(p)
        if #text > K.length then
            p.top, p.topn = nil, 0
            text = line(p)
        end
        if keep(s, me, me, text) then
            waiting[#waiting + 1] = "GS;1;" .. me .. ";" .. text
            said = said + 1
        end
    end
    local known = {}
    for key, text in pairs(mine) do known[key] = read(text) or false end
    for key, p in pairs(fresh) do
        local old = known[key]
        if not old or differs(old, p, now) or now - old.at >= K.again then say(p, old or nil) end
    end
    for key, old in pairs(known) do
        if not fresh[key] and old and not empty(old) then
            say({ realm = old.realm, name = old.name, faction = old.faction, deaths = 0, kills = 0, aggressions = 0, suffered = 0,
                dealt = 0, friends = 0, grudges = 0, groups = 0, vote = "-", last = 0, mark = old.mark, week = 0, killers = 0,
                provoked = 0, packed = 0, since = old.since, map = 0, topn = 0 }, old)
        end
    end
    flush(s)
    return said
end
-- The book changed, or a sharing box: read again a little later, once.
function V.Changed()
    dirty = true
    if timer then return end
    if not (C_Timer and C_Timer.After) then return end
    timer = true
    C_Timer.After(K.pause, function()
        timer = false
        if not dirty then return end
        -- Reading the whole book waits for the end of a fight.
        if GL.Safe(UnitAffectingCombat, "player") == true then
            V.Changed()
        else
            V.Publish()
        end
    end)
end
if GL.On then GL.On("CHANGED", V.Changed) end
-- The views are rebuilt when the guild's members change, not at every roster update: the lines of
-- a member who left are kept (they may come back) but no longer count.
local roster
function V.RosterChanged(addresses)
    local same = roster ~= nil
    if same then
        for id in pairs(roster) do
            if not addresses[id] then same = false end
        end
        for id in pairs(addresses) do
            if not roster[id] then same = false end
        end
    end
    if same then return end
    roster = {}
    for id in pairs(addresses) do roster[id] = true end
    touch()
end

-- Once the guild is known: the lines too old leave, and yours are read from the book.
local ready = setmetatable({}, { __mode = "k" })
function V.Join()
    local s = scope()
    if type(s) ~= "table" or ready[s] then return false end
    ready[s] = true
    for actor, lines in pairs(type(s.standings) == "table" and s.standings or {}) do
        for key, text in pairs(type(lines) == "table" and lines or {}) do
            if not read(text) then lines[key] = nil end
        end
        if type(lines) ~= "table" or next(lines) == nil then s.standings[actor] = nil end
    end
    V.Publish()
    return true
end

-- A guild message about standings. The sender is a member of the roster, checked by the caller.
-- A line heard from its own author is theirs. A line passed on by another member ("relay") is
-- guild testimony: it serves a member who was away, and never brings back the lines of a member
-- who asked to be forgotten. The guild trusts its members (owner's rule): the bounds of a line are
-- the only guard.
-- The members heard speaking for themselves, by any message of the addon (owner, 01/12). A member
-- who never ran the addon cannot answer a line made up in its name: such a line keeps its fights,
-- not its voice. Kept across sessions: a member's lines are said again only when they change.
function V.Heard(s, sender)
    if type(s) ~= "table" or not guid(sender) then return end
    s.standingHeard = type(s.standingHeard) == "table" and s.standingHeard or {}
    if s.standingHeard[sender] then return end
    s.standingHeard[sender] = true
    if type(s.standings) == "table" and s.standings[sender] then touch() end
end
local answering = {}
function V.Receive(s, me, sender, raw, relay)
    if type(s) ~= "table" or not guid(sender) or sender == me or type(raw) ~= "string" then return false end
    if raw == "GSX" then
        if relay then return false end
        s.standingForgot = type(s.standingForgot) == "table" and s.standingForgot or {}
        s.standingForgot[sender] = GL.Now()
        if type(s.standings) == "table" and s.standings[sender] then
            s.standings[sender] = nil
            touch()
        end
        return true
    end
    local actor, rest = raw:match("^GS;1;([^;]+);(.+)$")
    if not guid(actor) then return false end
    local p = read(rest)
    if not p then return false end
    if actor == me then
        -- Only you speak for yourself. An older line of yours passed on is answered with today's. A
        -- line in your name that is not yours (audit 01/12: a member could date a forged line a minute
        -- ahead and speak for you) is answered with yours, dated after it, once that moment has come:
        -- the latest said wins everywhere, and a line cannot be dated in the future.
        local mine = relay and type(s.standings) == "table" and type(s.standings[me]) == "table" and s.standings[me][p.key]
        local own = mine and read(mine)
        if own and own.at > p.at then GL.Transport.Send(s, "GS;1;" .. me .. ";" .. mine)
        elseif own and mine ~= rest and not answering[p.key] then
            local now = GL.Now()
            local at = math.max(now, p.at + 1)
            -- One answer per guild at a time: repeated forgeries do not make you speak more.
            answering[p.key] = true
            local function answer()
                answering[p.key] = nil
                if scope() ~= s or type(s.standings) ~= "table" or type(s.standings[me]) ~= "table"
                    or s.standings[me][p.key] ~= mine then return end
                local again = (mine:gsub("^%d+", tostring(at), 1))
                s.standings[me][p.key] = again
                touch()
                GL.Transport.Send(s, "GS;1;" .. me .. ";" .. again)
            end
            if at <= now then answer() elseif C_Timer and C_Timer.After then C_Timer.After(at - now, answer) end
        end
        return false
    end
    local forgot = type(s.standingForgot) == "table" and s.standingForgot[actor]
    if relay then
        if (forgot and p.at <= forgot) or not member(actor) then return false end
        -- Another member is passing the guild's lines on: ours would only repeat them.
        GL.Transport.Cancel(s, "standing:relay")
        GL.Transport.Cancel(s, "standing:relay:2")
    elseif actor ~= sender then
        return false
    elseif forgot then
        s.standingForgot[actor] = nil
    end
    return keep(s, me, actor, rest)
end
-- A member arrived and asked what the guild knows: one member passes the lines on, yours included,
-- the latest said first, after a random delay and unless another member did it first. With a full
-- queue the relay waits and tries again, six times at most.
local asked = {}
-- A relay already leaving missed whoever has just arrived: one more waits behind it (0.64.2).
local function relayKey(s)
    local first = GL.Transport.State(s, "standing:relay")
    if not first then return "standing:relay" end
    return first == "sending" and not GL.Transport.State(s, "standing:relay:2") and "standing:relay:2" or nil
end
local function relayNow(s, me, tries)
    if scope() ~= s or type(s.standings) ~= "table" or not relayKey(s) then return false end
    local lines = {}
    for actor, theirs in pairs(s.standings) do
        if guid(actor) and type(theirs) == "table" and (actor == me or member(actor)) then
            for _, text in pairs(theirs) do
                local p = read(text)
                if p then lines[#lines + 1] = { at = p.at, text = "R;GS;1;" .. actor .. ";" .. text } end
            end
        end
    end
    if #lines == 0 then return false end
    table.sort(lines, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.text < b.text
    end)
    local _, queued = GL.Transport.Pending(s)
    local room = math.max(0, 500 - queued)
    local most = math.min(K.relayed, #lines)
    if room < math.min(most, 20) then
        if tries < 6 and C_Timer and C_Timer.After then
            C_Timer.After(45, function() relayNow(s, me, tries + 1) end)
        end
        return false
    end
    local batch = {}
    for i = 1, math.min(most, room) do batch[i] = lines[i].text end
    return GL.Transport.SendBatch(s, batch, { key = relayKey(s), delay = 6 + math.random(0, 16) }) == true
end
function V.CatchUp(s, me, sender)
    if type(s) ~= "table" or not GL.Transport then return false end
    local now = GL.Now()
    if sender and asked[sender] and now - asked[sender] < 30 then return false end
    local sent = relayNow(s, me, 0)
    if sent and sender then asked[sender] = now end
    return sent
end

-- The lines of the members still in the guild, read: weights worn until now (no longer hundredths),
-- counts of thirty days (a line said more than thirty days ago counts no fight any more: all of them
-- are older), and the player behind the character (its mark, or the character without one).
function V.Lines()
    local s, me = scope()
    local list = {}
    if type(s) ~= "table" or type(s.standings) ~= "table" then return list end
    local now = GL.Now()
    local key = tostring(s) .. ":" .. version .. ":" .. math.floor(now / 900)
    if views.lines and views.lines.key == key then return views.lines.list end
    local M = GL.GuildMap
    local heard = type(s.standingHeard) == "table" and s.standingHeard or {}
    for actor, theirs in pairs(s.standings) do
        if guid(actor) and type(theirs) == "table" and (actor == me or member(actor)) then
            for _, text in pairs(theirs) do
                local p = read(text)
                if p and not empty(p) then
                    p.actor, p.mine = actor, actor == me or nil
                    p.heard = actor == me or heard[actor] == true
                    p.player = p.mark or (M and M.MarkOf and M.MarkOf(actor)) or actor
                    p.suffered, p.dealt = decay(p.suffered, p.at, now) / 100, decay(p.dealt, p.at, now) / 100
                    if now - p.at > K.window then
                        p.deaths, p.kills, p.aggressions, p.week, p.provoked, p.packed, p.killers, p.topn = 0, 0, 0, 0, 0, 0, 0, 0
                    elseif now - p.at > 7 * DAY then
                        p.week = 0
                    end
                    list[#list + 1] = p
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        if a.actor ~= b.actor then return a.actor < b.actor end
        return a.key < b.key
    end)
    views.lines = { key = key, list = list }
    return list
end
-- The guild's lines added up, one entry a foreign guild, the heaviest threat first; how many
-- players share at least one line; and the fights against nobody's known guild.
-- One voice a player: ties and declared opinion are the player's (the latest said of their
-- characters), fights and groups add up across characters, and one player's fights weigh K.voice
-- at most (review of 28/11: a member alone must not start a war).
-- A voice comes from what the player decided, never from the fights (they would count twice):
-- the declared opinion first, else more friends than grudges or the reverse, else two groups.
-- threat: what was suffered, times 1 plus a half for each other player touched, up to K.breadth.
function V.Summary()
    local lines = V.Lines()
    if views.summary and views.summary.lines == lines then return views.summary.list, views.summary.players, views.summary.unknown end
    local guilds, list, players, sharing = {}, {}, {}, 0
    local unknown = { deaths = 0, aggressions = 0 }
    for _, p in ipairs(lines) do
        if not players[p.player] then
            players[p.player] = true
            sharing = sharing + 1
        end
        if p.unknown then
            unknown.deaths, unknown.aggressions = unknown.deaths + p.deaths, unknown.aggressions + p.aggressions
        else
            local g = guilds[p.key]
            if not g then
                g = { key = p.key, name = p.name, realm = p.realm, at = 0, alliance = 0, horde = 0, deaths = 0, kills = 0, aggressions = 0,
                    week = 0, provoked = 0, packed = 0, killers = 0, groups = 0, last = 0, since = 0, voices = {}, hurt = {}, paid = {},
                    maps = {}, hunters = {}, victims = {} }
                guilds[p.key] = g
                list[#list + 1] = g
            end
            if p.at > g.at then g.at, g.name, g.realm = p.at, p.name, p.realm end
            if p.faction == "A" then g.alliance = g.alliance + 1 end
            if p.faction == "H" then g.horde = g.horde + 1 end
            for _, field in ipairs({ "deaths", "kills", "aggressions", "week", "provoked", "packed", "killers", "groups" }) do
                g[field] = g[field] + p[field]
            end
            g.last = math.max(g.last, p.last)
            if p.since > 0 and (g.since == 0 or p.since < g.since) then g.since = p.since end
            g.hurt[p.player] = (g.hurt[p.player] or 0) + p.suffered
            g.paid[p.player] = (g.paid[p.player] or 0) + p.dealt
            -- Who of ours they hurt: the facts are named (plan of 28/11), the voices are not.
            if p.deaths + p.aggressions > 0 then g.victims[p.actor] = { deaths = p.deaths, aggressions = p.aggressions, mine = p.mine } end
            if p.map > 0 then g.maps[p.map] = (g.maps[p.map] or 0) + p.deaths + p.aggressions end
            if p.top then g.hunters[p.top] = (g.hunters[p.top] or 0) + p.topn end
            local voice = g.voices[p.player]
            if not voice then
                voice = { at = 0, friends = 0, grudges = 0, vote = "-", groups = 0 }
                g.voices[p.player] = voice
            end
            voice.groups = voice.groups + p.groups
            if p.mine then voice.mine = true end
            if p.heard then voice.heard = true end
            if p.at > voice.at then voice.at, voice.friends, voice.grudges, voice.vote = p.at, p.friends, p.grudges, p.vote end
        end
    end
    for _, g in ipairs(list) do
        g.faction = g.alliance > g.horde and "Alliance" or g.horde > g.alliance and "Horde" or nil
        g.members, g.touched, g.friends, g.grudges, g.pour, g.contre, g.suffered, g.dealt = 0, 0, 0, 0, 0, 0, 0, 0
        for _, voice in pairs(g.voices) do
            g.members = g.members + 1
            -- A player never heard speaking for itself: its fights count, it has no say ("sans avis").
            local side
            if voice.heard then
                g.friends, g.grudges = g.friends + voice.friends, g.grudges + voice.grudges
                side = voice.vote == "f" and "pour" or (voice.vote == "e" or voice.vote == "w") and "contre"
                    or voice.grudges > voice.friends and "contre" or voice.friends > voice.grudges and "pour"
                    or voice.grudges == 0 and voice.groups >= 2 and "pour" or nil
            end
            if side then g[side] = g[side] + 1 end
            if voice.mine then g.mine = side or "none" end
        end
        for _, weight in pairs(g.hurt) do
            if weight >= 0.05 then g.touched = g.touched + 1 end
            g.suffered = g.suffered + math.min(K.voice, weight)
        end
        for _, weight in pairs(g.paid) do g.dealt = g.dealt + math.min(K.voice, weight) end
        g.threat = g.suffered * (1 + 0.5 * math.max(0, math.min(K.breadth, g.touched) - 1))
        -- Who holds whom, 0 (they dominate) to 1 (we do); unsaid when too little happened.
        g.hold = g.suffered + g.dealt >= 0.5 and g.dealt / (g.suffered + g.dealt) or nil
        for map, n in pairs(g.maps) do
            if n > 0 and (not g.map or n > g.maps[g.map] or (n == g.maps[g.map] and map < g.map)) then g.map = map end
        end
        for id, n in pairs(g.hunters) do
            if n > 0 and (not g.hunter or n > g.hunterDeaths or (n == g.hunterDeaths and id < g.hunter)) then g.hunter, g.hunterDeaths = id, n end
        end
    end
    table.sort(list, function(a, b)
        if a.threat ~= b.threat then return a.threat > b.threat end
        if a.dealt ~= b.dealt then return a.dealt > b.dealt end
        return a.key < b.key
    end)
    views.summary = { lines = lines, list = list, players = sharing, unknown = unknown }
    return list, sharing, unknown
end
-- "/gl avis": the table in the chat, to measure in game before any page is drawn (owner's rule).
function V.Report(most)
    local L = GL.L
    -- With their verdict when the rules are loaded (GuildVerdicts.lua).
    local list, sharing = (V.Guilds or V.Summary)()
    if #list == 0 then
        GL.Print(L("Avis de guilde : aucun membre n’a encore partagé de position sur une guilde."))
        return 0
    end
    local own = 0
    for _, p in ipairs(V.Lines()) do if p.mine then own = own + 1 end end
    GL.Print(L("Avis de guilde : %d joueurs partagent, %d guildes connues, dont %d par vous."):format(sharing, #list, own))
    local plain = GL.UITheme and GL.UITheme.plain or tostring
    for i = 1, math.min(most or 12, #list) do
        local g = list[i]
        if g.verdict then
            GL.Print(("%s (%s) : %s"):format((plain(g.name)), L(V.States[g.verdict.state].label), V.Reason(g, g.verdict)))
        end
        GL.Print(L("%s : %d des nôtres touchés, %d morts, %d victoires, %d agressions en 30 j, menace %.1f.")
            :format((plain(g.name)), g.touched, g.deaths, g.kills, g.aggressions, g.threat))
        GL.Print(L("    Liens : %d amis, %d rancunes, %d groupes. Voix : %d pour, %d contre, sur %d joueurs.")
            :format(g.friends, g.grudges, g.groups, g.pour, g.contre, g.members))
    end
    return #list
end
