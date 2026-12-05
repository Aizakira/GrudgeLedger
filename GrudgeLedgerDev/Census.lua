-- The players this client sees (owner, 05/12): number, name and guild of every player shown by the game,
-- both sides, for the survey of the public sheets (donnees-joueurs/collecte.py --carnet). Forever gives no
-- list of its guilds nor of its players: a player is found through a guild whose exact name is known, or
-- by their own name. Only what the game shows anyone is kept; nothing is sent. Developers' clients only.
local GL = GrudgeLedger
if not GL then return end
local MOST = 200000
local book, count

local function clean(value) return GL.Clean(value, "string") end

local function open()
    if book then return book end
    local region = GL.ArmoryRegion and GL.ArmoryRegion()
    if not region then return nil end
    if type(GrudgeLedgerDevCensus) ~= "table" or GrudgeLedgerDevCensus.format ~= 1 then
        GrudgeLedgerDevCensus = { format = 1 }
    end
    local all = GrudgeLedgerDevCensus
    if type(all[region]) ~= "table" then all[region] = {} end
    book = all[region]
    -- players: number of the character (hexadecimal, as in its GUID) -> "Name Surname" or "Name Surname<tab>Guild".
    -- names: what /who gives, which has no number: full name in lower case -> guild ("" without one).
    for _, key in ipairs({ "players", "names" }) do
        if type(book[key]) ~= "table" then book[key] = {} end
    end
    count = 0
    for _ in pairs(book.players) do count = count + 1 end
    for _ in pairs(book.names) do count = count + 1 end
    return book
end

-- A known guild is kept when this sighting has none: the game may not have loaded it yet.
local function keep(hex, fullName, guild)
    local players = open() and book.players
    if not players or not hex or not fullName or fullName == "" then return end
    local old = players[hex]
    if not old and count >= MOST then return end
    local line = guild and (fullName .. "\t" .. guild) or fullName
    if old == line or (not guild and old and old:find("\t", 1, true) and old:sub(1, #fullName + 1) == fullName .. "\t") then return end
    if not old then count = count + 1 end
    players[hex] = line
end

local function hexOf(guid)
    guid = clean(guid)
    return guid and guid:match("^Player%-%d+%-(%x+)$")
end

function GL.CensusNote(unit)
    if GL.Clean(GL.Safe(UnitIsPlayer, unit), "boolean") ~= true then return end
    local hex = hexOf(GL.Safe(UnitGUID, unit))
    if not hex then return end
    local name, surname = GL.Safe(UnitName, unit)
    name, surname = clean(name), clean(surname)
    if not name or name == "" or name == UNKNOWNOBJECT then return end
    local ok, guild = pcall(GetGuildInfo, unit)
    guild = ok and clean(guild) or nil
    keep(hex, surname and surname ~= "" and (name .. " " .. surname) or name, guild ~= "" and guild or nil)
end

-- A line of the chat: a name and a number, never a guild.
function GL.CensusSpeaker(sender, guid)
    local hex = hexOf(guid)
    local identity = hex and GL.IdentityFromName and GL.IdentityFromName(clean(sender), nil, clean(guid))
    if identity then keep(hex, identity.fullName, nil) end
end

function GL.CensusWho()
    if not open() or not C_FriendList then return end
    local total = GL.Clean(GL.Safe(C_FriendList.GetNumWhoResults), "number") or 0
    for i = 1, math.min(total, 50) do
        local info = GL.Safe(C_FriendList.GetWhoInfo, i)
        local fullName = type(info) == "table" and clean(info.fullName)
        if fullName and fullName ~= "" then
            local key = fullName:lower()
            if not book.names[key] then
                if count >= MOST then return end
                count = count + 1
            end
            book.names[key] = clean(info.fullGuildName) or ""
        end
    end
end

-- For /gl recensement: players and names kept, and how many guilds they name.
function GL.CensusInfo()
    if not open() then return end
    local guilds, named = {}, 0
    for _, line in pairs(book.players) do
        local guild = line:match("\t(.+)$")
        if guild and not guilds[guild] then guilds[guild], named = true, named + 1 end
    end
    for _, guild in pairs(book.names) do
        if guild ~= "" and not guilds[guild] then guilds[guild], named = true, named + 1 end
    end
    local players, names = 0, 0
    for _ in pairs(book.players) do players = players + 1 end
    for _ in pairs(book.names) do names = names + 1 end
    return players, names, named
end

local SPEAKERS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL", "CHAT_MSG_WHISPER", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER" }
local UNITS = { PLAYER_TARGET_CHANGED = "target", UPDATE_MOUSEOVER_UNIT = "mouseover", PLAYER_FOCUS_CHANGED = "focus" }
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, a, b, ...)
    if event == "NAME_PLATE_UNIT_ADDED" then GL.CensusNote(clean(a))
    elseif UNITS[event] then GL.CensusNote(UNITS[event])
    elseif event == "GROUP_ROSTER_UPDATE" then
        local raid = GL.Safe(IsInRaid)
        for i = 1, raid and 40 or 4 do GL.CensusNote((raid and "raid" or "party") .. i) end
    elseif event == "WHO_LIST_UPDATE" then GL.CensusWho()
    else
        -- The chat's twelfth value is the speaker's number.
        GL.CensusSpeaker(b, select(10, ...))
    end
end)
for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_FOCUS_CHANGED",
    "GROUP_ROSTER_UPDATE", "WHO_LIST_UPDATE", unpack(SPEAKERS) }) do
    GL.Safe(frame.RegisterEvent, frame, event)
end
