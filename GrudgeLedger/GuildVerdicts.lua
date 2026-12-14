-- The guild's opinion of another guild (0.63.0; plan and review of 28/11), worked out from the lines
-- its members share (GuildStandings.lua). Nobody sets it: the same lines give the same opinion in
-- every member's game. A state, the labels that give the guild its character, and the reason in
-- plain words.
-- The fights speak through the threat only, the players through their voices only (a fight never
-- makes a voice: it would count twice). The fights come first: above the hostile threshold no
-- number of friendly voices makes a guild an ally. One voice alone gives "well seen" or "ill seen",
-- never an ally nor an enemy.
local GL = GrudgeLedger
local V = GL.GuildStandings
local K = V.Knobs
local L = GL.L
local DAY = 86400
-- The thresholds, on the threat brought to the guild's size (V.Scale).
K.war, K.hostile, K.calm, K.wary = 8, 2, 1, 0.5
K.cold = 21 * DAY -- no fight for that long: the trail is cold, as on the wanted posters
K.fresh = 7 * DAY -- a first fact that recent: a newcomer

-- How the thresholds grow with the guild: 1 up to four players sharing, 2 at sixteen, 3.5 at fifty.
-- The ordinary wear of a large guild must not put every guild it meets at war.
function V.Scale(sharing)
    return math.sqrt(math.max(tonumber(sharing) or 1, 4) / 4)
end

-- The states, from the worst to the best, with the colour of their label.
V.States = {
    -- Three reds a glance tells apart (design critique, 28/11): crimson with a brass word, orange, ochre.
    war = { label = "En guerre", color = { 0.55, 0.07, 0.06 }, ink = { 0.96, 0.82, 0.52 }, hostile = true },
    hostile = { label = "Hostile", color = { 0.80, 0.30, 0.14 }, hostile = true },
    disliked = { label = "Mal vue", color = { 0.66, 0.46, 0.14 }, hostile = true },
    split = { label = "Partagée", color = { 0.42, 0.33, 0.50 } },
    quiet = { label = "Sans histoire", color = { 0.42, 0.36, 0.28 } },
    liked = { label = "Bien vue", color = { 0.26, 0.42, 0.22 }, friendly = true },
    allied = { label = "Alliée", color = { 0.14, 0.38, 0.30 }, friendly = true },
}
V.Tags = {
    heating = "Ça chauffe", hunter = "Un chasseur parmi eux", pack = "Meute", nemesis = "Bête noire", rival = "Rivale",
    prey = "Proie", barkers = "Chiens qui aboient", answering = "Ils nous répondent", neighbours = "Bons voisins",
    newcomer = "Nouvelle venue", cold = "Piste froide",
}

-- g: one entry of V.Summary(). sharing: the players who share at least one line.
function V.Verdict(g, sharing)
    local n = math.max(1, tonumber(sharing) or 1)
    local k = V.Scale(n)
    local m, pour, contre = g.threat / k, g.pour, g.contre
    local harm, several = g.deaths + g.aggressions, n >= 2
    local state
    if several and m >= K.war and g.touched >= math.min(3, math.max(2, math.ceil(n / 4))) then
        state = "war"
    elseif m >= K.hostile or contre >= math.max(2, 2 * pour) then
        state = "hostile"
    elseif several and pour >= 1 and contre >= 1 and math.min(pour, contre) >= 0.3 * math.max(pour, contre) then
        state = "split"
    elseif several and pour >= math.max(2, math.ceil(n / 10)) and contre * 4 <= pour and harm == 0 then
        state = "allied"
    elseif pour > contre and m < K.calm then
        state = "liked"
    elseif several and pour > contre then
        -- Liked by some, and yet they hurt us.
        state = "split"
    elseif contre > pour or g.threat >= K.wary then
        -- Not scaled to the guild: a member killed last week is a fact, however large the guild.
        state = "disliked"
    else
        state = "quiet"
    end
    local tags, now, hold = {}, GL.Now(), g.hold
    local ours = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    local function tag(key, when)
        if when then tags[#tags + 1] = key end
    end
    tag("heating", g.week >= 3 and g.week * 2 >= g.deaths)
    tag("hunter", g.hunter ~= nil and g.hunterDeaths >= 4)
    tag("pack", g.packed >= 3)
    tag("nemesis", hold ~= nil and hold < 0.25 and g.suffered >= 3 * k)
    tag("rival", hold ~= nil and hold >= 0.35 and hold <= 0.65 and g.suffered >= 2 * k and g.dealt >= 2 * k)
    tag("prey", hold ~= nil and hold > 0.75 and g.dealt >= 3 * k)
    tag("barkers", hold ~= nil and hold > 0.6 and g.aggressions >= 4 and g.aggressions > 2 * g.deaths)
    tag("answering", g.deaths >= 3 and g.provoked / g.deaths >= 0.6)
    tag("neighbours", ours ~= nil and g.faction == ours and g.groups >= 3 and harm + g.kills == 0)
    tag("newcomer", g.since > 0 and now - g.since < K.fresh)
    tag("cold", V.States[state].hostile == true and g.last > 0 and now - g.last >= K.cold)
    return { state = state, tags = tags, threat = m, scale = k }
end

-- Why, in plain words: the facts that weigh, in the order of what they say.
local function form(n, one, many)
    return (n == 1 and L(one) or L(many)):format(n)
end
function V.Reason(g, verdict)
    local parts = {}
    local function say(text)
        parts[#parts + 1] = text
    end
    local function fights()
        if g.deaths > 0 then
            say(form(g.deaths, "%d mort en 30 jours", "%d morts en 30 jours"))
            -- The week right after the deaths it is part of (design critique, 28/11).
            if g.week > 0 then say(L("dont %d cette semaine"):format(g.week)) end
            say(form(g.touched, "%d membre touché", "%d membres touchés"))
        elseif g.aggressions > 0 then
            say(form(g.aggressions, "%d agression en 30 jours", "%d agressions en 30 jours"))
        end
        if g.kills > 0 then say(form(g.kills, "%d victoire en retour", "%d victoires en retour")) end
    end
    local function against()
        if g.contre > 0 then say(form(g.contre, "%d membre lui en veut", "%d membres lui en veulent")) end
    end
    local function favour()
        if g.pour > 0 then say(form(g.pour, "%d membre l’apprécie", "%d membres l’apprécient")) end
    end
    local state = verdict.state
    if state == "allied" or state == "liked" then
        favour()
        if g.friends > 0 then say(form(g.friends, "%d ami parmi eux", "%d amis parmi eux")) end
        if g.groups > 0 then say(form(g.groups, "%d groupe partagé ce mois-ci", "%d groupes partagés ce mois-ci")) end
        against()
        if g.deaths + g.aggressions == 0 then say(L("aucun accrochage")) else fights() end
    elseif state == "split" then
        favour()
        against()
        fights()
    else
        fights()
        against()
        favour()
        if g.deaths + g.aggressions == 0 and g.last > 0 and GL.Now() - g.last >= K.cold then
            say(L("plus rien depuis %d jours"):format(math.floor((GL.Now() - g.last) / DAY)))
        end
    end
    if #parts == 0 then return L("Rien de marquant ces derniers temps.") end
    return table.concat(parts, ", ") .. "."
end

-- Invented guilds for "/gl apercu guildes" and the renders (owner, 28/11: to see the page full
-- before the guild has shared anything): every state, the labels, a long name. Fourteen players.
local function examples()
    local now = GL.Now()
    local function g(name, faction, f)
        local key = GL.GuildIdentity(name, "Forever")
        local entry = { key = key, name = name, realm = "Forever", faction = faction, deaths = 0, kills = 0, aggressions = 0, week = 0,
            provoked = 0, packed = 0, killers = 0, groups = 0, last = 0, since = now - 40 * DAY, friends = 0, grudges = 0, pour = 0,
            contre = 0, members = 1, touched = 0, suffered = 0, dealt = 0, victims = {}, preview = true }
        for field, value in pairs(f) do entry[field] = value end
        entry.threat = entry.suffered * (1 + 0.5 * math.max(0, math.min(K.breadth, entry.touched) - 1))
        entry.hold = entry.suffered + entry.dealt >= 0.5 and entry.dealt / (entry.suffered + entry.dealt) or nil
        return entry
    end
    local list = {
        g("Les Corbeaux de la Dernière Nuit", "Horde", { deaths = 14, kills = 5, aggressions = 6, week = 8, packed = 5, killers = 6, touched = 5,
            suffered = 9.4, dealt = 3.1, contre = 3, grudges = 4, members = 6, last = now - 5 * 3600, map = 1434, hunter = "Player-1-QA0000W1",
            hunterDeaths = 6, hunterName = "Shmigly Wins", victims = { a = { deaths = 5, name = "Célestine" }, b = { deaths = 4, name = "Aubin" },
                c = { deaths = 3, name = "Isabeau" }, d = { deaths = 1, name = "Gaspard" }, e = { deaths = 1, mine = true } } }),
        g("Savages Forever", "Horde", { deaths = 5, kills = 4, aggressions = 3, week = 1, killers = 3, touched = 3, suffered = 4.0, dealt = 3.9,
            members = 4, last = now - 2 * DAY, map = 1444, victims = { a = { deaths = 3, name = "Aubin" }, b = { deaths = 2, mine = true } } }),
        g("Ok Bodycount", "Horde", { deaths = 1, kills = 9, aggressions = 7, touched = 1, suffered = 1.1, dealt = 6.2, members = 3,
            last = now - 3 * DAY, victims = { a = { deaths = 1, name = "Isabeau" } } }),
        g("Horse Power", "Horde", { deaths = 4, provoked = 3, kills = 11, touched = 2, suffered = 1.6, dealt = 7.4, members = 3,
            last = now - DAY, victims = { a = { deaths = 2, name = "Gaspard" }, b = { deaths = 2, name = "Célestine" } } }),
        g("La Compagnie du Lys", "Alliance", { pour = 3, contre = 2, friends = 4, grudges = 2, groups = 6, members = 6 }),
        g("Le Berger de la Bergerie", "Alliance", { pour = 5, friends = 7, groups = 12, members = 5, since = now - 90 * DAY }),
        g("Les Veilleurs de l’Aube", "Alliance", { pour = 1, friends = 1, groups = 3, members = 1 }),
        g("Ducks", "Alliance", { contre = 2, pour = 0, grudges = 3, members = 2 }),
        g("Lames d’Automne", "Horde", { suffered = 0.9, touched = 2, last = now - 26 * DAY, contre = 1, members = 3 }),
        g("Les Trois Lunes", "Horde", { deaths = 1, touched = 1, suffered = 0.8, members = 1, last = now - 4 * DAY, since = now - 4 * DAY,
            victims = { a = { deaths = 1, mine = true } } }),
        g("Braise et Bruyère", "Alliance", { members = 1, groups = 1 }),
    }
    for _, entry in ipairs(list) do entry.verdict = V.Verdict(entry, 14) end
    return list, 14, { deaths = 3, aggressions = 2 }
end
-- The other guilds as the guild sees them: each entry of the summary with its verdict; then how
-- many players share, and the fights against nobody's known guild.
local judged
function V.Guilds()
    if V.preview then
        if not V.previewed then V.previewed = { examples() } end
        return V.previewed[1], V.previewed[2], V.previewed[3]
    end
    V.previewed = nil
    local list, sharing, unknown = V.Summary()
    if not judged or judged.list ~= list or judged.at ~= math.floor(GL.Now() / 900) then
        for _, g in ipairs(list) do g.verdict = V.Verdict(g, sharing) end
        judged = { list = list, at = math.floor(GL.Now() / 900) }
    end
    return list, sharing, unknown
end
-- One guild by its key, or nil when no member said anything of it.
function V.Guild(key)
    for _, g in ipairs((V.Guilds())) do
        if g.key == key then return g end
    end
end
