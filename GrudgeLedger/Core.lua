-- Grudge Ledger: shared identities, relationships and persistent history.
-- Identity/saved-variable approach informed by Worth Remembering (Kyle, GPL-3.0).
local ADDON, private = ...
GrudgeLedger = { errors = {}, icon = "Interface\\AddOns\\GrudgeLedger\\Media\\JournalMedallion",
    minimapIcon = "Interface\\AddOns\\GrudgeLedger\\Media\\LedgerBook" }
local GL = GrudgeLedger
local translations = private and private.translations
local function L(source)
    return translations and translations[source] or source
end
GL.L = L
local listeners = {}
local guildSightings = {}
local deletedGuildSightings = {}
local traceLast = {}
local observations, observationCount = {}, 0
-- GL.RecordSeen's memory, by identity key: the stamp of the last write of the player, its moment,
-- and the moment of the last write that counted an encounter with that same stamp.
local seenStamps, seenAt, seenVisibleAt, seenCount = {}, {}, {}, 0
local guildStatistics
local journalIndex, journalSorted, personalStatistics
local breakdownStatistics = {}
local socialTotals = setmetatable({}, { __mode = "k" })
local lastInteraction = setmetatable({}, { __mode = "k" })
local openingProofs = setmetatable({}, { __mode = "k" })
local defaults = {
    markers = true, nameColor = false, friendAlerts = true, enemyAlerts = true, indirectAlerts = false, guildSightings = true,
    grudgeAggression = 2, grudgeDeath = 5, grudgeVictory = 5,
    sounds = true, alertCooldown = 180, iconSize = 20, pvpTracking = true, zoneTime = false,
    groupTracking = true, socialTracking = true, tradeTracking = false, minimapAngle = 225, readableFont = false,
    quickGestures = true, detectionLog = true, partyWarnings = false, tagReminders = true, chatBadges = false, compactTooltips = false,
    listSort = "recent", listDetail = "seen", readingScale = 1, compactMode = false, guideSeen = false,
    -- Friends (0.64.0): your fights and calls for help told to your friends who run the addon, and theirs to you.
    friendSharing = true, friendNews = true,
    -- An enemy player targets you, then casts (0.66.0, Threats.lua).
    targetAlerts = true,
}
local listSorts = { recent = true, name = true, reputation = true, kills = true, deaths = true, encounters = true }
local listDetails = { seen = true, identity = true, guild = true, pvp = true, notes = true }
local function invalidateJournal()
    journalIndex, journalSorted, personalStatistics, breakdownStatistics = nil, nil, nil, {}
    -- The guild rankings read the same relations (weights, guildmates' opinions, assists): audit 24/11.
    guildStatistics = nil
end

function GL.Clean(value, kind)
    -- Nothing, or the wrong type, gives nil whatever issecretvalue says: answered before asking it
    -- (four values per GL.Safe call, most of them nil). type() only: a secret value cannot be
    -- compared, not even with nil (review 13/12, rule of DossierInspect.lua).
    local t = type(value)
    if t == "nil" or (kind and t ~= kind) then return nil end
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then return nil end
    end
    return value
end

function GL.Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return GL.Clean(a), GL.Clean(b), GL.Clean(c), GL.Clean(d) end
end

GL.version = GL.Safe(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata, ADDON or "GrudgeLedger", "Version") or "?"

function GL.IsPvPInstance()
    local _, kind = GL.Safe(IsInInstance)
    return kind == "pvp" or kind == "arena"
end

function GL.Now() return GL.Safe(GetServerTime) or GL.Safe(time) or 0 end
function GL.Where() return GL.Clean(GL.Safe(GetRealZoneText), "string") or GL.Clean(GL.Safe(GetZoneText), "string") or "?" end
function GL.Print(message)
    local chat = DEFAULT_CHAT_FRAME or ChatFrame1
    if chat then chat:AddMessage("|cffe4bc67[Grudge Ledger]|r " .. tostring(message)) end
end
-- The errors of the session, and the last twenty kept from one session to the next (0.61.0) for
-- the report of /gl debug: a player who opens a ticket can paste what went wrong, even days later.
function GL.Debug(message)
    local text = tostring(message)
    GL.errors[#GL.errors + 1] = { time = GL.Now(), text = text }
    if #GL.errors > 30 then table.remove(GL.errors, 1) end
    if type(GL.db) ~= "table" then return end
    GL.db.errorLog = type(GL.db.errorLog) == "table" and GL.db.errorLog or {}
    local log, short = GL.db.errorLog, text:sub(1, 400)
    local last = log[#log]
    if type(last) == "table" and last.text == short then
        last.count, last.time = (tonumber(last.count) or 1) + 1, GL.Now()
    else
        log[#log + 1] = { time = GL.Now(), version = GL.version, text = short, count = 1 }
    end
    while #log > 20 do table.remove(log, 1) end
end
-- A Lua error raised in the addon's own code (a click, a page) is noted too. The game's own error
-- handling goes on exactly as before: this only listens.
if type(geterrorhandler) == "function" and type(seterrorhandler) == "function" then
    local previous = geterrorhandler()
    seterrorhandler(function(message, ...)
        local text = tostring(message)
        if text:find("GrudgeLedger", 1, true) then pcall(GL.Debug, text) end
        if type(previous) == "function" then return previous(message, ...) end
    end)
end
local traceReasons = {
    observed = "Identité reçue", unreadable = "Identité absente ou non lisible", unknown = "Aucun avis connu",
    neutral = "Neutre : pas d'alerte", grouped = "Ami dans le groupe", present = "Ami déjà présent ou visibilité non confirmée",
    disabled = "Alerte désactivée", cooldown = "Délai entre alertes", priority = "Alerte plus prioritaire affichée",
    burst = "Regroupé avec l'alerte de guilde", shown = "Fenêtre affichée", protected = "Marqueur : cadre protégé",
    indirect = "Signal indirect affiché", unseen = "Blessé sans adversaire visible : ciblez-le ou affichez les barres ennemies",
}
local traceSources = { target = "target", mouseover = "mouseover", focus = "focus", say = "parole", yell = "cri",
    partyTarget = "cible du groupe" }
function GL.Trace(code, identity, unit)
    if not GL.db or not GL.Settings().detectionLog or not traceReasons[code] then return end
    local record = identity and GL.Get(identity)
    local key = record and record.key
    local source = type(unit) == "string" and (unit:match("^nameplate%d+$") and "nameplate" or traceSources[unit]) or "autre"
    local token = code .. ":" .. (key or "inconnu") .. ":" .. source
    local now = GL.Now()
    if traceLast[token] and now >= traceLast[token] and now - traceLast[token] < 30 then return end
    for k, at in pairs(traceLast) do if now - at >= 30 or now < at then traceLast[k] = nil end end
    traceLast[token] = now
    -- ponytail: bounded local evidence, never a complete world scan or exported personal data.
    GL.db.detectionLog = type(GL.db.detectionLog) == "table" and GL.db.detectionLog or {}
    local log = GL.db.detectionLog
    log[#log + 1] = { time = now, code = code, key = key, source = source }
    while #log > 200 do table.remove(log, 1) end
end
function GL.DetectionReport(private)
    local lines, aliases, count = { L("\nDétections : 200 dernières décisions, répétitions espacées de 30 s.") }, {}, 0
    for _, event in ipairs(GL.db.detectionLog or {}) do
        if traceReasons[event.code] then
            local who = L("identité inconnue")
            if event.key then
                if not aliases[event.key] then count = count + 1 aliases[event.key] = L("joueur #") .. count end
                local record = private and GL.Get(event.key)
                who = record and (record.fullName or record.name):gsub("|", "||") or aliases[event.key]
            end
            lines[#lines + 1] = date("%d/%m %H:%M:%S", event.time) .. " · " .. who .. " · " .. L(event.source) .. " · " .. L(traceReasons[event.code])
        end
    end
    local probe = GL.db.minimapProbe
    lines[#lines + 1] = L("\nRadar minimap : expérimental, non activé.")
    if probe then lines[#lines + 1] = L("Dernier test : ") .. (GL.ProbeResultText and GL.ProbeResultText(probe.result) or L(probe.result)) .. " (build " .. L(probe.build) .. ")"
    else lines[#lines + 1] = L("Aucun résultat de test sauvegardé.") end
    if GL.DruidRadarReport then lines[#lines + 1] = GL.DruidRadarReport() end
    return table.concat(lines, "\n")
end
function GL.ClearDetectionLog() GL.db.detectionLog, traceLast = {}, {} end
function GL.On(event, fn)
    listeners[event] = listeners[event] or {}
    table.insert(listeners[event], fn)
end
function GL.Emit(event, ...)
    if event == "CHANGED" then
        invalidateJournal()
        if select(2, ...) == "tags" then guildStatistics = nil end
    end
    for _, fn in ipairs(listeners[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then GL.Debug(event .. ": " .. tostring(err)) end
    end
end

-- Lua's %c and %s use the Windows byte locale and can match half an accented letter.
function GL.ContainsControlOrMarkup(value)
    return value:find("[|%z\1-\31\127]") ~= nil or value:find("\194[\128-\159]") ~= nil
end
function GL.ValidLevel(value)
    local n = GL.Clean(value, "number")
    return n and n >= 1 and n <= 1000 and n == math.floor(n) and n or nil
end
local function cleanName(value)
    value = GL.Clean(value, "string")
    if not value or #value > 160 or GL.ContainsControlOrMarkup(value) then return nil end
    value = value:match("^ *(.-) *$")
    return value ~= "" and value or nil
end

-- Forever writes one character several ways (0.64.2): "First Last" in the guild list, "First-Last" in
-- links and some messages, and either with the realm behind, whose name a client may not even know
-- of itself. One key for all of them: the realm never counts, the two names always do.
local function ownRealm()
    local name = GL.Clean(GL.Safe(GetNormalizedRealmName), "string")
    if not name or name == "" then name = GL.Clean(GL.Safe(GetRealmName), "string") or "" end
    return (name:gsub("[%s%-']", "")):lower()
end
-- The name without its realm. A lone "First-Last" keeps its second half, unless it is a realm.
local function withoutRealm(name)
    local full = name:match("^([^%s%-]+%s+[^%s%-]+)%-")
    if full then return full end
    local character, server = name:match("^(.+)%-([^%-]+)$")
    if not character then return name end
    local plain = (server:gsub("[%s']", "")):lower()
    if character:find("[%s%-]") or plain:find("^camwow%a+%d+realm") or plain == ownRealm() then return character end
    return name
end
function GL.NameKey(name)
    if type(name) ~= "string" or #name > 160 then return nil end
    name = withoutRealm(name:match("^%s*(.-)%s*$") or ""):lower():gsub("[%s%-]+", " ")
    return name ~= "" and name or nil
end
-- The two names of a character, from any of those writings; the second is nil when there is one name.
function GL.SplitName(name)
    local bare = withoutRealm(name)
    local first, last = bare:match("^([^%s%-]+)[%s%-]+(.+)$")
    return first or bare, last
end
-- Two writings of one character, when one may hold the first name alone (0.64.2): for a comparison where
-- the GUID already says who it is.
function GL.NamesAgree(a, b)
    a, b = GL.NameKey(a), GL.NameKey(b)
    if not a or not b then return false end
    return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
local function playerGUID(value)
    local guid = GL.Clean(value, "string")
    return guid and guid:match("^Player%-%w") and #guid <= 128 and guid or nil
end
-- The cleaned parts of an identity, without the table: GL.Identity compares them with the identity
-- it already holds before building a new one.
local function identityParts(name, surname, guid)
    name, surname, guid = cleanName(name), cleanName(surname), playerGUID(guid)
    if not name then return nil end
    if not surname then
        local first, last = name:match("^([^ ]+) +(.+)$")
        if last then name, surname = first, last end
    end
    -- ponytail: an unknown surname without a GUID is ambiguous on Forever; wait for a live identity.
    if not guid and not surname then return nil end
    local fullName = name .. (surname and " " .. surname or "")
    local alias = surname and ("name:" .. fullName:lower()) or nil
    return name, surname, guid, fullName, alias
end
function GL.IdentityFromName(name, surname, guid)
    local fullName, alias
    name, surname, guid, fullName, alias = identityParts(name, surname, guid)
    if not name then return nil end
    local identity = { key = guid and ("guid:" .. guid) or alias, guid = guid, name = name,
        surname = surname, fullName = fullName, alias = alias }
    local seen = guid and guildSightings[guid]
    if seen and GL.Now() - seen.time <= 60 then
        identity.guild, identity.realm, identity.guildSeenAt = seen.guild, seen.realm, seen.time
    end
    return identity
end

-- What the game says of a unit, read into one reused table. When it all matches the identity
-- last built through that token, that identity is returned again (only the moment the
-- guild was seen moves): each look at a player in sight used to build three tables, four times a
-- second for every name plate (measured 13/12: two thirds of the addon's garbage in a fight).
local fresh = {}
-- The identity last built through each unit token (target, mouseover, nameplate3...): one player is
-- often seen through two tokens at once. Keyed by the game's tokens only, never by players.
local heldIdentities = {}
local identityFields = { "key", "guid", "name", "surname", "fullName", "alias", "unit", "class", "className",
    "race", "raceName", "raceID", "sex", "faction", "level", "guildKnown", "guild", "realm" }
function GL.Identity(unit, reuseObservation)
    unit = GL.Clean(unit, "string")
    if not unit or not GL.Safe(UnitExists, unit) or not GL.Safe(UnitIsPlayer, unit) then return nil end
    if GL.Safe(UnitIsUnit, unit, "player") then return nil end
    local guid = GL.Clean(GL.Safe(UnitGUID, unit), "string")
    local mine = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if guid and mine and guid == mine then return nil end
    local now = GL.Clean(GL.Safe(GetTime), "number")
    if now and not (now >= 0 and now < math.huge) then now = nil end
    local cached = guid and observations[guid]
    -- ponytail: polling shares metadata for at most 0.5 s, keyed by live GUID
    -- (unit tokens are recycled). Events/actions read fresh; combat state is never cached.
    if reuseObservation and cached and now and now >= cached.time and now - cached.time < 0.5 then
        return cached.identity
    end
    local name, surname, cleanGUID, fullName, alias
    name, surname = GL.Safe(UnitName, unit)
    name, surname, cleanGUID, fullName, alias = identityParts(name, surname, guid)
    if not name then
        if cached then observations[guid], observationCount = nil, observationCount - 1 end
        heldIdentities[unit] = nil
        return nil
    end
    fresh.key, fresh.guid, fresh.name, fresh.surname = cleanGUID and ("guid:" .. cleanGUID) or alias, cleanGUID, name, surname
    fresh.fullName, fresh.alias, fresh.unit = fullName, alias, unit
    local guildSeenAt
    local seen = cleanGUID and guildSightings[cleanGUID]
    if seen and GL.Now() - seen.time <= 60 then
        fresh.guild, fresh.realm, guildSeenAt = seen.guild, seen.realm, seen.time
    else
        fresh.guild, fresh.realm = nil, nil
    end
    local className, class = GL.Safe(UnitClass, unit)
    fresh.class, fresh.className = cleanName(class), cleanName(className)
    local raceName, race, raceID = GL.Safe(UnitRace, unit)
    fresh.race, fresh.raceName = cleanName(race), cleanName(raceName)
    fresh.raceID = raceID
    local sex = GL.Safe(UnitSex, unit)
    fresh.sex = (sex == 2 or sex == 3) and sex or nil
    fresh.faction = GL.Clean(GL.Safe(UnitFactionGroup, unit), "string")
    fresh.level = GL.ValidLevel(GL.Safe(UnitLevel, unit))
    fresh.guildKnown = nil
    if type(GetGuildInfo) == "function" then
        local ok, guild, rank, rankIndex, guildRealm = pcall(GetGuildInfo, unit)
        guild = ok and cleanName(guild) or nil
        if guild then
            fresh.guildKnown = true
            fresh.guild, guildSeenAt = guild, GL.Now()
            fresh.realm = cleanName(guildRealm) or cleanName(GL.Safe(GetRealmName))
            if guid then
                -- ponytail: retain only 256 recent guild observations, for 60 seconds.
                -- This recovers recap-only attackers without adding bystanders to the journal.
                local sighting = guildSightings[guid]
                if not sighting then
                    local count, oldest, oldestTime = 0, nil, math.huge
                    for key, kept in pairs(guildSightings) do
                        if guildSeenAt - kept.time > 60 then guildSightings[key] = nil
                        else
                            count = count + 1
                            if kept.time < oldestTime then oldest, oldestTime = key, kept.time end
                        end
                    end
                    if count >= 256 then guildSightings[oldest] = nil end
                    sighting = {}
                    guildSightings[guid] = sighting
                end
                sighting.guild, sighting.realm, sighting.time = guild, fresh.realm, guildSeenAt
            end
        end
        -- An empty/secret reply is not proof that a known player left their guild.
    end
    local identity = heldIdentities[unit]
    if identity then
        for i = 1, #identityFields do
            local field = identityFields[i]
            if identity[field] ~= fresh[field] then identity = nil break end
        end
    end
    if identity then
        identity.guildSeenAt = guildSeenAt
    else
        identity = { key = fresh.key, guid = fresh.guid, name = fresh.name, surname = fresh.surname,
            fullName = fresh.fullName, alias = fresh.alias, unit = fresh.unit, class = fresh.class,
            className = fresh.className, race = fresh.race, raceName = fresh.raceName, raceID = fresh.raceID,
            sex = fresh.sex, faction = fresh.faction, level = fresh.level, guildKnown = fresh.guildKnown,
            guild = fresh.guild, realm = fresh.realm, guildSeenAt = guildSeenAt }
        heldIdentities[unit] = identity
    end
    if now and identity.guid then
        -- Bounded session cache: a crowded zone cannot retain every passer-by.
        if not observations[guid] then
            if observationCount >= 256 then observations, observationCount = {}, 0 end
            observationCount = observationCount + 1
            observations[guid] = { time = now, identity = identity }
        else
            observations[guid].time, observations[guid].identity = now, identity
        end
    end
    return identity
end

local function scoreRelation(score)
    return score > 0 and "friend" or score <= -10 and "enemy" or score < 0 and "warning" or "neutral"
end
-- Aggressions you provoked: the fight's opening shows that you hit first, so his damage was a reply.
local provokedCache = setmetatable({}, { __mode = "k" })
local function isReply(e)
    local combat = type(e) == "table" and e.kind == "aggression" and not e.voided and e.voidReason ~= "battleground" and e.combat
    return type(combat) == "table" and combat.opener == "player"
end
local function provoked(record)
    local events, total = record.history or {}, record.pvp and record.pvp.aggressions or 0
    local cached, count = provokedCache[record], #events
    -- New events are appended: only the tail is read. Any other change (correction, merge) rereads all.
    local same = cached and cached.total <= total and cached.count <= count
        and cached.first == events[1] and cached.last == events[cached.count]
    if same and cached.count == count and cached.total == total then return math.min(cached.n, total) end
    local n, from = 0, 1
    if same then n, from = cached.n, cached.count + 1 end
    for i = from, count do if isReply(events[i]) then n = n + 1 end end
    provokedCache[record] = { count = count, total = total, n = n, first = events[1], last = events[count] }
    return math.min(n, total)
end
GL.ProvokedAggressions = provoked
-- The player chooses what an aggression, a death and a victory weigh (settings, 0 to 10). Since
-- 0.42.0 the default is "a life for a life": a death costs 5 and a victory repays 5, so one revenge
-- settles one death; an aggression costs 2. A reply to your own attack weighs 1 at most.
local function weights()
    local settings = GL.db and GL.db.settings or defaults
    local aggression = type(settings.grudgeAggression) == "number" and settings.grudgeAggression or defaults.grudgeAggression
    local death = type(settings.grudgeDeath) == "number" and settings.grudgeDeath or defaults.grudgeDeath
    local victory = type(settings.grudgeVictory) == "number" and settings.grudgeVictory or defaults.grudgeVictory
    return aggression, math.min(1, aggression), death, victory
end
-- "2 agressions × −5  ·  2 morts × −5": the automatic balance with today's weights.
function GL.BalanceFormula(record)
    local pvp = type(record) == "table" and record.pvp or {}
    local replies = type(record) == "table" and provoked(record) or 0
    local terms = {}
    local function term(n, one, many, weight)
        if n > 0 then terms[#terms + 1] = n .. " " .. L(n > 1 and many or one) .. " × " .. weight end
    end
    local aggression, reply, death, victory = weights()
    term((pvp.aggressions or 0) - replies, "agression", "agressions", "−" .. aggression)
    term(replies, "riposte", "ripostes", "−" .. reply)
    term(pvp.deaths or 0, "mort", "morts", "−" .. death)
    term(pvp.kills or 0, "victoire", "victoires", "+" .. victory)
    return table.concat(terms, "  ·  ")
end
-- A fight's report and builds as saved. FightStore.lua replaces both with readers that also open the
-- packed form of older fights (0.70.0).
function GL.FightReport(event)
    local report = type(event) == "table" and event.report
    return type(report) == "table" and report or nil
end
function GL.FightBuild(event)
    local build = type(event) == "table" and event.build
    return type(build) == "table" and build or nil
end
-- The blow-by-blow of a fight (0.64.2). Without a combat log the live list holds your own casts only:
-- a death is told by the client's recap, which holds the blows you received.
function GL.ReportRows(event)
    local report = GL.FightReport(event)
    local live = report and type(report.live) == "table" and report.live
    local recap = report and type(report.recap) == "table" and report.recap
    if live and recap and event.kind == "death" then
        for _, hit in ipairs(live) do
            if type(hit) == "table" and hit.dst == event.actorGUID and hit.kind ~= "SPELL_CAST_SUCCESS" then return live, "live" end
        end
        return recap, "recap"
    end
    if live then return live, "live" end
    if recap then return recap, "recap" end
end
-- What each fact weighs in the automatic balance.
function GL.AutomaticBalance(record)
    -- Histories remain authoritative and untouched. Replay only new entries;
    -- normalization/merges discard this session-only subtotal before replaying.
    local events = record.history or {}
    local cached = socialTotals[record]
    if not cached or cached.history ~= events or cached.count > #events then
        cached = { history = events, count = 0, total = 0 }
        socialTotals[record] = cached
    end
    local social = cached.total
    for i = cached.count + 1, #events do
        local event = events[i]
        if type(event) == "table" and event.kind == "reputation" and event.source == "emote" then
            local delta = GL.Clean(event.delta, "number")
            if delta and delta == delta and math.abs(delta) < math.huge then social = social + delta end
        end
    end
    cached.total, cached.count = social, #events
    local pvp = record.pvp
    local replies = provoked(record)
    -- An aggression weighs from the first hit, a death weighs more on top of it, a victory repays.
    -- His reply to an attack you opened weighs only -1.
    local AGGRESSION, PROVOKED, DEATH, VICTORY = weights()
    local balance = VICTORY * (pvp.kills or 0)
        - DEATH * (pvp.deaths or 0)
        - AGGRESSION * ((pvp.aggressions or 0) - replies)
        - PROVOKED * replies
    -- Friendly gestures cannot conceal an unsettled attack; victories repay one point at a
    -- time but cannot make an opponent a friend, and an aggressor stays an enemy (below).
    local score = balance < 0 and math.min(0, social) + balance
        or social < 0 and math.min(0, social + balance) or social
    return math.max(-100, math.min(100, score)), balance, social
end
local function refreshReputation(record)
    if record.reaction and record.reactionSource ~= "emote" and record.reactionSource ~= "automatic" then return end
    record.reputation = GL.AutomaticBalance(record)
    if record.reactionSource == "emote" or record.reactionSource == "automatic" then record.reaction = scoreRelation(record.reputation) end
end
local interactionKinds = {kill=true, death=true, aggression=true, grouped=true, group=true,
    reaction=true, reputation=true, trade=true, note=true, honor=true, opening=true, assist=true}
local function interactionTime(value, now)
    return type(value) == "number" and value > 0 and value <= now and value or 0
end
local function rebuildInteraction(record)
    local now = GL.Now()
    local at = interactionTime(record.lastDirectEncounterAt, now)
    for _, e in ipairs(record.history) do
        if type(e) == "table" and interactionKinds[e.kind] and not e.voided and e.voidReason ~= "battleground" then
            at = math.max(at, interactionTime(e.time, now))
        end
    end
    for _, note in ipairs(record.notes) do
        if type(note) == "table" then at = math.max(at, interactionTime(note.time, now), interactionTime(note.updatedAt, now)) end
    end
    lastInteraction[record] = at
end
local function normalize(record)
    openingProofs[record] = nil
    socialTotals[record] = nil
    record.notes = type(record.notes) == "table" and record.notes or {}
    record.history = type(record.history) == "table" and record.history or {}
    for i = #record.history, 1, -1 do
        if type(record.history[i]) ~= "table" then table.remove(record.history, i) end
    end
    local seen = GL.Clean(record.lastEncounterAt, "number")
    record.lastEncounterAt = seen and seen >= 0 and seen < math.huge and seen or nil
    record.lastEncounterZone = record.lastEncounterAt and cleanName(record.lastEncounterZone) or nil
    record.lastEncounterSubzone = record.lastEncounterAt and cleanName(record.lastEncounterSubzone) or nil
    if record.encounters ~= nil then
        local e = type(record.encounters) == "table" and record.encounters or {}
        local function nonnegative(value, fallback)
            return type(value) == "number" and value >= 0 and value < math.huge and math.floor(value) or fallback
        end
        e.count, e.since = nonnegative(e.count, 0), nonnegative(e.since, GL.Now())
        e.seen = type(e.seen) == "table" and e.seen or {}
        for character, at in pairs(e.seen) do
            if type(character) ~= "string" or not nonnegative(at) then
                e.seen[character] = nil
            elseif at > (record.lastEncounterAt or 0) then
                -- Older versions saved the sighting time per character, without a location.
                record.lastEncounterAt, record.lastEncounterZone, record.lastEncounterSubzone = at, nil, nil
            end
        end
        record.encounters = e
    end
    -- Older journals kept the last real sighting, without a separate visit start.
    local visit = interactionTime(record.lastDirectEncounterAt or record.lastEncounterAt, GL.Now())
    record.lastDirectEncounterAt = visit > 0 and visit or nil
    rebuildInteraction(record)
    if record.reaction and not record.reactionSource then
        record.reactionSource = "manual"
        for i = #record.history, 1, -1 do
            local event = record.history[i]
            if type(event) == "table" and event.kind == "reaction" then
                record.reaction, record.reactionSource = event.reaction, event.source == "automatic" and "automatic" or "manual"
                break
            elseif type(event) == "table" and event.kind == "reputation" then
                if event.source == "emote" then record.reactionSource = "emote"
                else
                    local score = GL.Clean(event.reputation, "number")
                    if score then record.reaction = score > 0 and "friend" or score <= -10 and "enemy" or score < 0 and "warning" or "neutral" end
                    record.reactionSource = "manual"
                    break
                end
            end
        end
    end
    if record.reaction == "neutral" and record.reactionSource == "manual" then
        -- Old Neutral buttons erased the displayed score and pinned it at zero.
        -- Restore automatic calculation, but keep a genuine zero reached by +/-.
        local manualScore = false
        for i = #record.history, 1, -1 do
            local event = record.history[i]
            if type(event) == "table" then
                if event.kind == "reaction" then break end
                if event.kind == "reputation" and event.source ~= "emote" then manualScore = true break end
            end
        end
        if not manualScore then record.reactionSource = "automatic" end
    end
    record.pvp = type(record.pvp) == "table" and record.pvp or {}
    for _, field in ipairs({ "kills", "deaths", "aggressions" }) do
        record.pvp[field] = tonumber(record.pvp[field]) or 0
    end
    record.groupCount = tonumber(record.groupCount) or 0
    refreshReputation(record)
    return record
end

function GL.Get(identity)
    if not GL.db then return nil end
    local key = type(identity) == "table" and identity.key or identity
    if type(key) ~= "string" then return nil end
    local record = GL.db.players[key]
    local alias = type(identity) == "table" and identity.alias or key
    if not record and alias and GL.db.aliases[alias] then record = GL.db.players[GL.db.aliases[alias]] end
    if record and type(identity) == "table" and identity.guid and record.guid and identity.guid ~= record.guid then return nil end
    return record
end

local function merge(provisional, record)
    openingProofs[record] = nil
    if GL.MergeTags then GL.MergeTags(provisional, record) end
    invalidateJournal()
    guildStatistics, socialTotals[record] = nil, nil
    if (provisional.lastEncounterAt or 0) > (record.lastEncounterAt or 0) then
        record.lastEncounterAt, record.lastEncounterZone, record.lastEncounterSubzone =
            provisional.lastEncounterAt, provisional.lastEncounterZone, provisional.lastEncounterSubzone
    end
    if (provisional.lastDirectEncounterAt or 0) > (record.lastDirectEncounterAt or 0) then record.lastDirectEncounterAt = provisional.lastDirectEncounterAt end
    lastInteraction[record] = math.max(lastInteraction[record] or 0, lastInteraction[provisional] or 0)
    if provisional.encounters then
        record.encounters = record.encounters or { count = 0, seen = {}, since = GL.Now() }
        local a, b = record.encounters, provisional.encounters
        -- ponytail: merge totals and the latest shared encounter; older visits have
        -- no individual IDs. Exact historical overlap would require a visit ledger.
        a.count = a.count + b.count
        a.since = math.min(a.since, b.since)
        for character, seen in pairs(b.seen) do
            if a.seen[character] and math.abs(a.seen[character] - seen) <= 600 then a.count = math.max(1, a.count - 1) end
            a.seen[character] = math.max(a.seen[character] or 0, seen)
        end
    end
    record.level = GL.ValidLevel(record.level) or GL.ValidLevel(provisional.level)
    if not record.armorySnapshot then record.armorySnapshot = provisional.armorySnapshot end
    if provisional.guild and (not record.guild or (provisional.guildSeenAt or 0) > (record.guildSeenAt or 0)) then
        record.guild, record.realm, record.guildSeenAt = provisional.guild, provisional.realm, provisional.guildSeenAt
    end
    for _, field in ipairs({ "class", "race" }) do
        if record[field] == nil and provisional[field] ~= nil then
            record[field], record[field .. "Name"] = provisional[field], provisional[field .. "Name"]
        elseif record[field] == provisional[field] and record[field .. "Name"] == nil then
            record[field .. "Name"] = provisional[field .. "Name"]
        end
    end
    if record.race and record.race == provisional.race then record.raceID = record.raceID or provisional.raceID end
    for _, field in ipairs({ "faction", "sex" }) do
        if record[field] == nil then record[field] = provisional[field] end
    end
    if type(provisional.friendPresence) == "table" then
        record.friendPresence = type(record.friendPresence) == "table" and record.friendPresence or {}
        for character, seen in pairs(provisional.friendPresence) do
            if type(character) == "string" and type(seen) == "number" and seen >= 0 and seen < math.huge then
                local previous = record.friendPresence[character]
                if type(previous) ~= "number" or not (previous >= seen and previous < math.huge) then
                    record.friendPresence[character] = seen
                end
            end
        end
    end
    if type(provisional.partyPresence) == "table" then
        record.partyPresence = type(record.partyPresence) == "table" and record.partyPresence or {}
        for character, visit in pairs(provisional.partyPresence) do
            if type(character) == "string" and type(visit) == "table" then
                local current = type(record.partyPresence[character]) == "table" and record.partyPresence[character] or {}
                for _, field in ipairs({ "seenAt", "attemptAt" }) do
                    local at = GL.Clean(visit[field], "number")
                    if at and at >= 0 and at < math.huge then
                        local previous = GL.Clean(current[field], "number")
                        current[field] = previous and previous >= at and previous < math.huge and previous or at
                    end
                end
                record.partyPresence[character] = current
            end
        end
    end
    for _, note in ipairs(provisional.notes or {}) do table.insert(record.notes, note) end
    local seen = {}
    local fields = {death="deaths", kill="kills", aggression="aggressions"}
    for _, event in ipairs(record.history) do
        if fields[event.kind] and event.eventId then seen[event.eventId] = event end
    end
    for _, event in ipairs(provisional.history or {}) do
        local field = fields[event.kind]
        local existing = field and seen[event.eventId]
        if existing and existing.kind == event.kind then
            if not event.voided then provisional.pvp[field] = math.max(0, provisional.pvp[field] - 1) end
            if event.voided and not existing.voided then
                for key, value in pairs(event) do existing[key] = value end
                record.pvp[field] = math.max(0, record.pvp[field] - 1)
            end
        else
            table.insert(record.history, event)
            if field and event.eventId then seen[event.eventId] = event end
        end
    end
    for _, field in ipairs({ "kills", "deaths", "aggressions" }) do
        record.pvp[field] = record.pvp[field] + (provisional.pvp[field] or 0)
    end
    if not record.reaction or ((record.reactionSource == "emote" or record.reactionSource == "automatic")
        and provisional.reaction and provisional.reactionSource == "manual") then
        record.reaction, record.reactionSource, record.reputation = provisional.reaction, provisional.reactionSource, provisional.reputation
    end
    record.reputation = record.reputation or provisional.reputation
    record.groupCount = record.groupCount + (provisional.groupCount or 0)
    -- Duels and assists are counted on the sheet as well as told in its history (audit 24/11).
    if type(provisional.duels) == "table" then
        record.duels = type(record.duels) == "table" and record.duels or { wins = 0, losses = 0 }
        for _, field in ipairs({ "wins", "losses" }) do
            record.duels[field] = (tonumber(record.duels[field]) or 0) + math.max(0, tonumber(provisional.duels[field]) or 0)
        end
    end
    local assists = (tonumber(record.assists) or 0) + math.max(0, tonumber(provisional.assists) or 0)
    record.assists = assists > 0 and assists or record.assists
    if (provisional.firstSeen or math.huge) <= (record.firstSeen or math.huge) then
        record.creatorGUID, record.creatorName, record.creatorAccount = provisional.creatorGUID, provisional.creatorName, provisional.creatorAccount
    end
    record.firstSeen = math.min(record.firstSeen or GL.Now(), provisional.firstSeen or GL.Now())
    -- A damaged saved time (a string) must not stop the merge halfway (audit 24/11).
    table.sort(record.notes, function(a, b) return (tonumber(a.time) or 0) < (tonumber(b.time) or 0) end)
    table.sort(record.history, function(a, b) return (tonumber(a.time) or 0) < (tonumber(b.time) or 0) end)
    refreshReputation(record)
end

function GL.Author()
    if not GL.db then return end
    if not GL.db.authorAccount then
        GL.db.authorAccount = ("%04x%04x%04x%04x"):format(math.random(0,65535), math.random(0,65535),
            math.random(0,65535), math.random(0,65535))
    end
    local guid = playerGUID(GL.Safe(UnitGUID, "player"))
    if not guid then return nil,nil,GL.db.authorAccount end
    local name, surname = GL.Safe(UnitName, "player")
    local actor = GL.IdentityFromName(name, surname, guid)
    return guid, actor and actor.fullName or guid, GL.db.authorAccount
end

-- Whether a character is one of this account's (the book is the account's): the one playing, or any
-- character that opened this book (Core keeps their faction). Audit 24/11, the alts' family of bugs.
function GL.OwnCharacter(guid)
    if type(guid) ~= "string" or not GL.db then return false end
    if guid == GL.Safe(UnitGUID, "player") then return true end
    return type(GL.db.characterFactions) == "table" and GL.db.characterFactions[guid] ~= nil
end

local function indexAlias(alias, key)
    if not alias then return end
    local previous = GL.db.aliases[alias]
    if previous == nil or previous == alias then
        GL.db.aliases[alias] = key
    elseif previous ~= key and key ~= alias then
        GL.db.aliases[alias] = false -- two GUIDs, same display name: do not guess
        local name = alias:sub(6)
        GL.RequestArmory(key, name, key:match("^guid:(Player%-%d+%-%x+)$"))
        if type(previous) == "string" then GL.RequestArmory(previous, name, previous:match("^guid:(Player%-%d+%-%x+)$")) end
    end
end

function GL.RequestArmory(key, name, guid)
    local identity = GL.IdentityFromName(name, nil, guid)
    if not GL.db or not identity or not identity.surname or identity.key ~= key
        or (not guid and GL.db.aliases[key] == false) then return end
    local requests = GL.db.armoryRequests
    if type(requests) ~= "table" then requests = {}; GL.db.armoryRequests = requests end
    requests[key .. "|" .. identity.fullName:lower()] = GL.Now()
end

-- The game knows the class, race and sex of every player it has shown, from the GUID alone: a
-- killer who struck from out of sight, never targeted, still gets them on his sheet at once.
local raceFaction = { Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde" }
local function factsFromGUID(guid)
    if type(GetPlayerInfoByGUID) ~= "function" then return nil end
    local ok, className, class, raceName, race, sex = pcall(GetPlayerInfoByGUID, guid)
    if not ok or not cleanName(class) then return nil end
    return { className = GL.Clean(className), class = GL.Clean(class), raceName = GL.Clean(raceName),
        race = GL.Clean(race), sex = GL.Clean(sex) }
end
-- The same for a player only the guild met (owner, 04/12: the guild's enemies without a face). The
-- guild says who, never what they look like. The game may have to ask its server first: asked again
-- after 1, 3 and 7 seconds, then at the next look a minute later. PLAYER_FACTS when an answer came late.
local playerFacts, factsAsked = {}, {}
local FACTS_AGAIN = { 1, 2, 4 }
function GL.PlayerFacts(guid)
    guid = GL.Clean(guid, "string")
    if not guid or not guid:match("^Player%-%w+%-%w+$") or type(GetPlayerInfoByGUID) ~= "function" then return nil end
    if playerFacts[guid] then return playerFacts[guid] end
    local now = GL.Now()
    if factsAsked[guid] and now - factsAsked[guid] < 60 and now >= factsAsked[guid] then return nil end
    factsAsked[guid] = now
    local function ask()
        local found = factsFromGUID(guid)
        if not found then return nil end
        found.class, found.className = cleanName(found.class), cleanName(found.className)
        found.race, found.raceName = cleanName(found.race), cleanName(found.raceName)
        if found.sex ~= 2 and found.sex ~= 3 then found.sex = nil end
        found.faction = raceFaction[found.race]
        playerFacts[guid] = found
        return found
    end
    local function again(try)
        if not FACTS_AGAIN[try] or not (C_Timer and C_Timer.After) then return end
        C_Timer.After(FACTS_AGAIN[try], function()
            if ask() then GL.Emit("PLAYER_FACTS", guid) else again(try + 1) end
        end)
    end
    local found = ask()
    if not found then again(1) end
    return found
end

-- Reused by GL.Remember for its lookup, and the two fields it copies by name.
local lookup, classAndRace = {}, { "class", "race" }
function GL.Remember(identity, inspect)
    if not GL.db or type(identity) ~= "table" then return nil end
    -- The cleaned name, read into locals: every sighting passes here (no table built for it).
    local givenName, cleanSurname, cleanGUID, _, cleanAlias = identityParts(identity.name, identity.surname, identity.guid)
    if not givenName then return nil end
    local cleanKey = cleanGUID and ("guid:" .. cleanGUID) or cleanAlias
    if not cleanGUID and cleanAlias and GL.db.aliases[cleanAlias] == false then return nil end
    lookup.key, lookup.alias, lookup.guid = cleanKey, cleanAlias, cleanGUID
    local record = GL.Get(lookup)
    lookup.key, lookup.alias, lookup.guid = nil, nil, nil
    -- Whatever writes the sheet, the next sighting writes it again (GL.RecordSeen).
    if cleanKey and seenStamps[cleanKey] then seenStamps[cleanKey] = false end
    if record and seenStamps[record.key] then seenStamps[record.key] = false end
    local newIdentity = not record or not record.guid
    if record and cleanGUID and record.key ~= cleanKey and not record.guid then
        GL.db.players[record.key] = nil
        record.key = cleanKey
        GL.db.players[cleanKey] = record
    end
    if not record then
        local actor, name, account = GL.Author()
        record = normalize({key=cleanKey, firstSeen=GL.Now(), creatorGUID=actor, creatorName=name, creatorAccount=account})
        GL.db.players[cleanKey] = record
        guildStatistics = nil
    end
    if cleanGUID and cleanAlias then
        local provisional = GL.db.players[cleanAlias]
        if provisional and provisional ~= record and not provisional.guid then
            merge(normalize(provisional), record)
            GL.db.players[cleanAlias] = nil
        end
    end
    record.name = givenName
    if cleanSurname then record.surname = cleanSurname end
    if cleanGUID then record.guid = cleanGUID end
    record.fullName = record.name .. (record.surname and " " .. record.surname or "")
    local previousRace = record.race
    local known = identity
    if cleanGUID and not record.class and not cleanName(identity.class) then known = factsFromGUID(cleanGUID) or identity end
    for _, field in ipairs(classAndRace) do
        local value = cleanName(known[field])
        local name = cleanName(known[field .. "Name"])
        if value and value ~= record[field] then record[field], record[field .. "Name"] = value, nil end
        if name and (not record[field] or value == record[field]) then record[field .. "Name"] = name end
    end
    if previousRace ~= record.race then record.raceID = nil end
    local raceID = GL.Clean(identity.raceID, "number")
    if record.race and record.race == identity.race and raceID and raceID > 0 and raceID < math.huge and raceID == math.floor(raceID) then
        record.raceID = raceID
    end
    record.faction = cleanName(identity.faction) or record.faction or raceFaction[record.race]
    local sex = GL.Clean(identity.sex, "number") or GL.Clean(known.sex, "number")
    if sex == 2 or sex == 3 then record.sex = sex end
    record.level = GL.ValidLevel(identity.level) or GL.ValidLevel(record.level)
    local previousGuild, previousRealm = record.guild, record.realm
    record.realm = cleanName(identity.realm) or record.realm
    local guild = cleanName(identity.guild)
    if guild then
        record.guild, record.guildSeenAt = guild, GL.Clean(identity.guildSeenAt, "number")
            or (identity ~= record and GL.Now() or record.guildSeenAt)
    elseif identity.guildKnown then
        record.guild, record.guildSeenAt = nil, nil
        if record.guid then guildSightings[record.guid] = nil end
    end
    if record.guild ~= previousGuild or record.realm ~= previousRealm then guildStatistics = nil end
    -- A note, an opinion or a tag written from the book passes the sheet itself: it is not a sighting.
    -- It used to date the old level "seen now" and roll back a newer one (owner, 24/11).
    if identity ~= record or not record.lastSeen then
        record.lastSeen, record.lastZone = GL.Now(), GL.Where()
    end
    indexAlias(cleanAlias, record.key)
    if GrudgeLedgerArmory and (newIdentity or inspect) then GL.ArmoryProfile(record, true) end
    if newIdentity and cleanGUID and GL.GuildProfiles then GL.GuildProfiles.Observe(record) end
    if inspect and record.guid and GL.InspectDossierUnit then
        local unit = identity.unit
        if not unit or GL.Safe(UnitGUID, unit) ~= record.guid then unit = GL.VisiblePortraitUnit(record) end
        GL.InspectDossierUnit(unit, record.guid)
    end
    return record
end

-- A player in sight is written down once every five seconds, unless what the game shows of them
-- changed (audit 01/12: every known player in sight was written down twice a second, 40 to 50 KB of
-- garbage each time in a crowd). The encounter window is ten minutes: five seconds change nothing.
-- The tracker's own looks (no encounter counted) follow the same rule (13/12: they rewrote the sheet
-- of every player in sight four times a second, a third of the addon's time in a fight); a look of
-- either kind covers them. The zone is part of the stamp: a new zone is written down at once.
local function seenStamp(identity)
    -- Your character too: another character of the account meeting the player is its own encounter.
    -- One concatenation, no list to throw away (it runs for every player in sight).
    return tostring(GL.Safe(UnitGUID, "player")) .. "\1" .. tostring(identity.key) .. "\1" .. tostring(identity.name)
        .. "\1" .. tostring(identity.surname) .. "\1" .. tostring(identity.realm)
        .. "\1" .. tostring(identity.guild) .. "\1" .. tostring(identity.guildRealm) .. "\1" .. tostring(identity.level)
        .. "\1" .. tostring(identity.faction) .. "\1" .. tostring(identity.class) .. "\1" .. tostring(identity.raceName)
        .. "\1" .. tostring(GL.Where())
end
local function fresh5(at, now) return at and now >= at and now - at < 5 end
function GL.RecordSeen(identity, visible)
    if GL.IsPvPInstance() then return nil end
    local key = type(identity) == "table" and identity.key
    local stamp = key and seenStamp(identity)
    -- Skipped only when the last write of this player had the same stamp: a change and its undoing
    -- within five seconds are both written.
    local written
    if visible then written = seenVisibleAt[key] else written = seenAt[key] end
    if stamp and seenStamps[key] == stamp and fresh5(written, GL.Now()) then
        local known = GL.Get(identity)
        if known then return known end
    end
    local record = GL.RecordSeenNow(identity, visible)
    if stamp and record then
        if seenStamps[key] == nil then
            -- ponytail: 512 players written down recently; beyond, everyone is written down again.
            if seenCount >= 512 then seenStamps, seenAt, seenVisibleAt, seenCount = {}, {}, {}, 0 end
            seenCount = seenCount + 1
        end
        local now = GL.Now()
        if seenStamps[key] ~= stamp then seenVisibleAt[key] = nil end
        seenStamps[key], seenAt[key] = stamp, now
        if visible then seenVisibleAt[key] = now end
    end
    return record
end
function GL.RecordSeenNow(identity, visible)
    if GL.IsPvPInstance() then return nil end
    local record = GL.Get(identity)
    local rule = GL.GetGuildRule(identity)
    -- A guild rule can recreate a deleted contact while their nameplate is still visible.
    -- Use the journal's ten-minute absence window to treat the next visit as a new encounter.
    local last = identity and deletedGuildSightings[identity.key]
    if last then
        local now = GL.Now()
        if not record and now >= last and now - last <= 600 then
            deletedGuildSightings[identity.key] = now
            return nil
        end
        deletedGuildSightings[identity.key] = nil
    end
    if record or (rule and rule.reaction ~= "neutral") then record = GL.Remember(identity) end
    local me = visible and GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if record and me then
        -- ponytail: one encounter after >10 minutes without a public observation,
        -- not an exact distance/time-spent measurement. No invented historical visits.
        record.encounters = record.encounters or { count = 0, seen = {}, since = GL.Now() }
        local visits, now = record.encounters, GL.Now()
        local previous = visits.seen[me]
        local newVisit = not previous or now - previous > 600
        if newVisit then
            visits.count = visits.count + 1
            record.lastDirectEncounterAt = math.max(record.lastDirectEncounterAt or 0, now)
            lastInteraction[record] = math.max(lastInteraction[record] or 0, now)
        end
        visits.seen[me] = now
        -- Editing a note also calls Remember; only a public observation is a sighting.
        if record.lastEncounterAt ~= now or record.lastEncounterZone ~= record.lastZone then
            record.lastEncounterAt, record.lastEncounterZone = now, record.lastZone
            record.lastEncounterSubzone = cleanName(GL.Safe(GetSubZoneText))
        end
        if newVisit then GL.Emit("CONTACT_SEEN", record) end
    end
    return record
end
-- Guildmates' opinion of players, set by the guild sharing module: {relation, score, count, tags}.
-- It applies only when you have no relation of your own with the player.
local guildOpinions = {}
function GL.SetGuildOpinions(map)
    guildOpinions = type(map) == "table" and map or {}
    invalidateJournal()
end
function GL.GuildOpinion(guid)
    return type(guid) == "string" and guildOpinions[guid] or nil
end
local function effectiveRelation(record)
    if not record then return "neutral", "neutral" end
    local opinion = record.reaction == "friend" or record.reaction == "enemy" or record.reaction == "neutral" or record.reaction == "warning"
    if opinion and record.reactionSource ~= "emote" and record.reactionSource ~= "automatic" then return record.reaction, "manual" end
    local pvp = record.pvp or {}
    -- An aggressor stays in the grudge book even after you kill him; a reply to your attack does not count.
    local aggressor = (pvp.aggressions or 0) - provoked(record) > 0
    -- Whoever killed you is an enemy while a whole death is unpaid, suspicious while your victories
    -- repay it, and neutral once repaid; an aggressor stays an enemy.
    if (pvp.deaths or 0) > 0 and (record.reputation or 0) < 0 then
        local _, _, death = weights()
        return (record.reputation <= -death or aggressor) and "enemy" or "warning", "pvp"
    end
    local rule = GL.GetGuildRule(record)
    -- An opinion on a whole guild never turns your own guildmates into enemies: another of your
    -- characters may have judged the guild this one belongs to.
    if rule and rule.key == GL.OwnGuildKey() then rule = nil end
    if rule and rule.reaction == "enemy" then return "enemy", "guild" end
    if aggressor then return "enemy", "pvp" end
    if opinion and record.reactionSource == "emote" then return record.reaction, "emote" end
    if rule then return rule.reaction, "guild" end
    if opinion then return record.reaction, "automatic" end
    local guildmates = record.guid and guildOpinions[record.guid]
    if guildmates and guildmates.relation ~= "neutral" then return guildmates.relation, "guildmates" end
    return "neutral", "neutral"
end
function GL.Relation(record) local relation = effectiveRelation(record) return relation end
function GL.RelationSource(record) local _, source = effectiveRelation(record) return source end
function GL.IsGroupOnly(record)
    if not record or (record.groupCount or 0) == 0 or record.reaction or #(record.notes or {}) > 0
        or (GL.HasTag and GL.HasTag(record))
        or (record.reputation or 0) ~= 0 or GL.Relation(record) ~= "neutral" then return false end
    for _, count in pairs(record.pvp or {}) do if type(count) == "number" and count > 0 then return false end end
    for _, event in ipairs(record.history or {}) do
        if event.kind ~= "grouped" and event.kind ~= "group" then return false end
    end
    return true
end
function GL.RelationConfidence(record)
    local relation, source = effectiveRelation(record)
    if source ~= "pvp" then return nil end
    return "confirmed"
end
local currentActor = GL.Author
local function indexOpeningEvidence(proof, entry)
    if type(entry) ~= "table" or entry.voided or entry.voidReason == "battleground"
        or (entry.kind ~= "opening" and (entry.kind ~= "death" or entry.confidence ~= "confirmed"))
        or not playerGUID(entry.actorGUID) or type(entry.time) ~= "number" or not (entry.time > 0 and entry.time < math.huge) then return end
    local actor = proof[entry.actorGUID] or {openings = {}}
    proof[entry.actorGUID] = actor
    if entry.kind == "death" then actor.firstDeath = math.min(actor.firstDeath or entry.time, entry.time)
    elseif type(entry.encounterId) == "string" then actor.openings[entry.encounterId] = entry end
end
local function withLevels(combat, identity, record)
    local player = combat and combat.playerLevel or GL.ValidLevel(GL.Safe(UnitLevel, "player"))
    local opponent = combat and combat.opponentLevel or (identity ~= record and GL.ValidLevel(identity.level))
    if player or opponent then
        combat = combat or {}
        combat.playerLevel, combat.opponentLevel = player, opponent or nil
    end
    return combat
end
local function history(record, kind, extra)
    local entry = extra or {}
    local now, zone = GL.Now(), GL.Where()
    entry.time, entry.kind, entry.zone = entry.time or now, kind, entry.zone or zone
    if not entry.actorGUID then entry.actorGUID, entry.actorName, entry.actorAccount = currentActor() end
    entry.opponentName = record and record.fullName
    -- Snapshot the explicitly tracked quest, never guess which quest the player is doing.
    -- ponytail: absent/protected quest APIs simply omit context; old events are not enriched.
    if entry.time == now and entry.zone == zone then
        entry.subzone = cleanName(GL.Safe(GetSubZoneText))
        if GL.Safe(C_SuperTrack and C_SuperTrack.IsSuperTrackingQuest) == true then
            local id = GL.Clean(GL.Safe(C_SuperTrack.GetSuperTrackedQuestID), "number")
            local index = id and id > 0 and id < math.huge and id == math.floor(id)
                and GL.Clean(GL.Safe(C_QuestLog and C_QuestLog.GetLogIndexForQuestID, id), "number")
            if index and index > 0 then
                entry.questTitle = cleanName(GL.Safe(C_QuestLog and C_QuestLog.GetTitleForQuestID, id))
                if entry.questTitle then entry.questID = id end
            end
        end
    end
    if kind == "kill" or kind == "death" or kind == "aggression" then
        -- Snapshot once: later guild changes must never reassign old PvP events.
        entry.guild, entry.guildRealm, entry.guildObservedAt = record.guild, record.realm, record.guildSeenAt
        entry.guildSource = not record.guild and "unknown" or record.guildSeenAt == entry.time and "observed" or "last-known"
        entry.raceID = record.raceID
        entry.race, entry.raceName, entry.class, entry.className = record.race, record.raceName, record.class, record.className
    end
    -- Where a fight happened on the map, for the map of fights (0.45.0). It stays in your journal.
    -- The guild only learns the place of a victory or a death when you tick "Vision de guilde"
    -- (GuildMap.lua, 0.49.0). Nothing is stored when the game hides or lacks the position.
    if entry.time == now and (kind == "kill" or kind == "death" or kind == "aggression" or kind == "assist") then
        local map = GL.Clean(GL.Safe(C_Map and C_Map.GetBestMapForUnit, "player"), "number")
        local position = map and GL.Safe(C_Map.GetPlayerMapPosition, map, "player")
        local x, y
        if type(position) == "table" and type(position.GetXY) == "function" then x, y = GL.Safe(position.GetXY, position) end
        x, y = GL.Clean(x, "number"), GL.Clean(y, "number")
        if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            entry.mapID, entry.mapX, entry.mapY = map, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000
        end
    end
    if record then
        table.insert(record.history, entry)
        if openingProofs[record] then indexOpeningEvidence(openingProofs[record], entry) end
        lastInteraction[record] = math.max(lastInteraction[record] or 0, interactionTime(entry.time, now))
    else
        GL.db.unassignedHonor = type(GL.db.unassignedHonor) == "table" and GL.db.unassignedHonor or {}
        table.insert(GL.db.unassignedHonor, entry)
        -- The latest 500 are kept: enough for every statistic, bounded in the saved file.
        while #GL.db.unassignedHonor > 500 do table.remove(GL.db.unassignedHonor, 1) end
    end
    guildStatistics = nil
    invalidateJournal()
    return entry
end
local reactionScores = { friend = 1, enemy = -10, warning = -1, neutral = 0 }
local function guildIdentity(value, realm)
    local name = type(value) == "table" and value.guild or value
    realm = type(value) == "table" and value.realm or realm
    name, realm = cleanName(name), cleanName(realm) or cleanName(GL.Safe(GetRealmName)) or "Forever"
    if name then return realm:lower() .. ":" .. name:lower(), name, realm end
end
-- A guild's key, clean name and realm, for the modules that speak of guilds (GuildStandings.lua).
GL.GuildIdentity = guildIdentity
-- The key of the guild of the character you play, or nil without a guild.
function GL.OwnGuildKey()
    local name, _, _, realm = GL.Safe(GetGuildInfo, "player")
    name, realm = GL.Clean(name, "string"), GL.Clean(realm, "string")
    return name and guildIdentity(name, realm) or nil
end
function GL.GetGuildRule(value, realm)
    if not GL.db then return nil end
    local key = guildIdentity(value, realm)
    return key and GL.db.guilds[key] or nil
end
function GL.SetGuildReaction(value, reaction, note, realm)
    if not GL.db or reactionScores[reaction] == nil then return nil end
    local key, name, server = guildIdentity(value, realm)
    if not key then return nil end
    if note ~= nil and (type(note) ~= "string" or #note > 2000) then return nil end
    local rule = GL.db.guilds[key] or { key = key, name = name, realm = server }
    rule.reaction, rule.updatedAt = reaction, GL.Now()
    if note ~= nil then rule.note = note end
    GL.db.guilds[key] = rule
    guildStatistics = nil
    GL.Emit("CHANGED")
    return rule
end

local function buildGuildStatistics()
    local guilds, deaths = {}, {}
    local function get(name, realm)
        local key, clean, server = guildIdentity(name, realm)
        if not key then return end
        if not guilds[key] then
            guilds[key] = { key = key, name = clean, realm = server, members = 0, grudges = 0,
                friends = 0, deaths = 0, kills = 0, aggressions = 0, sides = {} }
        end
        return guilds[key]
    end
    for _, rule in pairs(GL.db.guilds) do get(rule.name, rule.realm) end
    for _, record in pairs(GL.db.players) do
        local guild = record.guild and not GL.IsGroupOnly(record) and get(record.guild, record.realm)
        if guild then
            guild.members = guild.members + 1
            if record.faction == "Alliance" or record.faction == "Horde" then
                guild.sides[record.faction] = (guild.sides[record.faction] or 0) + 1
            end
            local relation = GL.Relation(record)
            -- A guild rule must not manufacture personal grudges/friends in its own ranking.
            if GL.RelationSource(record) ~= "guild" then
                if relation == "friend" then guild.friends = guild.friends + 1
                elseif relation == "warning" or relation == "enemy" then guild.grudges = guild.grudges + 1 end
            end
        end
        for _, event in ipairs(record.history or {}) do
            if not event.voided and event.guild then
                local historical = get(event.guild, event.guildRealm)
                local field = event.kind == "death" and event.confidence == "confirmed" and "deaths"
                    or event.confidence == "confirmed" and ({ kill = "kills", aggression = "aggressions" })[event.kind]
                if historical and field then
                    if event.kind == "death" then
                        deaths[historical.key] = deaths[historical.key] or {}
                        local counted, id = deaths[historical.key], event.eventId or event
                        -- One death per guild; confirmed evidence wins over other participants.
                        -- Events without an ID stay separate: timestamps cannot prove a shared death.
                        if counted[id] ~= "deaths" then counted[id] = field end
                    else historical[field] = historical[field] + 1 end
                end
            end
        end
    end
    local result = {}
    for key, guild in pairs(guilds) do
        for _, field in pairs(deaths[key] or {}) do guild[field] = guild[field] + 1 end
        -- The guild's side, from its known members (most of them); none when undecided.
        local alliance, horde = guild.sides.Alliance or 0, guild.sides.Horde or 0
        guild.faction = alliance > horde and "Alliance" or horde > alliance and "Horde" or nil
        guild.sides = nil
        result[#result + 1] = guild
    end
    return result
end

function GL.GuildStatistics()
    -- Only Core mutations invalidate totals; a repaint or a sighting does not
    -- replay the ledger. Return copies so UI sorting/editing cannot alter the cache.
    if not guildStatistics then guildStatistics = buildGuildStatistics() end
    local result = {}
    for i, row in ipairs(guildStatistics) do
        local copy = {}
        for key, value in pairs(row) do copy[key] = value end
        result[i] = copy
    end
    return result
end

function GL.GuildMembers(name, realm)
    local key = guildIdentity(name, realm)
    local members = {}
    if key then
        for _, record in pairs(GL.db.players) do
            if record.guild and guildIdentity(record) == key and not GL.IsGroupOnly(record) then
                members[#members + 1] = record
            end
        end
        table.sort(members, function(a, b)
            if a.fullName ~= b.fullName then return a.fullName < b.fullName end
            return a.key < b.key
        end)
    end
    return members
end

function GL.PlayerStatistics(metric)
    local result = {}
    for _, record in pairs(GL.db.players) do
        local relation, value = GL.Relation(record), 0
        if metric == "reputation" then value = relation == "friend" and math.max(0, record.reputation or 0) or 0
        elseif metric == "grudge" then value = (relation == "enemy" or relation == "warning") and math.max(0, -(record.reputation or 0)) or 0
        elseif metric == "friendsSeen" or metric == "enemiesSeen" then
            local match = metric == "friendsSeen" and relation == "friend"
                or metric == "enemiesSeen" and (relation == "warning" or relation == "enemy")
            value = match and record.encounters and record.encounters.count or 0
            if type(value) == "number" and value < 2 then value = 0 end
        elseif metric == "friendsRecent" or metric == "enemiesRecent" then
            local match = metric == "friendsRecent" and relation == "friend"
                or metric == "enemiesRecent" and (relation == "warning" or relation == "enemy")
            value = match and record.lastEncounterAt or 0
        elseif metric == "friendsGrouped" then value = relation == "friend" and record.groupCount or 0
        elseif metric == "friendsOnline" then
            -- ponytail: total the recorded sessions only when this ranking is open.
            if relation == "friend" then
                for _, entry in ipairs(record.history) do
                    if type(entry) == "table" and entry.kind == "grouped" then value = value + GL.GroupDuration(entry) end
                end
            end
        else value = record.pvp[metric] or 0 end
        if type(value) == "number" and value > 0 and value < math.huge then result[#result + 1] = { record = record, value = value } end
    end
    table.sort(result, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.record.key < b.record.key
    end)
    return result
end
function GL.SetReaction(identity, reaction)
    if reactionScores[reaction] == nil then return nil end
    local record = GL.Remember(identity, true)
    if not record then return nil end
    local previous, score, source = record.reaction, record.reputation, record.reactionSource
    record.reaction = reaction
    record.reactionSource = reaction == "neutral" and "automatic" or "manual"
    record.reputation = reactionScores[reaction]
    refreshReputation(record)
    if record.reaction ~= previous or record.reputation ~= score or record.reactionSource ~= source then
        history(record, "reaction", { reaction = reaction, source = record.reactionSource })
        GL.Emit("CHANGED", record)
    end
    return record
end
function GL.AdjustReputation(identity, delta, reason, source)
    if source == "emote" and GL.IsPvPInstance() then return nil end
    delta = GL.Clean(delta, "number")
    if not delta or delta ~= delta or math.abs(delta) == math.huge or delta == 0 then return nil end
    delta = math.max(-100, math.min(100, math.floor(delta)))
    local record = GL.Remember(identity, true)
    if not record then return nil end
    local before = record.reputation or reactionScores[GL.Relation(record)] or 0
    if source == "emote" and (not record.reaction or record.reactionSource == "emote" or record.reactionSource == "automatic") then
        record.reactionSource = "emote"
        history(record, "reputation", { delta = delta, source = "emote", evidence = GL.Clean(reason, "string") })
        refreshReputation(record)
        record.history[#record.history].reputation = record.reputation
        GL.Emit("CHANGED", record)
        return record
    end
    record.reputation = math.max(-100, math.min(100, before + delta))
    local score = record.reputation
    if source ~= "emote" or not record.reaction or record.reactionSource ~= "manual" then
        record.reaction = score > 0 and "friend" or score <= -10 and "enemy" or score < 0 and "warning" or "neutral"
        record.reactionSource = source == "emote" and "emote" or "manual"
    end
    history(record, "reputation", { delta = score - before, reputation = score,
        evidence = GL.Clean(reason, "string"), source = GL.Clean(source, "string") or "manual" })
    GL.Emit("CHANGED", record)
    return record
end
local function noteText(text)
    text = GL.Clean(text, "string")
    if not text or not text:find("%S") then return nil, L("La note est vide.") end
    if #text > 2000 then return nil, L("La note est trop longue (2000 octets maximum).") end
    return text
end
function GL.AddNote(identity, text)
    local err
    text, err = noteText(text)
    if not text then return false, err end
    local record = GL.Remember(identity)
    if not record then return false, L("Identité du joueur indisponible.") end
    local actorGUID, actorName, actorAccount = currentActor()
    table.insert(record.notes, { time = GL.Now(), text = text, actorGUID = actorGUID, actorName = actorName, actorAccount = actorAccount })
    lastInteraction[record] = math.max(lastInteraction[record] or 0, record.notes[#record.notes].time)
    guildStatistics = nil -- a note makes a formerly group-only record personal
    GL.Emit("CHANGED", record)
    return true
end
local function findNote(identity, note)
    local record = GL.Get(identity)
    if record and type(note) == "table" then
        for index, entry in ipairs(record.notes) do if entry == note then return record, index end end
    end
end
function GL.UpdateNote(identity, note, text)
    local record = findNote(identity, note)
    if not record then return false, L("Cette note n'appartient plus à cette fiche.") end
    local value, err = noteText(text)
    if not value then return false, err end
    if note.text ~= value then
        note.text, note.updatedAt = value, GL.Now()
        note.editorGUID, note.editorName, note.editorAccount = currentActor()
        lastInteraction[record] = math.max(lastInteraction[record] or 0, note.updatedAt)
        GL.Emit("CHANGED", record)
    end
    return true
end
function GL.DeleteNote(identity, note)
    local record, index = findNote(identity, note)
    if not record then return false, L("Cette note n'appartient plus à cette fiche.") end
    table.remove(record.notes, index)
    rebuildInteraction(record)
    guildStatistics = nil
    GL.Emit("CHANGED", record)
    return true
end
function GL.DeleteProfile(record)
    if not GL.db or type(record) ~= "table" or GL.db.players[record.key] ~= record then return false end
    if GL.GuildProfiles then GL.GuildProfiles.HideTarget(record.guid) end
    local key = record.key
    GL.db.players[key] = nil
    local rule = GL.GetGuildRule(record)
    if rule and rule.reaction ~= "neutral" then deletedGuildSightings[key] = GL.Now() end
    for alias, owner in pairs(GL.db.aliases) do
        if owner == key then GL.db.aliases[alias] = nil end
    end
    -- Two namesakes blocked their shared name; once one is deleted, the other takes it back
    -- (audit 24/11), otherwise its name-only sightings stay refused for good.
    local alias = record.fullName and ("name:" .. record.fullName:lower())
    if alias and GL.db.aliases[alias] == false then
        local left
        for otherKey, other in pairs(GL.db.players) do
            if type(other) == "table" and type(other.fullName) == "string" and other.fullName:lower() == record.fullName:lower() then
                if left then left = false break end
                left = otherKey
            end
        end
        GL.db.aliases[alias] = left or nil
        if left == false then GL.db.aliases[alias] = false end
    end
    local log = GL.db.detectionLog
    if type(log) == "table" then
        for i = #log, 1, -1 do
            if type(log[i]) == "table" and log[i].key == key then table.remove(log, i) end
        end
    end
    guildStatistics = nil
    GL.Emit("CHANGED", record, "deleted")
    return true
end
local pvpFields = {
    kill = { confirmed = "kills" },
    death = { confirmed = "deaths" },
    aggression = { confirmed = "aggressions" },
}
function GL.HonorPoints(event)
    local n = type(event) == "table" and event.kind == "honor" and GL.Clean(event.honor, "number")
    if n and n >= 0 and n <= 2147483647 and n == math.floor(n) then return n end
end
function GL.RecordHonor(identity, points)
    local inside, instance = GL.Safe(IsInInstance)
    if inside ~= false or instance ~= "none" or not GL.db or not GL.Settings().pvpTracking then return end
    local entry = {kind = "honor", honor = points}
    if not GL.HonorPoints(entry) then return end
    entry.actorGUID, entry.actorName = currentActor()
    if not entry.actorGUID or identity and (type(identity) ~= "table" or GL.Clean(identity.guid, "string") == entry.actorGUID) then return end
    local record = identity and GL.Remember(identity)
    history(record, "honor", entry)
    GL.Emit("CHANGED", record, "honor")
    return entry
end
local function sumHonor(stats, points)
    stats.honor = stats.honor + points
    stats.honorAwards = stats.honorAwards + 1
    stats.bestHonor = math.max(stats.bestHonor, points)
end
-- Read each contact's evidence once across summary rows. A corrected death
-- invalidates the index, including for victories in a later reporting period.
local function openingProof(record)
    if openingProofs[record] then return openingProofs[record] end
    local proof = {}
    for _, entry in ipairs(record.history or {}) do indexOpeningEvidence(proof, entry) end
    openingProofs[record] = proof
    return proof
end
function GL.RecordOpening(identity, opener, hadGrudge, encounterId)
    local inside, instance = GL.Safe(IsInInstance)
    if inside ~= false or instance ~= "none" or not GL.db or not GL.Settings().pvpTracking
        or (opener ~= "player" and opener ~= "opponent") or type(hadGrudge) ~= "boolean"
        or not cleanName(encounterId) or type(identity) ~= "table" then return end
    local actor, name = currentActor()
    if not actor or not playerGUID(identity.guid) or identity.guid == actor then return end
    local record = GL.Remember(identity)
    if not record then return end
    local previous = openingProof(record)[actor]
    if previous and previous.openings[encounterId] then return previous.openings[encounterId] end
    local at = GL.Now()
    local event = history(record, "opening", {actorGUID=actor, actorName=name, time=at, opener=opener, combat=withLevels(nil, identity, record),
        hadGrudge=hadGrudge, encounterId=encounterId, priorDeath=previous and previous.firstDeath and previous.firstDeath < at or false})
    GL.Emit("CHANGED", record, "opening")
    return event
end
function GL.KillOpeningCategory(record, event)
    if type(event) ~= "table" or event.kind ~= "kill" or event.confidence ~= "confirmed" or event.voided or event.voidReason == "battleground" then return end
    local context = event.combat
    local actor = record and type(context) == "table" and openingProof(record)[event.actorGUID]
    local opening = actor and actor.openings[context.encounterId]
    if not opening or context.opener ~= opening.opener or type(event.time) ~= "number"
        or not (event.time >= opening.time and event.time < math.huge) then return "unknownOpeningKills" end
    if opening.opener == "opponent" then return "responseKills" end
    if opening.opener ~= "player" then return "unknownOpeningKills" end
    if opening.priorDeath == true and actor.firstDeath and actor.firstDeath < opening.time then return "revengeKills" end
    if opening.hadGrudge == true then return "initiatedKillsGrudge" end
    if opening.hadGrudge == false then return "initiatedKillsNoGrudge" end
    return "unknownOpeningKills"
end
-- One fight: the blows, deaths and victories of one encounter with a player. Events less than two
-- minutes apart belong to the same fight; a death or a victory ends it, except a victory of your
-- group within a minute of your death (he is avenged in the same fight).
local FIGHT_GAP, AVENGE_GAP = 120, 60
local fightKinds = { aggression = true, kill = true, death = true, assist = true }
local function fightEvent(e)
    return type(e) == "table" and fightKinds[e.kind] and not e.voided and e.voidReason ~= "battleground" and type(e.time) == "number"
end
local function joins(fight, e)
    if not fight or e.time - fight.last > FIGHT_GAP then return false end
    if not fight.ended then return true end
    return fight.ended == "death" and (e.kind == "kill" or e.kind == "assist") and e.time - fight.last <= AVENGE_GAP
end
-- Newest first. Each fight: at, last, events (oldest first), kills, deaths, aggressions, main.
function GL.Fights(record)
    local list, arrival = {}, {}
    for i, e in ipairs(type(record) == "table" and record.history or {}) do
        if fightEvent(e) then
            list[#list + 1] = e
            arrival[e] = i
        end
    end
    -- Events of the same second keep their order of arrival (table.sort alone is not stable).
    table.sort(list, function(a, b)
        if a.time ~= b.time then return a.time < b.time end
        return arrival[a] < arrival[b]
    end)
    local fights, current = {}, nil
    for _, e in ipairs(list) do
        if not joins(current, e) then
            current = { at = e.time, events = {}, kills = 0, deaths = 0, aggressions = 0, assists = 0 }
            fights[#fights + 1] = current
        end
        current.events[#current.events + 1] = e
        current.last = e.time
        if e.kind == "kill" then
            current.kills, current.ended = current.kills + 1, "kill"
        elseif e.kind == "death" then
            current.deaths, current.ended = current.deaths + 1, "death"
        elseif e.kind == "assist" then
            -- A helping hand closes the fight like a victory, without being one or an aggression.
            current.assists, current.ended = current.assists + 1, "assist"
        else
            current.aggressions = current.aggressions + 1
        end
    end
    local out = {}
    for i = #fights, 1, -1 do
        local fight = fights[i]
        for _, kind in ipairs({ "death", "kill", "aggression", "assist" }) do
            for _, e in ipairs(fight.events) do
                if not fight.main and e.kind == kind then fight.main = e end
            end
        end
        out[#out + 1] = fight
    end
    return out
end
-- Whether you fought this player in the last two minutes (an opening counts).
function GL.FoughtRecently(identity)
    local record, now = GL.Get(identity), GL.Now()
    local history = record and record.history or {}
    for i = #history, 1, -1 do
        local e = history[i]
        if (fightEvent(e) or type(e) == "table" and e.kind == "opening" and type(e.time) == "number") then
            return now - e.time >= 0 and now - e.time <= FIGHT_GAP
        end
    end
    return false
end
local function combatContext(value)
    if not GL.Clean(value, "table") then return end
    local function integer(field, low, high)
        local n = GL.Clean(value[field], "number")
        if n and n >= low and n <= high and n == math.floor(n) then return n end
    end
    local snapshot = {
        healthPct = integer("healthPct", 0, 100), playerLevel = integer("playerLevel", 1, 1000),
        opponentLevel = integer("opponentLevel", 1, 1000), opponents = integer("opponents", 1, 10000),
        pve = GL.Clean(value.pve, "boolean") or nil, pet = GL.Clean(value.pet, "boolean") or nil,
        assist = cleanName(value.assist),
        -- 25/11: how long it lasted, on your mount or not, your group, since your last revival, and
        -- the opponent's health when it ended (when the game showed it).
        duration = integer("duration", 0, 3600), mounted = GL.Clean(value.mounted, "boolean") or nil,
        groupSize = integer("groupSize", 1, 40), sinceRevive = integer("sinceRevive", 0, 900),
        opponentHealthPct = integer("opponentHealthPct", 0, 100),
    }
    if (value.opener == "player" or value.opener == "opponent") and cleanName(value.encounterId) then
        snapshot.opener, snapshot.encounterId = value.opener, value.encounterId
        snapshot.priorDeath, snapshot.hadGrudge = GL.Clean(value.priorDeath, "boolean"), GL.Clean(value.hadGrudge, "boolean")
    end
    if next(snapshot) then return snapshot end
end
function GL.RecordPvP(identity, kind, confidence, evidence, eventId, combat, report, killingBlow)
    if GL.IsPvPInstance() then return nil end
    if kind ~= "kill" and kind ~= "death" then return nil end
    if confidence ~= "confirmed" then return nil end
    local record = GL.Remember(identity)
    if not record then return nil end
    if eventId then
        for _, event in ipairs(record.history) do
            if event.eventId == eventId then
                if kind == "death" and event.kind == kind and killingBlow and not event.killingBlow and not event.voided then
                    event.killingBlow, event.evidence = true, evidence
                    if combat and combat.pet and event.combat then event.combat.pet = true end
                    event.report = report or event.report
                    GL.Emit("CHANGED", record)
                    return record, event
                end
                return nil
            end
        end
    end
    local field = pvpFields[kind][confidence]
    local owed = kind == "kill" and GL.Debt(record) or 0
    record.pvp[field] = record.pvp[field] + 1
    refreshReputation(record)
    local event = history(record, kind, { confidence = confidence, evidence = evidence, eventId = eventId, killingBlow = killingBlow,
        combat = withLevels(combatContext(combat), identity, record), report = report })
    -- Listeners attach the build of both players at this moment to the event.
    GL.Emit("FIGHT_RECORDED", record, event)
    GL.Emit("CHANGED", record)
    -- The revenge moment: you just killed a player who owed you.
    -- Told only when the debt really went down.
    local after = owed > 0 and GL.Debt(record)
    if after and after < owed then GL.Emit("REVENGE", record, owed, after) end
    return record, event
end
function GL.RecordAggression(identity, confidence, evidence, eventId, combat)
    if GL.IsPvPInstance() then return nil end
    if confidence ~= "confirmed" then return nil end
    local record = GL.Remember(identity)
    if not record then return nil end
    if eventId then
        for _, event in ipairs(record.history) do if event.eventId == eventId then return nil end end
    end
    -- One aggression per fight: a new blow less than two minutes after his last one, before any
    -- death or victory, belongs to the same fight and costs nothing more.
    for i = #record.history, 1, -1 do
        local e = record.history[i]
        if fightEvent(e) then
            local age = GL.Now() - e.time
            if e.kind == "aggression" and age >= 0 and age <= FIGHT_GAP then return nil end
            break
        end
    end
    local field = pvpFields.aggression[confidence]
    record.pvp[field] = record.pvp[field] + 1
    -- The event first: its opening tells whether this was a reply to your own attack.
    local event = history(record, "aggression", { confidence = confidence, evidence = evidence, eventId = eventId,
        combat = withLevels(combatContext(combat), identity, record) })
    refreshReputation(record)
    GL.Emit("FIGHT_RECORDED", record, event)
    GL.Emit("CHANGED", record)
    return record
end
local function hasEvent(record, event)
    for _, entry in ipairs(record.history) do if entry == event then return true end end
end


function GL.VoidPvP(identity, event, silent, reason)
    local record = GL.Get(identity)
    if not record or type(event) ~= "table" or event.voided then return false, L("Événement indisponible ou déjà annulé.") end
    local fields = pvpFields[event.kind]
    local field = fields and fields[event.confidence]
    if not field then return false, L("Seul un événement PvP peut être corrigé ici.") end
    if not hasEvent(record, event) then return false, L("Cet événement n'appartient pas à cette fiche.") end
    -- Keep the original evidence and eventId: repeated observations must not resurrect it.
    event.voided, event.voidedAt = true, GL.Now()
    if event.kind == "death" then openingProofs[record] = nil end
    if event.time == lastInteraction[record] then rebuildInteraction(record) end
    if reason then event.voidReason = reason
    else event.voidedByGUID, event.voidedByName = currentActor() end
    guildStatistics = nil
    invalidateJournal()
    record.pvp[field] = math.max(0, (record.pvp[field] or 0) - 1)
    refreshReputation(record)
    if not silent then GL.Emit("CHANGED", record) end
    return true
end
local function cleanBattlegroundHistory()
    if GL.db.battlegroundCleanupVersion == 1 then return end
    if GL.db.battlegroundArchive ~= nil and type(GL.db.battlegroundArchive) ~= "table" then
        GL.Debug(L("Archive de champs de bataille invalide : nettoyage reporté."))
        return
    end
    -- ponytail: old events have zone text, not instance IDs. Match only exact known
    -- FR/EN battleground names; unknown zones stay intact until evidence is available.
    local zones = { ["Bassin Arathi"] = true, ["Arathi Basin"] = true,
        ["Goulet des Chanteguerres"] = true, ["Warsong Gulch"] = true,
        ["Vallée d'Alterac"] = true, ["Alterac Valley"] = true }
    local archived, events, count = {}, 0, 0
    for key, record in pairs(GL.db.players) do
        local onlyBattlegrounds = #record.history > 0 and #record.notes == 0 and record.groupCount == 0
            and (not record.reaction or record.reactionSource == "automatic")
        for _, event in ipairs(record.history) do
            local fields = type(event) == "table" and pvpFields[event.kind]
            if fields and fields[event.confidence] and zones[event.zone] then
                -- READY refreshes consumers once; CHANGED here could observe players
                -- and mutate the database while it is still being migrated.
                if GL.VoidPvP(record, event, true) then
                    event.voidReason = "battleground"
                    events = events + 1
                end
            else onlyBattlegrounds = false end
        end
        -- Unexplained counters may describe older outdoor events: retain the record.
        for _, value in pairs(record.pvp) do if value ~= 0 then onlyBattlegrounds = false end end
        if onlyBattlegrounds and record.reputation == 0 then archived[key] = record end
    end
    for key, record in pairs(archived) do
        GL.db.battlegroundArchive = GL.db.battlegroundArchive or {}
        table.insert(GL.db.battlegroundArchive, record)
        GL.db.players[key] = nil
        count = count + 1
    end
    for alias, key in pairs(GL.db.aliases) do
        if archived[key] then GL.db.aliases[alias] = nil end
    end
    GL.db.battlegroundCleanupVersion = 1
    if events > 0 or count > 0 then
        GL.Print(L("Champs de bataille : ") .. events .. L(" événement(s) écarté(s), ") .. count
            .. L(" fiche(s) archivée(s). Notes et avis personnels conservés."))
    end
end
function GL.RecordGroup(identity, sessionId, zone)
    -- Group membership is history for an existing opinion, not an automatic introduction.
    local record = GL.RecordSeen(identity)
    if not record then return nil end
    for _, event in ipairs(record.history) do
        if event.kind == "grouped" and event.sessionId == sessionId then return nil end
    end
    record.groupCount = record.groupCount + 1
    history(record, "grouped", { sessionId = sessionId, zone = zone })
    GL.Emit("CHANGED", record)
    return record
end

-- A helping hand: you were fighting this player and the game gave you honor for his death, but
-- someone outside your group landed the killing blow. Kept in the history and in one counter. It is
-- not a victory: it never enters the balance and it settles no debt.
function GL.RecordAssist(identity)
    if GL.IsPvPInstance() then return nil end
    local record = GL.Remember(identity)
    if not record then return nil end
    record.assists = (tonumber(record.assists) or 0) + 1
    history(record, "assist")
    GL.Emit("CHANGED", record)
    return record
end

-- The victory was yours after all (the killing blow was announced late): the helping hand written
-- for the same death in the last seconds is taken back.
function GL.RetractAssist(identity, seconds)
    local record = GL.Get(identity)
    if not record then return false end
    for i = #record.history, 1, -1 do
        local e = record.history[i]
        if type(e) == "table" and e.kind == "assist" then
            if type(e.time) ~= "number" or GL.Now() - e.time > (seconds or 15) then return false end
            table.remove(record.history, i)
            record.assists = math.max(0, (tonumber(record.assists) or 1) - 1)
            invalidateJournal()
            GL.Emit("CHANGED", record)
            return true
        end
    end
    return false
end

-- A duel is a friendly fight: kept in the history and in two counters, never in the balance.
function GL.RecordDuel(identity, won)
    if GL.IsPvPInstance() or type(won) ~= "boolean" then return nil end
    local record = GL.Remember(identity)
    if not record then return nil end
    record.duels = type(record.duels) == "table" and record.duels or { wins = 0, losses = 0 }
    local field = won and "wins" or "losses"
    record.duels[field] = (tonumber(record.duels[field]) or 0) + 1
    history(record, "duel", { won = won })
    GL.Emit("CHANGED", record)
    return record
end

function GL.RecordTrade(identity, summary)
    if not GL.Settings().tradeTracking or GL.IsPvPInstance() then return end
    local record = GL.Get(identity)
    if not record or GL.IsGroupOnly(record) then return end
    summary = GL.Clean(summary, "string")
    if not summary or #summary > 4096 then return end
    history(record, "trade", { evidence = summary })
    GL.Emit("CHANGED", record)
end

-- Normalize only search text. Display names, stored identity keys and notes keep their spelling.
local searchLetters = {}
for letter, variants in pairs({
    a="ÀÁÂÃÄÅàáâãäå", ae="Ææ", c="Çç", e="ÈÉÊËèéêë", i="ÌÍÎÏìíîï",
    n="Ññ", o="ÒÓÔÕÖòóôõö", oe="Œœ", u="ÙÚÛÜùúûü", y="ÝŸýÿ",
    [""]="̧̀́̂̃̈",
}) do
    for character in variants:gmatch("[\194-\244][\128-\191]+") do searchLetters[character] = letter end
end
local function searchText(text)
    return (text:gsub("[A-Z]+", string.lower):gsub("[\194-\244][\128-\191]+", searchLetters))
end
local function queryWords(query)
    local words = {}
    query = GL.Clean(query, "string") or ""
    for word in searchText(query:sub(1, 512)):gmatch("[^ \t\r\n\f\v]+") do words[#words + 1] = word end
    return words
end
local function matchesWords(text, words)
    text = searchText(text)
    for _, word in ipairs(words) do if not text:find(word, 1, true) then return false end end
    return true
end
local historySearchFields = { "opponentName", "zone", "subzone", "guild", "questTitle", "evidence" }
local searchRelations = {friend=L("Ami"), enemy=L("Ennemi"), warning=L("Méfiance"), neutral=L("Neutre")}
local searchKinds = {kill=L("Victoire"), death=L("Mort"), aggression=L("Agression"), honor=L("Honneur"), trade=L("Échange terminé"),
    opening=L("Initiative"), grouped=L("Vous avez partagé un groupe"), group=L("Vous avez partagé un groupe"), note=L("Note personnelle"),
    reputation=L("Avis personnel")}
local function addEventText(parts, event)
    for _, field in ipairs(historySearchFields) do
        if type(event[field]) == "string" then parts[#parts + 1] = event[field] end
    end
    parts[#parts + 1] = searchKinds[event.kind]
    if event.reaction then parts[#parts + 1] = searchRelations[event.reaction] end
    if event.evidence and GL.LocalizeEvidence then
        local display = GL.LocalizeEvidence(event)
        if display ~= event.evidence then parts[#parts + 1] = display end
    end
end
local function recordText(record, notes, past)
    local parts = {}
    for _, field in ipairs({ "fullName", "name", "surname", "guild", "class", "className", "race", "raceName", "lastZone", "lastEncounterZone", "lastEncounterSubzone", "faction" }) do
        if type(record[field]) == "string" then parts[#parts + 1] = record[field] end
    end
    parts[#parts + 1] = searchRelations[GL.Relation(record)]
    if GL.IdentityLabels then
        local faction, race, class = GL.IdentityLabels(record)
        parts[#parts + 1] = faction
        parts[#parts + 1] = race
        parts[#parts + 1] = class
    elseif record.faction then parts[#parts + 1] = L(record.faction) end
    if past then
        for _, event in ipairs(record.history or {}) do
            if type(event) == "table" then addEventText(parts, event) end
        end
    end
    if notes then
        if GL.TagText then parts[#parts + 1] = GL.TagText(record) end
        for _, note in ipairs(record.notes or {}) do
            if type(note) == "table" and type(note.text) == "string" then parts[#parts + 1] = note.text end
        end
    end
    return table.concat(parts, "\n")
end
-- What a player still owes you: they killed or attacked you and your balance with them is negative.
-- Your own Friend choice forgives it.
function GL.Debt(record)
    if type(record) ~= "table" then return 0 end
    local pvp = record.pvp or {}
    if (pvp.deaths or 0) + (pvp.aggressions or 0) == 0 or GL.Relation(record) == "friend" then return 0 end
    -- The debt follows the fights even when you gave your opinion by hand (that opinion freezes the
    -- shown balance), and it has no ceiling: twenty deaths need twenty revenges (review 0.58.2).
    local _, balance, social = GL.AutomaticBalance(record)
    local score = balance < 0 and math.min(0, social) + balance or social < 0 and math.min(0, social + balance) or social
    return score < 0 and -score or 0
end
-- Two titles that tell a story, and that fade with time. A fact weighs 1 when it happens and half
-- as much every two weeks: five deaths last week outweigh twenty deaths two years ago.
--   nemesis: at least three deaths to him, and a recent weight of 1.5 (three deaths in two weeks,
--     or more of them further back);
--   companion: not an enemy, and either a friend with a recent group weight of 1, or anyone with a
--     recent group weight of 3 (three groups this week). A friend's groups count double.
-- Returns their record keys.
local TITLE_HALF_LIFE = 14 * 86400
local function recentWeight(record, first, second)
    local now, weight, events = GL.Now(), 0, 0
    for _, e in ipairs(record.history or {}) do
        if type(e) == "table" and (e.kind == first or e.kind == second) and not e.voided and e.voidReason ~= "battleground"
            and type(e.time) == "number" then
            events = events + 1
            weight = weight + 0.5 ^ (math.max(0, now - e.time) / TITLE_HALF_LIFE)
        end
    end
    return weight, events
end
function GL.Titles()
    local nemesis, companion, worst, closest = nil, nil, 0, 0
    for _, record in pairs(GL.db and GL.db.players or {}) do
        if (record.pvp and record.pvp.deaths or 0) >= 3 then
            local weight = recentWeight(record, "death")
            if weight >= 1.5 and (weight > worst or weight == worst and nemesis and record.key < nemesis.key) then
                nemesis, worst = record, weight
            end
        end
        if (record.groupCount or 0) > 0 then
            local relation = GL.Relation(record)
            local weight = relation ~= "enemy" and relation ~= "warning" and recentWeight(record, "grouped", "group") or 0
            local friend = relation == "friend"
            if friend then weight = weight * 2 end
            if weight >= (friend and 2 or 3) and (weight > closest or weight == closest and companion and record.key < companion.key) then
                companion, closest = record, weight
            end
        end
    end
    return nemesis and nemesis.key, companion and companion.key
end
-- The counts shown on the Journal's quick views, in one pass.
function GL.JournalCounts()
    local counts = { all = 0, debt = 0, friend = 0, any = 0 }
    for _, record in pairs(GL.db and GL.db.players or {}) do
        if not GL.IsGroupOnly(record) then
            counts.all = counts.all + 1
            if GL.Debt(record) > 0 then counts.debt = counts.debt + 1 end
            if GL.Relation(record) == "friend" then counts.friend = counts.friend + 1 end
            if GL.HasTag and GL.HasTag(record) then counts.any = counts.any + 1 end
        end
    end
    return counts
end
function GL.SearchPlayers(options)
    options = type(options) == "table" and options or {}
    local result, words = {}, queryWords(options.query)
    local debts = options.relation == "debt"
    for _, record in pairs(GL.db and GL.db.players or {}) do
        local faction = record.faction or "unknown"
        if (not GL.IsGroupOnly(record) or record.key == options.selectedKey)
            and (not options.relation or options.relation == "all" or (debts and GL.Debt(record) > 0)
                or (not debts and GL.Relation(record) == options.relation))
            and (not options.faction or options.faction == "all" or faction == options.faction)
            and (not options.notesOnly or #record.notes > 0)
            and (not options.tag or options.tag == "all" or (GL.HasTag
                and GL.HasTag(record, options.tag ~= "any" and options.tag or nil)))
            and (#words == 0 or matchesWords(recordText(record, true, true), words)) then result[#result + 1] = record end
    end
    local sort = listSorts[options.sort] and options.sort or "recent"
    local function value(record)
        -- Accounts to settle: the heaviest debt first, whatever the usual order.
        if debts then return GL.Debt(record) end
        if sort == "name" then return (record.fullName or record.name or record.key):lower() end
        if sort == "reputation" then return record.reputation or 0 end
        if sort == "kills" or sort == "deaths" then return record.pvp[sort] or 0 end
        if sort == "encounters" then return record.encounters and record.encounters.count or 0 end
        return lastInteraction[record] or 0
    end
    table.sort(result, function(a, b)
        local av, bv = value(a), value(b)
        if av ~= bv then if sort == "name" and not debts then return av < bv end return av > bv end
        return a.key < b.key
    end)
    return result
end

local function eventTime(event)
    local at = GL.Clean(event.time, "number")
    return at and at >= 0 and at < math.huge and at or 0
end
local function eventActor(event)
    return playerGUID(event.actorGUID)
end
local function indexedJournal()
    if journalIndex then return journalIndex end
    local rows = {}
    for _, record in pairs(GL.db and GL.db.players or {}) do
        for index, event in ipairs(record.history or {}) do
            if type(event) == "table" and (event.kind ~= "honor" or GL.HonorPoints(event)) then
                rows[#rows + 1] = { record = record, event = event, at = eventTime(event), actor = eventActor(event), sequence = index }
            end
        end
        for index, note in ipairs(record.notes or {}) do
            if type(note) == "table" and type(note.text) == "string" then
                rows[#rows + 1] = { record = record, at = eventTime(note), actor = eventActor(note), sequence = #record.history + index, event = {
                    kind = "note", time = note.time, text = note.text, updatedAt = note.updatedAt,
                    actorGUID = note.actorGUID, actorName = note.actorName, note = note,
                } }
            end
        end
    end
    for index, event in ipairs(GL.db and GL.db.unassignedHonor or {}) do
        if type(event) == "table" and GL.HonorPoints(event) then
            rows[#rows + 1] = {event = event, at = eventTime(event), actor = eventActor(event), sequence = index}
        end
    end
    -- ponytail: one session-only index, built on demand and invalidated on writes.
    -- The history stays authoritative; no timer or persisted duplicate event log.
    journalIndex = rows
    return rows
end
-- The events and notes of one record, newest first, as GL.JournalEvents would list them.
function GL.RecordEvents(record)
    local result, now = {}, GL.Now()
    if type(record) ~= "table" then return result end
    for index, event in ipairs(record.history or {}) do
        if type(event) == "table" and (event.kind ~= "honor" or GL.HonorPoints(event)) and eventTime(event) <= now then
            result[#result + 1] = { event = event, at = eventTime(event), sequence = index }
        end
    end
    for index, note in ipairs(record.notes or {}) do
        if type(note) == "table" and type(note.text) == "string" and eventTime(note) <= now then
            result[#result + 1] = { at = eventTime(note), sequence = #(record.history or {}) + index, event = {
                kind = "note", time = note.time, text = note.text, updatedAt = note.updatedAt,
                actorGUID = note.actorGUID, actorName = note.actorName, note = note,
            } }
        end
    end
    table.sort(result, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.sequence > b.sequence
    end)
    return result
end
local function inScope(author, scope, actor)
    return scope == "all" or scope == "legacy" and not author or scope == "character" and actor and author == actor
end
local function periodFilter(options)
    local now = GL.Now()
    local period = options.period or "all"
    local year = tonumber(options.year)
    if not year or year % 1 ~= 0 or year < 1970 or year > 9999 then year = tonumber(GL.Safe(date, "%Y", now)) end
    local span = period == "week" and 7 * 86400 or period == "month" and 30 * 86400
    return function(event, at)
        at = at or eventTime(event)
        if at > now then return false end
        if span then return at >= now - span and at <= now end
        if period == "year" then return at > 0 and year and tonumber(GL.Safe(date, "%Y", at)) == year end
        return true
    end, tostring(period) .. ":" .. tostring(year) .. ":" .. (span and tostring(now) or "")
end
function GL.JournalYears()
    local years, present = {}, {}
    local current = tonumber(GL.Safe(date, "%Y", GL.Now()))
    if current then present[current] = true end
    local now = GL.Now()
    for _, row in ipairs(indexedJournal()) do
        if row.at > 0 and row.at <= now then
            local year = tonumber(GL.Safe(date, "%Y", row.at))
            if year then present[year] = true end
        end
    end
    for _, entry in pairs(type(GL.db.zoneExposure) == "table" and GL.db.zoneExposure or {}) do
        if type(entry) == "table" and type(entry.years) == "table" then
            for key in pairs(entry.years) do
                local year = tonumber(key)
                if year and current and year >= 1970 and year <= current then present[year] = true end
            end
        end
    end
    for year in pairs(present) do years[#years + 1] = year end
    table.sort(years, function(a, b) return a > b end)
    return years
end
function GL.JournalEvents(options)
    options = type(options) == "table" and options or {}
    local result, words, texts = {}, queryWords(options.query), {}
    local within = periodFilter(options)
    local actor, scope, kind = currentActor(), options.scope or "all", options.kind or "all"
    local rows = indexedJournal()
    if not journalSorted then
        table.sort(rows, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            local aKey, bKey = a.record and a.record.key or "", b.record and b.record.key or ""
            if aKey ~= bKey then return aKey < bKey end
            return a.sequence > b.sequence
        end)
        journalSorted = true
    end
    for _, row in ipairs(rows) do
        local event, record = row.event, row.record
        local category = (pvpFields[event.kind] or event.kind == "honor" or event.kind == "opening") and "pvp" or event.kind == "note" and "notes" or event.kind == "trade" and "trade" or "social"
        if not GL.IsGroupOnly(record) and within(event, row.at) and inScope(row.actor, scope, actor)
            and (kind == "all" or kind == category or kind == event.kind) then
            local match = true
            if #words > 0 then
                if record and not texts[record] then texts[record] = recordText(record) end
                local parts = { texts[record] }
                if type(event.text) == "string" then parts[#parts + 1] = event.text end
                addEventText(parts, event)
                match = matchesWords(table.concat(parts, "\n"), words)
            end
            if match then result[#result + 1] = { record = record, event = event } end
        end
    end
    return result
end

local function pvpEventKey(row, byOpponent)
    local event = row.event
    -- IDs link participants in one death. Without an ID we must count entries
    -- separately: matching timestamps do not prove that two reports are one death.
    if type(event.eventId) ~= "string" or event.eventId == "" then return event end
    return (row.actor or "legacy") .. "\031" .. event.kind .. "\031"
        .. ((byOpponent or event.kind ~= "death") and row.record.key or "") .. "\031" .. event.eventId
end
function GL.ContactMatchup(record, withHistory)
    local actor, now = currentActor(), GL.Now()
    local result = { kills = 0, deaths = 0, honor = 0, honorAwards = 0, bestHonor = 0,
        run = 0, recent = {}, indices = withHistory and {} or nil }
    if not actor or not record then return result end
    -- ponytail: only the open contact is read. Rebuild on demand so corrections and
    -- merged identities take effect without maintaining a second combat ledger.
    local entries, seen = {}, {}
    for i, event in ipairs(record.history or {}) do
        if type(event) == "table" and (GL.HonorPoints(event) or (event.kind == "kill" or event.kind == "death")
            and pvpFields[event.kind][event.confidence]) and not event.voided and event.voidReason ~= "battleground"
            and eventActor(event) == actor then
            local at = eventTime(event)
            local key = pvpEventKey({ record = record, actor = actor, event = event }, true)
            if at <= now then
                local row = seen[key]
                if not row then
                    row = { at = at, index = i, event = event }
                    seen[key], entries[#entries + 1] = row, row

                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.index < b.index
    end)
    local previous
    for i, row in ipairs(entries) do
        local kind, confidence = row.event.kind, row.event.confidence
        if kind == "honor" then
            sumHonor(result, row.event.honor)
        else
            local field = pvpFields[kind][confidence]
            result[field] = result[field] + 1
        end
        if withHistory then result.indices[#entries - i + 1] = row.index end
        if kind ~= "honor" and row.at > 0 and confidence == "confirmed" then
            result.run = result.lastKind == kind and result.run + 1 or 1
            result.lastKind = kind
            if previous and previous.event.kind == "death" and row.at > previous.at then
                if kind == "kill" then result.comeback = row.event
                elseif row.at - previous.at <= 180 then result.closeDeaths = row.event end
            end
            previous = row
        end
    end
    for i = #entries, 1, -1 do
        local row = entries[i]
        if row.event.kind ~= "honor" and row.at > 0 and row.event.confidence == "confirmed" then
            result.recent[#result.recent + 1] = row.event
            if #result.recent == 5 then break end
        end
    end
    return result
end
local function statisticsCopy(stats)
    local result = {}
    for key, value in pairs(stats) do
        if key == "topDeaths" or key == "opponents" then
            result[key] = {}
            for i, row in ipairs(value) do result[key][i] = { record = row.record, value = row.value, deaths = row.deaths, kills = row.kills } end
        elseif key == "mostKilled" or key == "mostDeaths" then result[key] = { record = value.record, value = value.value }
        else result[key] = value end
    end
    return result
end
function GL.PersonalStatistics(options)
    options = type(options) == "table" and options or {}
    local within, periodKey = periodFilter(options)
    local actor, actorName = currentActor()
    local scope = options.scope or "character"
    local key = periodKey .. ":" .. scope .. ":" .. (actor or "unknown")
    local now, nextAt = GL.Now()
    if personalStatistics and personalStatistics.key == key and now >= personalStatistics.at
        and (not personalStatistics.nextAt or now < personalStatistics.nextAt) then return statisticsCopy(personalStatistics.value) end
    local stats = { kills = 0, deaths = 0,
        honor = 0, honorAwards = 0, bestHonor = 0, unassignedHonor = 0,
        victims = 0, attackers = 0, initiated = 0, responded = 0, revengeKills = 0,
        initiatedKillsNoGrudge = 0, initiatedKillsGrudge = 0, responseKills = 0, unknownOpeningKills = 0,
        aggressions = 0, events = 0, unknownActorEvents = 0,
        unlinkedEvents = 0, currentActor = actor, actorName = actorName, scope = scope, topDeaths = {},
        -- The shape of your fights, for the archetypes of the Bilan (0.59.1): levels on both sides when
        -- known, deaths against several attackers, group victories, night fights, helping hands.
        levelDeaths = 0, higherDeaths = 0, levelKills = 0, lowerKills = 0, higherKills = 0,
        packDeaths = 0, groupKills = 0, nightFights = 0, assists = 0 }
    local helped = {}
    local counted, unknown, ranked, rankings = {}, {}, {}, { kill = {}, death = {} }
    local attackers, openings = {}, {}
    for _, row in ipairs(indexedJournal()) do
        local event, record = row.event, row.record
        local fields = pvpFields[event.kind]
        local at = row.at
        if (fields or event.kind == "honor" or event.kind == "opening") and not event.voided and at > now and (not nextAt or at < nextAt) then nextAt = at end
        if event.kind == "opening" and not event.voided and event.voidReason ~= "battleground" and within(event, at) and inScope(row.actor, scope, actor)
            and row.actor and type(event.encounterId) == "string" and (event.opener == "player" or event.opener == "opponent") then
            local key = row.actor .. "\031" .. record.key .. "\031" .. event.encounterId
            if not openings[key] then
                openings[key] = true
                local field = event.opener == "player" and "initiated" or "responded"
                stats[field] = stats[field] + 1
                if event.opener == "opponent" then attackers[record.key] = true end
            end
        elseif event.kind == "assist" and not event.voided and event.voidReason ~= "battleground" and within(event, at) and inScope(row.actor, scope, actor) then
            local id = pvpEventKey(row)
            if not helped[id] then
                helped[id] = true
                stats.assists = stats.assists + 1
            end
        elseif event.kind == "honor" and not event.voided and event.voidReason ~= "battleground" and within(event, at) and inScope(row.actor, scope, actor) then
            sumHonor(stats, event.honor)
            if not record then stats.unassignedHonor = stats.unassignedHonor + event.honor end
        elseif fields and not event.voided and event.voidReason ~= "battleground" and fields[event.confidence] and within(event, at) then
            local id = pvpEventKey(row)
            if not row.actor and not unknown[id] then
                unknown[id], stats.unknownActorEvents = true, stats.unknownActorEvents + 1
            end
            if inScope(row.actor, scope, actor) then
                if event.confidence == "confirmed" and (event.kind == "aggression" or event.kind == "death") then attackers[record.key] = true end
                counted[id] = counted[id] or row
                if not stats.firstAt or at < stats.firstAt then stats.firstAt = at end
                if not stats.lastAt or at > stats.lastAt then stats.lastAt = at end
                if event.confidence == "confirmed" and rankings[event.kind] then
                    local rankID = pvpEventKey(row, true)
                    if not ranked[rankID] then
                        ranked[rankID] = true
                        local rank = rankings[event.kind][record.key] or { record = record, value = 0 }
                        rank.value = rank.value + 1
                        rankings[event.kind][record.key] = rank
                    end
                end
            end
        end
    end
    for _ in pairs(attackers) do stats.attackers = stats.attackers + 1 end
    for _ in pairs(rankings.kill) do stats.victims = stats.victims + 1 end
    for id, row in pairs(counted) do
        local event = row.event
        local field = pvpFields[event.kind][event.confidence]
        stats[field], stats.events = stats[field] + 1, stats.events + 1
        if field == "kills" then
            local category = GL.KillOpeningCategory(row.record, event)
            stats[category] = stats[category] + 1
        end
        local combat = type(event.combat) == "table" and event.combat or {}
        local mine, theirs = tonumber(combat.playerLevel), tonumber(combat.opponentLevel)
        if field == "deaths" then
            if mine and theirs then
                stats.levelDeaths = stats.levelDeaths + 1
                if theirs >= mine + 2 then stats.higherDeaths = stats.higherDeaths + 1 end
            end
            if (tonumber(combat.opponents) or 1) >= 2 then stats.packDeaths = stats.packDeaths + 1 end
        elseif field == "kills" then
            if mine and theirs then
                stats.levelKills = stats.levelKills + 1
                if mine >= theirs + 2 then stats.lowerKills = stats.lowerKills + 1 end
                if theirs >= mine + 2 then stats.higherKills = stats.higherKills + 1 end
            end
            if combat.assist then stats.groupKills = stats.groupKills + 1 end
        end
        if field ~= "aggressions" and type(event.time) == "number" then
            local hour = type(date) == "function" and tonumber(date("%H", event.time))
            if hour and hour < 5 then stats.nightFights = stats.nightFights + 1 end
        end
        if type(id) == "table" then stats.unlinkedEvents = stats.unlinkedEvents + 1 end
    end
    for kind, records in pairs(rankings) do
        local field = kind == "kill" and "mostKilled" or "mostDeaths"
        for _, row in pairs(records) do
            local best = stats[field]
            if not best or row.value > best.value or row.value == best.value and row.record.key < best.record.key then stats[field] = row end
            if kind == "death" then
                -- Keep only the three displayed opponents, after deduplication and period filtering.
                for i = 1, 3 do
                    local other = stats.topDeaths[i]
                    if not other or row.value > other.value or row.value == other.value and row.record.key < other.record.key then
                        table.insert(stats.topDeaths, i, row)
                        stats.topDeaths[4] = nil
                        break
                    end
                end
            end
        end
    end
    -- Every opponent of the selection, for the detailed tables (23/11): your deaths first, then your
    -- victories, the name last so that the order never moves between two openings.
    local opponents, byKey = {}, {}
    for kind, records in pairs(rankings) do
        for recordKey, row in pairs(records) do
            local line = byKey[recordKey]
            if not line then
                line = { record = row.record, deaths = 0, kills = 0 }
                byKey[recordKey], opponents[#opponents + 1] = line, line
            end
            line[kind == "kill" and "kills" or "deaths"] = row.value
        end
    end
    for _, line in ipairs(opponents) do line.value = line.deaths end
    table.sort(opponents, function(a, b)
        if a.deaths ~= b.deaths then return a.deaths > b.deaths end
        if a.kills ~= b.kills then return a.kills > b.kills end
        return tostring(a.record.key) < tostring(b.record.key)
    end)
    stats.opponents = opponents
    -- One bounded result cache; changing a filter replaces it. Rolling windows
    -- expire each server second, so events at the boundary never linger in totals.
    personalStatistics = { key = key, value = stats, at = now, nextAt = nextAt }
    return statisticsCopy(stats)
end
function GL.PvPBreakdown(options, dimension)
    local subzones = dimension == "subzone"
    if dimension ~= "race" and dimension ~= "class" and dimension ~= "zone" and not subzones then return {} end
    options = type(options) == "table" and options or {}
    local parentZone = subzones and cleanName(options.zone)
    if subzones and not parentZone then return {} end
    local within, periodKey = periodFilter(options)
    local actor, scope, now = currentActor(), options.scope or "character", GL.Now()
    local key = periodKey .. ":" .. scope .. ":" .. (actor or "unknown")
    if subzones then key = key .. ":" .. parentZone end
    local cached = breakdownStatistics[dimension]
    if not cached or cached.key ~= key or now < cached.at or cached.nextAt and now >= cached.nextAt then
        local active, corrected, buckets, nextAt = {}, {}, {}
        for _, row in ipairs(indexedJournal()) do
            local event = row.event
            if (event.kind == "kill" or event.kind == "death") and pvpFields[event.kind][event.confidence]
                and event.voidReason ~= "battleground" and inScope(row.actor, scope, actor) then
                if row.at > now and (not nextAt or row.at < nextAt) then nextAt = row.at end
                if within(event, row.at) then
                    local token, name = cleanName(event[dimension]), cleanName(event[dimension .. "Name"])
                    local zone = subzones and cleanName(event.zone)
                    if subzones and (not zone or zone == "?") then zone = "unknown" end
                    if (dimension == "zone" or subzones) and (token == "?" or token == zone) then token = nil end
                    local category = token or name and "name:" .. name:lower() or "unknown"
                    local label = name or token or "Inconnue"
                    local counts = event.voided and corrected or active
                    local id = pvpEventKey(row)
                    local previous = counts[id]
                    if not previous then
                        counts[id] = { key = category, label = label, raceID = dimension == "race" and event.raceID or nil, kind = event.kind, confidence = event.confidence, zone = zone }
                    else
                        -- Group all participants before filtering by district.
                        if subzones and previous.zone ~= zone then
                            previous.zone = (zone == "unknown" or previous.zone == "unknown") and "unknown" or "mixed"
                        end
                        if previous.key ~= category then
                            previous.raceID = nil
                            previous.key = (previous.key == "unknown" or category == "unknown") and "unknown" or "mixed"
                            previous.label = previous.key == "unknown" and "Inconnue" or (dimension == "zone" or subzones) and "Plusieurs lieux" or "Groupe mixte"
                        elseif label < previous.label then previous.label = label end
                    end
                end
            end
        end
        for _, counts in ipairs({ active, corrected }) do
            for _, entry in pairs(counts) do
                if not subzones or entry.zone == parentZone then
                    local bucket = buckets[entry.key] or { key = entry.key, label = entry.label, kills = 0, deaths = 0,
                        correctedKills = 0, correctedDeaths = 0 }
                    local field = counts == corrected and (entry.kind == "kill" and "correctedKills" or "correctedDeaths")
                        or pvpFields[entry.kind][entry.confidence]
                    bucket.raceID = bucket.raceID or entry.raceID
                    bucket[field] = bucket[field] + 1
                    if entry.label < bucket.label then bucket.label = entry.label end
                    buckets[entry.key] = bucket
                end
            end
        end
        local rows = {}
        for _, bucket in pairs(buckets) do rows[#rows + 1] = bucket end
        table.sort(rows, function(a, b)
            local av, bv = a.kills + a.deaths, b.kills + b.deaths
            if av ~= bv then return av > bv end
            if a.label ~= b.label then return a.label < b.label end
            return a.key < b.key
        end)
        -- ponytail: one result per dimension, replaced when its filters change.
        -- Snapshots are never backfilled from a player's later identity or guild.
        cached = { key = key, at = now, nextAt = nextAt, rows = rows }
        breakdownStatistics[dimension] = cached
    end
    local result = {}
    for _, row in ipairs(cached.rows) do
        local copy = {}
        for field, value in pairs(row) do copy[field] = value end
        result[#result + 1] = copy
    end
    return result
end
function GL.Settings() return GL.db and GL.db.settings or defaults end
local function settingValue(key, value)
    if defaults[key] == nil or type(value) ~= type(defaults[key]) then return nil end
    if key == "listSort" and not listSorts[value] or key == "listDetail" and not listDetails[value] then return nil end
    if type(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return nil end
        if key == "alertCooldown" then value = math.max(15, math.min(3600, value))
        elseif key == "iconSize" then value = math.max(12, math.min(40, value))
        elseif key == "grudgeAggression" or key == "grudgeDeath" or key == "grudgeVictory" then
            value = math.max(0, math.min(10, math.floor(value + 0.5)))
        elseif key == "readingScale" then value = math.max(0.85, math.min(1.25, value))
        elseif key == "minimapAngle" then value = value % 360 end
    end
    return value
end
function GL.SetSetting(key, value)
    if not GL.db then return false end
    value = settingValue(key, value)
    if value == nil then return false end
    local previous = GL.db.settings[key]
    GL.db.settings[key] = value
    -- New weights apply to every automatic balance at once; notes, counters and history are untouched.
    if (key == "grudgeAggression" or key == "grudgeDeath" or key == "grudgeVictory") and previous ~= value then
        for _, record in pairs(GL.db.players or {}) do
            if type(record) == "table" and type(record.pvp) == "table" then refreshReputation(record) end
        end
        invalidateJournal()
    end
    GL.Emit("SETTINGS")
    return true
end
-- One book per faction (0.54.0, the owner's rule: "si tu changes de faction, tu changes de tout").
-- On a PvP realm an account only ever plays one faction, so nothing changes. On a PvE realm a
-- Horde character and an Alliance character each keep their own book: players, names, opinions of
-- guilds, honor without an opponent and archived battleground sheets. The book not in use waits,
-- untouched, in GL.db.books. Settings, guild spaces and per-character data stay common to the
-- account: they are already kept per guild or per character.
local BOOK_KEYS = { "players", "aliases", "guilds", "unassignedHonor", "battlegroundArchive" }
local OTHER_SIDE = { Alliance = "Horde", Horde = "Alliance" }
local FACTION_NAMES = { Alliance = "Alliance", Horde = "Horde", Alianza = "Alliance", Horda = "Horde" }
local function playerFaction()
    local faction = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    return OTHER_SIDE[faction] and faction or nil
end
local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = deepCopy(item) end
    return copy
end
-- The kinds of facts that tell a character's side: you fight the other faction, you group and
-- trade with your own.
local FOUGHT = { kill = true, death = true, aggression = true, assist = true, opening = true }
local SIDED = { grouped = true, group = true, trade = true }
-- Which faction each of your characters played, from the facts they signed. A character seen since
-- 0.54.0 is known for sure; the others are worked out by a vote over all their facts.
local function actorFactions()
    local votes = {}
    for _, record in pairs(GL.db.players) do
        local side = type(record) == "table" and FACTION_NAMES[record.faction]
        for _, e in ipairs(side and type(record.history) == "table" and record.history or {}) do
            local actor = type(e) == "table" and type(e.actorGUID) == "string" and e.actorGUID
            local vote = actor and (FOUGHT[e.kind] and OTHER_SIDE[side] or SIDED[e.kind] and side)
            if vote then
                votes[actor] = votes[actor] or { Alliance = 0, Horde = 0 }
                votes[actor][vote] = votes[actor][vote] + 1
            end
        end
    end
    local result = {}
    for actor, count in pairs(votes) do
        if count.Horde > count.Alliance then
            result[actor] = "Horde"
        elseif count.Alliance > count.Horde then
            result[actor] = "Alliance"
        end
    end
    for actor, faction in pairs(GL.db.characterFactions) do
        if OTHER_SIDE[faction] then result[actor] = faction end
    end
    return result
end
-- A sheet's counters, counted again from its facts, after its history was cut in two.
local function counted(record)
    local pvp, seen, groups, assists = { kills = 0, deaths = 0, aggressions = 0 }, {}, 0, 0
    for _, e in ipairs(record.history) do
        if type(e) == "table" and not e.voided and e.voidReason ~= "battleground" then
            local field = pvpFields[e.kind] and pvpFields[e.kind][e.confidence]
            local id = field and e.eventId and (field .. ":" .. tostring(e.eventId))
            if field and not (id and seen[id]) then
                if id then seen[id] = true end
                pvp[field] = pvp[field] + 1
            end
            if e.kind == "grouped" or e.kind == "group" then groups = groups + 1 end
            if e.kind == "assist" then assists = assists + 1 end
        end
    end
    return pvp, groups, assists
end
-- A sheet cut in two: each copy counts its own facts. What the old counters held beyond the facts
-- (older events never written in the history) stays with the copy kept in the current book, and
-- the old counters are kept for reference. Nothing is lost in the sum.
local function recount(kept, copy)
    local before = { pvp = deepCopy(kept.pvp), groupCount = kept.groupCount, assists = kept.assists }
    local keptPvp, keptGroups, keptAssists = counted(kept)
    local copyPvp, copyGroups, copyAssists = counted(copy)
    for _, field in ipairs({ "kills", "deaths", "aggressions" }) do
        local old = tonumber(type(before.pvp) == "table" and before.pvp[field]) or 0
        keptPvp[field] = keptPvp[field] + math.max(0, old - keptPvp[field] - copyPvp[field])
    end
    keptGroups = keptGroups + math.max(0, (tonumber(before.groupCount) or 0) - keptGroups - copyGroups)
    kept.pvp, kept.groupCount, kept.assists = keptPvp, keptGroups, keptAssists > 0 and keptAssists or nil
    copy.pvp, copy.groupCount, copy.assists = copyPvp, copyGroups, copyAssists > 0 and copyAssists or nil
    kept.migrated5, copy.migrated5 = before, before
    -- An opinion belongs to the side whose history holds it (review 0.58.5): each copy takes its
    -- own last opinion, or none, and the score follows the facts of that side.
    local function ownOpinion(record)
        for i = #record.history, 1, -1 do
            local e = record.history[i]
            if type(e) == "table" and e.kind == "reaction" and e.reaction then
                record.reaction = e.reaction
                record.reactionSource = e.source == "automatic" and "automatic" or "manual"
                return
            elseif type(e) == "table" and e.kind == "reputation" and e.source ~= "emote" then
                local score = GL.Clean(e.reputation, "number")
                if score then
                    record.reputation = score
                    record.reaction = score > 0 and "friend" or score <= -10 and "enemy" or score < 0 and "warning" or "neutral"
                    record.reactionSource = "manual"
                    return
                end
            end
        end
        record.reaction, record.reactionSource = nil, "automatic"
        record.reputation = GL.AutomaticBalance(record)
    end
    ownOpinion(kept)
    ownOpinion(copy)
end
-- Migration 5: a book written by characters of both factions is cut in two. Each fact and each note
-- goes to the book of the character who wrote it; a sheet with facts on both sides is copied, each
-- copy keeping its own facts. Facts without a known author stay in the current book. Nothing is
-- deleted. Returns how many sheets moved or were cut.
local function splitBook(current)
    local factions, other = actorFactions(), OTHER_SIDE[current]
    -- A split cut short (an error, a crash) left part of the sheets in the other book: they are kept
    -- and this pass adds to them (audit 24/11).
    local away = type(GL.db.books[other]) == "table" and GL.db.books[other]
        or { players = {}, aliases = {}, guilds = deepCopy(GL.db.guilds), unassignedHonor = {} }
    for _, field in ipairs({ "players", "aliases", "unassignedHonor" }) do
        if type(away[field]) ~= "table" then away[field] = {} end
    end
    GL.db.books[other] = away
    -- Facts without a known author (older versions) go by the opponent's faction: you fight the
    -- other side and group with your own. Unknown both ways: they stay in the current book.
    local function sideOf(record, e)
        local author = e.actorGUID and factions[e.actorGUID]
        if author then return author end
        local side = FACTION_NAMES[record.faction]
        if not side then return current end
        if FOUGHT[e.kind] then return OTHER_SIDE[side] end
        if SIDED[e.kind] then return side end
        return current
    end
    local moved = 0
    for key, record in pairs(GL.db.players) do
        if type(record) == "table" then
            local kept, sent, keptNotes, sentNotes = {}, {}, {}, {}
            for _, e in ipairs(type(record.history) == "table" and record.history or {}) do
                if type(e) == "table" and sideOf(record, e) == other then
                    sent[#sent + 1] = e
                else
                    kept[#kept + 1] = e
                end
            end
            for _, note in ipairs(type(record.notes) == "table" and record.notes or {}) do
                if type(note) == "table" and factions[note.actorGUID] == other then
                    sentNotes[#sentNotes + 1] = note
                else
                    keptNotes[#keptNotes + 1] = note
                end
            end
            if #sent + #sentNotes > 0 then
                moved = moved + 1
                if #kept + #keptNotes == 0 then
                    away.players[key] = record
                    GL.db.players[key] = nil
                else
                    local copy = deepCopy(record)
                    copy.history, copy.notes = sent, sentNotes
                    away.players[key] = copy
                    record.history, record.notes = kept, keptNotes
                    recount(record, copy)
                end
            end
        end
    end
    -- Honor without an opponent follows the character who earned it.
    if type(GL.db.unassignedHonor) == "table" then
        local stay = {}
        for _, e in ipairs(GL.db.unassignedHonor) do
            if type(e) == "table" and factions[e.actorGUID] == other then
                away.unassignedHonor[#away.unassignedHonor + 1] = e
            else
                stay[#stay + 1] = e
            end
        end
        GL.db.unassignedHonor = stay
    end
    -- Names are indexed again in both books: two players of the same name may now be apart.
    if moved > 0 then GL.db.aliases = {} end
    return moved
end
-- Opens the book of the faction you play. True when the book in use changed.
local function selectBook()
    local faction = playerFaction()
    local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if not faction then return false end
    if me then GL.db.characterFactions[me] = faction end
    if GL.db.book == faction then return false end
    if GL.db.book == nil then
        -- Not before the game gives your own identifier: your facts are never left to a vote.
        if not me then return false end
        local moved = splitBook(faction)
        GL.db.book = faction
        GL.db.migrations[5] = GL.Now()
        return moved > 0
    end
    local stash = {}
    for _, key in ipairs(BOOK_KEYS) do stash[key] = GL.db[key] end
    GL.db.books[GL.db.book] = stash
    local book = type(GL.db.books[faction]) == "table" and GL.db.books[faction] or {}
    for _, key in ipairs(BOOK_KEYS) do GL.db[key] = book[key] end
    GL.db.books[faction] = nil
    GL.db.book = faction
    return true
end
-- Reads the book in use: each sheet is checked, normalised and indexed by name. Run again when
-- the book of the other faction is opened.
local function loadSheet(key, record, migratePvP)
    record.key = key
    if migratePvP or type(record.pvp) == "table" and (record.pvp.probableDeaths or record.pvp.probableKills or record.pvp.probableAggressions) then
        local pvp = record.pvp
        if type(pvp) == "table" then
            for old, field in pairs({probableDeaths="deaths", probableKills="kills", probableAggressions="aggressions"}) do
                -- Migration 1 keeps the probable counters it merges, so the difference stays readable.
                if tonumber(pvp[old]) then
                    record.migrated1 = record.migrated1 or {}
                    record.migrated1[old] = (record.migrated1[old] or 0) + tonumber(pvp[old])
                end
                pvp[field] = (tonumber(pvp[field]) or 0) + (tonumber(pvp[old]) or 0)
                pvp[old] = nil
            end
        end
        local seen = {}
        for _, event in ipairs(type(record.history) == "table" and record.history or {}) do
            if type(event) == "table" and event.confidence == "probable" then
                -- The event keeps its former nature and evidence: a deduction is never shown as a fact.
                event.migrated1 = event.migrated1 or { confidence = "probable", evidence = event.evidence }
                event.confidence = "confirmed"
                if event.kind == "death" and type(event.evidence) == "string" and event.evidence:find("Participation probable", 1, true) then
                    event.evidence = "Participation à l’attaque ayant causé votre mort."
                end
            end
            if type(event) == "table" and pvpFields[event.kind] and event.eventId and not event.voided then
                local field = pvpFields[event.kind][event.confidence]
                if field and seen[event.eventId] == field then
                    event.voided, event.voidReason = true, "duplicate"
                    if type(pvp) == "table" then pvp[field] = math.max(0, (pvp[field] or 0) - 1) end
                elseif field then seen[event.eventId] = field end
            end
        end
    end
    normalize(record)
    local guid = record.guid or key:match("^guid:(Player%-%d+%-%x+)$")
    local identity = GL.IdentityFromName(record.name, record.surname, guid)
    if not identity or not identity.alias then identity = GL.IdentityFromName(record.fullName, nil, guid) end
    if identity and identity.key == key then
        record.guid, record.fullName = record.guid or identity.guid, record.fullName or identity.fullName
        indexAlias(identity.alias, key)
    end
    if GrudgeLedgerArmory then GL.ArmoryProfile(record, true) end
end
local function quarantineSheet(key, record)
    GL.db.quarantine = GL.db.quarantine or {}
    GL.db.quarantine[key] = record
    GL.db.players[key] = nil
    GL.Debug(L("Entrée sauvegardée invalide conservée dans quarantine : ") .. tostring(key))
end
local function loadBook(migratePvP)
    for key, record in pairs(GL.db.players) do
        if type(key) == "string" and type(record) == "table" then
            -- A sheet that raises an error while it is read goes to the quarantine, kept as it is
            -- (audit 13/12): one damaged sheet no longer stops the book, READY and the tracker.
            local ok, err = pcall(loadSheet, key, record, migratePvP)
            if not ok then
                GL.Debug("loadBook " .. tostring(key) .. ": " .. tostring(err))
                for alias, aliasKey in pairs(GL.db.aliases) do
                    if aliasKey == key then GL.db.aliases[alias] = nil end
                end
                quarantineSheet(key, record)
            end
        else
            quarantineSheet(key, record)
        end
    end
end
-- After the book changed: the caches of the previous one are dropped and the new one is read.
local function reopenBook()
    invalidateJournal()
    guildStatistics = nil
    for _, key in ipairs({ "players", "aliases", "guilds" }) do
        GL.db[key] = type(GL.db[key]) == "table" and GL.db[key] or {}
    end
    for _, key in ipairs({ "unassignedHonor", "battlegroundArchive" }) do
        if GL.db[key] ~= nil and type(GL.db[key]) ~= "table" then
            GL.db.quarantine = GL.db.quarantine or {}
            GL.db.quarantine[key], GL.db[key] = GL.db[key], nil
        end
    end
    -- A name that points to a sheet now in the other book is forgotten, so it can be given again.
    for alias, key in pairs(GL.db.aliases) do
        if type(key) == "string" and not GL.db.players[key] then GL.db.aliases[alias] = nil end
    end
    loadBook(false)
end
-- At login the faction is known for sure: the right book is opened if it was not yet.
function GL.SelectBook()
    if not GL.db or not selectBook() then return false end
    reopenBook()
    GL.Emit("CHANGED")
    return true
end
local function initDB()
    invalidateJournal()
    observations, observationCount, guildStatistics = {}, 0, nil
    socialTotals = setmetatable({}, { __mode = "k" })
    guildSightings, deletedGuildSightings = {}, {}
    traceLast = {}
    if type(GrudgeLedgerDB) ~= "table" then GrudgeLedgerDB = {} end
    GL.db = GrudgeLedgerDB
    -- Numbered migrations (audit 0.12.0, problem 6). The three older markers count as done:
    -- 1 schema 2 (probable merged into confirmed), 2 battleground cleanup, 3 grimoire font.
    if GL.db.migrations ~= nil and type(GL.db.migrations) ~= "table" then
        GL.db.quarantine = type(GL.db.quarantine) == "table" and GL.db.quarantine or {}
        GL.db.quarantine.migrations = GL.db.migrations
        GL.db.migrations = nil
    end
    GL.db.migrations = GL.db.migrations or {}
    local migrations = GL.db.migrations
    GL.db.books = type(GL.db.books) == "table" and GL.db.books or {}
    GL.db.characterFactions = type(GL.db.characterFactions) == "table" and GL.db.characterFactions or {}
    if GL.db.schema == 2 then migrations[1] = migrations[1] or 0 end
    if GL.db.battlegroundCleanupVersion == 1 then migrations[2] = migrations[2] or 0 end
    if GL.db.grimoireFontDefaultApplied then migrations[3] = migrations[3] or 0 end
    local migratePvP = GL.db.schema ~= 2
    GL.db.players = type(GL.db.players) == "table" and GL.db.players or {}
    if GL.db.unassignedHonor ~= nil and type(GL.db.unassignedHonor) ~= "table" then
        GL.db.quarantine = GL.db.quarantine or {}
        GL.db.quarantine.unassignedHonor, GL.db.unassignedHonor = GL.db.unassignedHonor, nil
    end
    GL.db.aliases = type(GL.db.aliases) == "table" and GL.db.aliases or {}
    local now = GL.Now()
    for key, stamp in pairs(type(GL.db.armoryRequests) == "table" and GL.db.armoryRequests or {}) do
        if type(stamp) ~= "number" or now - stamp > 7 * 86400 then GL.db.armoryRequests[key] = nil end
    end
    GL.db.guilds = type(GL.db.guilds) == "table" and GL.db.guilds or {}
    GL.db.settings = type(GL.db.settings) == "table" and GL.db.settings or {}
    -- Start the new reading style once per account, including older journals.
    -- A later explicit choice of the native game font survives reloads.
    if not GL.db.grimoireFontDefaultApplied then
        GL.db.settings.readableFont = defaults.readableFont
        GL.db.grimoireFontDefaultApplied = true
    end
    -- Migration 4 (0.42.0), "a life for a life". Weights left at the old defaults (aggression 5,
    -- death 5, victory fixed at 1) move to the new ones; weights the player chose are kept, and only
    -- the victory, which had no setting, takes its new default. What was replaced is kept.
    local reweighed = false
    -- A lost list of migrations (audit 13/12) must not replay this one over the player's own weights:
    -- the victory's setting, born with it, and the weights it kept say that it already ran.
    if not migrations[4] and (GL.db.replacedWeights ~= nil or GL.db.settings.grudgeVictory ~= nil) then
        migrations[4] = 0
    end
    if not migrations[4] then
        local settings = GL.db.settings
        if type(settings.grudgeAggression) == "number" or type(settings.grudgeDeath) == "number" then
            GL.db.replacedWeights = { aggression = settings.grudgeAggression, death = settings.grudgeDeath, victory = 1 }
            if settings.grudgeAggression == 5 and settings.grudgeDeath == 5 then settings.grudgeAggression = defaults.grudgeAggression end
            reweighed = true
        end
        migrations[4] = GL.Now()
    end
    for key, value in pairs(defaults) do
        local saved = settingValue(key, GL.db.settings[key])
        if saved == nil then saved = value end
        GL.db.settings[key] = saved
    end
    loadBook(migratePvP)
    -- The book of the faction you play (migration 5 the first time). Read again when it changed.
    if selectBook() then reopenBook() end
    GL.db.schema = 2
    migrations[1] = migrations[1] or GL.Now()
    cleanBattlegroundHistory()
    migrations[2] = migrations[2] or (GL.db.battlegroundCleanupVersion == 1 and GL.Now() or nil)
    migrations[3] = migrations[3] or (GL.db.grimoireFontDefaultApplied and GL.Now() or nil)
    if reweighed then
        for _, record in pairs(GL.db.players) do
            if type(record) == "table" and type(record.pvp) == "table" then refreshReputation(record) end
        end
    end
end
-- An error while the journal is opened is noted for /gl debug and READY is still told (audit 13/12):
-- without it the tracker listened to nothing and no fight of the session was counted.
function GL.InitDB()
    local ok, err = pcall(initDB)
    if not ok then GL.Debug("InitDB: " .. tostring(err)) end
    GL.Emit("READY")
end
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
-- Not every client knows this event: registering an unknown one raises an error.
pcall(boot.RegisterEvent, boot, "NEUTRAL_FACTION_SELECT_RESULT")
boot:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "NEUTRAL_FACTION_SELECT_RESULT" then
        GL.SelectBook()
        return
    end
    if name == ADDON then GL.InitDB() boot:UnregisterEvent("ADDON_LOADED") end
end)

local armoryRegions = {"us", "kr", "eu", "tw"}
function GL.ArmoryRegion()
    return armoryRegions[GL.Safe(GetCurrentRegion)]
end
local function matchesContact(record, profile, region, alias)
    if type(profile) ~= "table" then return false end
    local class = type(profile.identity) == "table" and profile.identity.classFile
    if record.class and type(class) == "string" and record.class ~= class:gsub("_", "") then return false end
    if not profile.alias then return true end
    if not region or profile.region ~= region or profile.alias ~= alias or (GL.db and GL.db.aliases[alias] == false) then return false end
    if not record.guid then return true end
    local hex = record.guid:match("^Player%-%d+%-0*(%x+)$")
    return hex and hex:lower() == profile.characterHex
end

-- Resolve catalog indices before saving a journal snapshot. Each import can renumber items.
local rememberedProfiles = setmetatable({}, {__mode="k"})
local brokenCatalogs = setmetatable({}, {__mode="k"})
local function localArmoryProfile(record, remember)
    if not record then return end
    local archive = GrudgeLedgerArmory
    local profiles = type(archive) == "table" and archive.profiles
    local imported = profiles and profiles[record.guid]
    local saved = record.armorySnapshot
    local alias, region
    if (not imported and profiles) or (type(imported) == "table" and imported.alias) or (type(saved) == "table" and saved.alias) then
        alias = record.fullName and ("name:" .. record.fullName:lower())
        region = GL.ArmoryRegion()
        if region and alias and not imported then imported = profiles and profiles[region .. ":" .. alias] end
    end
    if not matchesContact(record, imported, region, alias) then imported = nil end
    if not matchesContact(record, saved, region, alias) then saved = nil end
    if not imported or (saved and (brokenCatalogs[imported] or (saved.updated or 0) > (imported.updated or 0)
        or (next(saved.gear or {}) and not next(imported.gear or {}))
        or (next(saved.stats or {}) and not next(imported.stats or {}))
        or (next(saved.trees or {}) and not next(imported.trees or {})))) then return saved end
    if remember and rememberedProfiles[record] ~= imported then
        local snapshot = {}
        for key, value in pairs(imported) do snapshot[key] = value end
        snapshot.body, snapshot.portrait = nil, nil
        snapshot.gear = {}
        for slot, index in pairs(imported.gear or {}) do
            snapshot.gear[slot] = archive.items and archive.items[index]
            if not snapshot.gear[slot] then
                brokenCatalogs[imported] = true
                return saved or imported
            end
        end
        record.armorySnapshot, rememberedProfiles[record] = snapshot, imported
    end
    return imported
end
-- The sheets that came with the addon register here: fn(record, own profile or nil) returns the one to show.
local packagedSheet
function GL.SetPackagedSheets(fn) packagedSheet=fn end
-- kept: "own" is only what this client read itself, "shared" adds the guild's sheets. Both leave out the
-- sheets that came with the addon (PublicSheets.lua), never saved nor sent. Without it: everything.
function GL.ArmoryProfile(record, remember, kept)
    local profile=localArmoryProfile(record,remember)
    if not record or kept=="own" then return profile end
    if not kept and packagedSheet then profile=packagedSheet(record,profile) end
    if GL.SharedDossiers then return GL.SharedDossiers.Merge(record,profile) end
    return profile
end
function GL.ArmoryItem(record,slot,kept)
    local profile=GL.ArmoryProfile(record,false,kept)
    local item=profile and profile.gear and profile.gear[slot]
    if type(item)=="table" then return item end
    return item and GrudgeLedgerArmory and GrudgeLedgerArmory.items and GrudgeLedgerArmory.items[item]
end

function GL.ArmoryItemLink(item)
    local ref=item and item.ref
    if type(ref)~="string" or #ref>768 or not ref:match("^item:%d+[%d:]*$") then return end
    local expected={strsplit(":",ref:sub(6))}
    local bonuses=tonumber(expected[13]) or 0
    if bonuses>64 or tonumber(expected[1])~=item.id then return end
    local _,link=GL.Safe(C_Item and C_Item.GetItemInfo or GetItemInfo,ref)
    local payload=type(link)=="string" and link:match("|Hitem:([%d:%-]+)|h")
    if not payload then return end
    -- GetItemInfo may fill viewer level/spec. Verify the fields that identify the archived variant.
    local actual={strsplit(":",payload)}
    for i=1,13+bonuses do
        if (i<=7 or i>=12) and (tonumber(expected[i]) or 0)~=(tonumber(actual[i]) or 0) then return end
    end
    return link
end
-- Shared presentation for the compact PvP summary. Armory item/talent icon
-- numbers are Blizzard texture IDs and can also be passed to SetTexture.
GL.ArmoryStatInfo = {
    {"HEALTH", "Vie", "Interface\\Icons\\inv_potion_54"},
    {"MANA", "Mana", "Interface\\Icons\\inv_potion_76"},
    {"ARMOR", "Armure", "Interface\\Icons\\inv_chest_plate04"},
    {"ATTACKPOWER", "Puissance d’attaque", "Interface\\Icons\\ability_meleedamage"},
    {"SPELLPOWER", "Puissance des sorts", "Interface\\Icons\\spell_nature_lightning"},
}
if SlashCmdList then
    SLASH_GLPROFILE1, SLASH_GLPROFILE2, SLASH_GLPROFILE3 = "/glfiche", "/gldossier", "/glficha"
    SlashCmdList.GLPROFILE=function(input)
        local cmd,arg=input:match("^%s*(%S*)%s*(.-)%s*$")
        local aliases={share="partager", compartir="partager", follow="suivre", seguir="suivre", stop="arreter", parar="arreter"}
        cmd=aliases[cmd] or cmd
        if cmd=="partager" and (arg=="oui" or arg=="non" or arg=="on" or arg=="off" or arg=="sí" or arg=="si" or arg=="no") then
            if not GL.Bounties or not GL.Safe(GetGuildInfo,"player") then GL.Print(L("Guilde indisponible.")); return end
            local enabled=arg=="oui" or arg=="on" or arg=="sí" or arg=="si"
            GL.Bounties.ShareFights(enabled)
            GL.Print(enabled and L("Partage des combats activé.") or L("Partage des combats désactivé."))
            return
        end
        local identity=GL.Identity("target")
        local record=arg~="" and GL.Get("guid:"..arg) or (arg=="" and identity and GL.Get(identity))
        if cmd=="suivre" and not record and arg=="" and identity then record=GL.Remember(identity) end
        if not record then GL.Print(L("Sélectionnez un personnage ou indiquez son GUID.")); return end
        if cmd=="suivre" or cmd=="arreter" then
            record.followEncounter=cmd=="suivre" or nil
            GL.Print((record.followEncounter and L("Suivi activé : ") or L("Suivi arrêté : "))..record.fullName)
            return
        end
        if GL.Bounties then
            local wins,losses=GL.Bounties.GuildFights(record.guid)
            GL.Print(record.fullName.." — "..((wins+losses==0) and L("Aucun résultat partagé") or L("Victoires de la guilde : %d · Morts de la guilde : %d"):format(wins,losses)))
        end
        local profile=GL.ArmoryProfile(record)
        if not profile then GL.Print(L("Aucun relevé Armurerie importé.")); return end
        if profile.updated then GL.Print(L("Armurerie · ")..date("%d/%m/%Y %H:%M",math.floor(profile.updated/1000))) end
        if profile.honorableKills~=nil then GL.Print(L("Victoires honorables : ")..profile.honorableKills) end
        if profile.pvpRank~=nil then GL.Print(L("Rang JcJ : ")..profile.pvpRank) end
        local summary={}
        for _,stat in ipairs(GL.ArmoryStatInfo) do
            local amount=profile.stats and profile.stats[stat[1]]
            if type(amount)=="number" then summary[#summary+1]=L(stat[2]).." "..amount end
        end
        if #summary>0 then GL.Print(table.concat(summary," · ")) end
        if profile.achievements then
            GL.Print(L("Hauts faits JcJ obtenus : ")..#profile.achievements)
            for _,a in ipairs(profile.achievements) do
                GL.Print(a.name..(a.accountWide and L(" (compte)") or ""))
            end
        end
        for _,tree in ipairs(profile.trees or {}) do
            local ranks={}
            for _,t in ipairs(tree.talents or {}) do ranks[#ranks+1]=t[2].." "..t[3] end
            GL.Print(tree.name.." ("..tree.points..") : "..table.concat(ranks,", "))
        end
        local slots={}
        for slot in pairs(profile.gear or {}) do slots[#slots+1]=slot end
        table.sort(slots)
        for _,slot in ipairs(slots) do
            local item=GL.ArmoryItem(record,slot)
            if item then
                local values={}
                local link=GL.ArmoryItemLink(item)
                if link and not item.stats then
                    local stats=GL.Safe(C_Item and C_Item.GetItemStats or GetItemStats,link) or {}
                    for key,amount in pairs(stats) do values[#values+1]=tostring(amount).." "..(_G[key] or key) end
                    table.sort(values)
                end
                if item.armor then values[#values+1]=tostring(item.armor.value)..L(" armure") end
                for _,stat in ipairs(item.stats or {}) do
                    values[#values+1]=stat.display and stat.display.display_string or tostring(stat.value).." "..stat.type.name
                end
                GL.Print((link or item.name or tostring(item.id)).." "..table.concat(values,", "))
            end
        end
    end
end
