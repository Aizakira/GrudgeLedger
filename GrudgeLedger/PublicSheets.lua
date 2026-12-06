-- The public sheets that come with Grudge Ledger (owner, 04/12): gear, talents and statistics of the
-- players who fight the most, from Blizzard's official Armory API. The game cannot ask Blizzard for them,
-- so they travel in a second folder, GrudgeLedgerData_<region>, loaded at login (tools/pack_players.py
-- writes it and explains the format). Blizzard's terms allow thirty days: an older sheet is not shown, and
-- a sheet from here is neither written in the player's save nor sent to the guild.
local GL = GrudgeLedger
local KEEP = 30 * 86400
-- New sheets come every three days (owner, 06/12): past ten, the player is told once a day to update the addon.
local STALE = 10 * 86400
local OLD = "Les fiches de l’Armurerie ont %d jours. Mettez Grudge Ledger à jour dans l’application CurseForge pour en recevoir de nouvelles."
local GONE = "Les fiches de l’Armurerie ont plus de 30 jours et ne sont plus montrées. Mettez Grudge Ledger à jour dans l’application CurseForge."
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", false, "SHAMAN", "MAGE", "WARLOCK", false, "DRUID" }
local SIDES = { "Alliance", "Horde" }
-- The power numbers are the game's own, plus one.
local POWERS = { "MANA", "RAGE", "FOCUS", "ENERGY" }
local SLOTS = { "head", "neck", "shoulder", "shirt", "chest", "waist", "leg", "foot", "wrist", "hand", "leftfinger",
    "rightfinger", "lefttrinket", "righttrinket", "back", "weapon", "offhand", "ranged", "tabard" }
-- Name, characters, divisor: the same list as the packing tool.
local STATS = { { "HEALTH", 3, 1 }, { "POWER", 3, 1 }, { "ARMOR", 3, 1 }, { "BONUSARMOR", 2, 1 }, { "STRENGTH", 2, 1 },
    { "AGILITY", 2, 1 }, { "STAMINA", 2, 1 }, { "INTELLECT", 2, 1 }, { "SPIRIT", 2, 1 }, { "ATTACKPOWER", 2, 1 },
    { "SPELLPOWER", 2, 1 }, { "ATTACKDPS", 2, 10 }, { "CRITICALSTRIKE", 2, 50 }, { "DODGE", 2, 50 }, { "PARRY", 2, 50 },
    { "BLOCK", 2, 50 } }
local data
local cache, cached = {}, 0

-- Base 91: the printable characters from # to ~, without the backslash.
local function number(text, at, width)
    local n = 0
    for i = at, at + width - 1 do
        local b = text:byte(i) - 35
        n = n * 91 + (b > 57 and b - 1 or b)
    end
    return n
end

-- The name, the quality and the link are the client's, in its language; it may need a moment to load them.
local QUALITIES = { [0] = "POOR", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY", "ARTIFACT", "HEIRLOOM" }
local item = {}
item.__index = function(self, key)
    if key == "icon" then
        return GL.Clean(GL.Safe(C_Item and C_Item.GetItemIconByID or GetItemIcon, self.id), "number")
    elseif key == "name" or key == "quality" then
        local name, _, quality = GL.Safe(C_Item and C_Item.GetItemInfo or GetItemInfo, self.ref)
        if key == "name" then return GL.Clean(name, "string") end
        return QUALITIES[GL.Clean(quality, "number")] and { type = QUALITIES[quality] } or nil
    end
end

local function pieceAt(index)
    local at = (index - 1) * 10 + 1
    local id, enchant, context, bonus = number(data.pieces, at, 3), number(data.pieces, at + 3, 3),
        number(data.pieces, at + 6, 2), number(data.pieces, at + 8, 2)
    local bonuses = bonus > 0 and data.bonuses[bonus] or ""
    local count = bonuses == "" and "" or select(2, bonuses:gsub(":", ":")) + 1
    -- The game's link: item, enchantment, nine fields left empty, context, number of bonuses, bonuses.
    local ref = ("item:%d:%s:" .. (":"):rep(9) .. "%s:%s:%s"):format(id, enchant > 0 and enchant or "", context > 0 and context or "", count, bonuses)
    return setmetatable({ id = id, ref = (ref:gsub(":+$", "")) }, item)
end

local function treesAt(sheet, at, class)
    local order, trees, any = data.talents[class], {}, false
    if type(order) == "string" then
        local list = {}
        for id in order:gmatch("%d+") do list[#list + 1] = tonumber(id) end
        order = list
        data.talents[class] = list
    end
    local ranks = {}
    for i, id in ipairs(order) do
        local pair = number(sheet, at + math.floor((i - 1) / 2), 1)
        ranks[id] = i % 2 == 1 and math.floor(pair / 6) or pair % 6
    end
    for i, branch in ipairs(GL.DossierTalentData[class]) do
        local tree = { id = branch.en:lower():gsub(" ", "-"), name = GL.L(branch.fr), points = 0, talents = {} }
        for _, node in ipairs(branch.nodes) do
            local rank = ranks[node[1]] or 0
            if rank > 0 then
                tree.talents[#tree.talents + 1] = { node[1], nil, rank }
                tree.points = tree.points + rank
                any = true
            end
        end
        trees[i] = tree
    end
    return any and trees or nil, at + math.ceil(#order / 2)
end

-- Where this character number is: the first key of each block, then the block, both by halves.
local function find(id)
    local low, high = 1, #data.keys
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if number(data.keys[middle], 1, 5) <= id then low = middle else high = middle - 1 end
    end
    local keys, sheet = data.keys[low], data.sheets[low]
    local first, last = 1, #keys / 8
    while first <= last do
        local middle = math.floor((first + last) / 2)
        local at = (middle - 1) * 8 + 1
        local value = number(keys, at, 5)
        if value == id then
            return sheet, number(keys, at + 5, 3) + 1, at + 8 < #keys and number(keys, at + 13, 3) or #sheet
        elseif value < id then first = middle + 1 else last = middle - 1 end
    end
end

local function read(id)
    local sheet, at, stop = find(id)
    if not sheet then return false end
    local function take(width)
        at = at + width
        return number(sheet, at - width, width)
    end
    local updated = data.epoch + take(3) * 3600
    local level, classID, raceID, sex, side, guild, kills, rank, power = take(1), take(1), take(2), take(1), take(1),
        take(3), take(3), take(1), take(1)
    local class = CLASSES[classID]
    if not class or not GL.DossierTalentData[class] then return false end
    local profile = { public = true, updated = updated, level = level, honorableKills = kills, pvpRank = rank, stats = {}, gear = {} }
    local race = raceID > 0 and GL.Safe(C_CreatureInfo and C_CreatureInfo.GetRaceInfo, raceID)
    profile.identity = { classFile = class, raceID = raceID > 0 and raceID or nil, sex = sex > 1 and sex or nil,
        faction = SIDES[side], race = type(race) == "table" and GL.Clean(race.raceName, "string") or nil,
        class = LOCALIZED_CLASS_NAMES_MALE and GL.Clean(LOCALIZED_CLASS_NAMES_MALE[class], "string") or nil }
    if guild > 0 then
        local from = number(data.guildAt, (guild - 1) * 4 + 1, 4) + 1
        profile.identity.guild = data.guilds:sub(from, data.guilds:find("\n", from, true) - 1)
    end
    for _, stat in ipairs(STATS) do
        local value, name = take(stat[2]), stat[1]
        if name == "POWER" then name = POWERS[power] end
        if value > 0 and name then profile.stats[name] = (value - 1) / stat[3] end
    end
    profile.trees, at = treesAt(sheet, at, class)
    for _, slot in ipairs(SLOTS) do
        local index = take(3)
        if index > 0 then profile.gear[slot] = pieceAt(index) end
    end
    -- What others see of a transmogrified piece, for the figure that wears this gear.
    while at <= stop do
        local piece = profile.gear[SLOTS[take(1) + 1]]
        local look = "item:" .. take(3)
        if piece then piece.look = look end
    end
    return profile
end

-- The sheet of this player that came with the addon, or nil.
function GL.PublicSheet(record)
    if not data or type(record.guid) ~= "string" then return nil end
    local hex = record.guid:match("^Player%-%d+%-(%x+)$")
    local id = hex and tonumber(hex, 16)
    if not id then return nil end
    local profile = cache[id]
    if profile == nil then
        -- ponytail: everything is forgotten at once; a page shows far fewer players than that.
        if cached >= 300 then cache, cached = {}, 0 end
        profile = read(id)
        cache[id], cached = profile, cached + 1
    end
    if not profile or GL.Now() - profile.updated > KEEP then return nil end
    if record.class and record.class ~= profile.identity.classFile then return nil end
    return profile
end

-- The sheet above, over or under what this client already had on the player (their own Armory import, or a
-- snapshot kept with the contact): the newer one wins, the other only fills what it lacks.
local DATED = { "gear", "trees", "stats" }
local APART = { "reputations", "battlegrounds", "achievements" }
GL.SetPackagedSheets(function(record, own)
    local public = GL.PublicSheet(record)
    if not public then return own end
    if not own then return public end
    local at = tonumber(own.updated) or 0
    if at >= 1e11 then at = at / 1000 end
    local result = {}
    for key, value in pairs(own) do result[key] = value end
    if public.updated > at then
        for _, key in ipairs(APART) do
            if result[key] and not result[key .. "At"] then result[key .. "At"] = own.updated end
        end
        for key, value in pairs(public) do
            result[key] = value
            result[key .. "At"] = nil
        end
        result.identity = {}
        for _, source in ipairs({ own.identity or {}, public.identity }) do
            for key, value in pairs(source) do result.identity[key] = value end
        end
        return result
    end
    local filled
    for _, key in ipairs(DATED) do
        if public[key] and next(public[key]) and (type(own[key]) ~= "table" or not next(own[key])) then
            result[key], result[key .. "At"], filled = public[key], public.updated, true
        end
    end
    return filled and result or own
end)

-- For the developers' /gl armurerie: how many sheets, when they were packed, milliseconds to load them.
local loading
function GL.PublicSheetsInfo()
    if data then return data.count, data.made, loading end
end

local function warnOld(made, gone)
    local db = GL.db
    if type(db) ~= "table" or (tonumber(db.sheetsWarnedAt) or 0) > GL.Now() - 86400 then return end
    db.sheetsWarnedAt = GL.Now()
    GL.Print(gone and GL.L(GONE) or GL.L(OLD):format(math.floor((GL.Now() - made) / 86400)))
end

function GL.LoadPublicSheets()
    local region = GL.ArmoryRegion()
    if not region then return end
    local start = GL.Safe(debugprofilestop)
    GL.Safe(C_AddOns and C_AddOns.LoadAddOn, "GrudgeLedgerData_" .. region:upper())
    loading = start and (GL.Safe(debugprofilestop) or start) - start
    local found = GrudgeLedgerPublicData
    local ours = type(found) == "table" and found.format == 1 and found.region == region and type(found.made) == "number"
    if not ours or GL.Now() - found.made > KEEP then
        if ours then warnOld(found.made, true) end
        -- Nothing of it can be shown any more: the memory is given back.
        GrudgeLedgerPublicData = nil
        data = nil
        return
    end
    data, cache, cached = found, {}, 0
    if GL.Now() - found.made > STALE then warnOld(found.made) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", GL.LoadPublicSheets)
