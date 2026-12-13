-- An enemy player targets you, then casts (owner, 03/12). Forever has no combat log for addons, but
-- it answers two questions about a player whose name plate is on screen (or who is your target, your
-- focus or under your mouse): do they target you, and are they casting. Which spell it is stays
-- hidden from the addon: the game may only show its name (Display.lua, D.DangerAlert). An instant
-- spell has no cast to see, and nothing is known of a player too far for a name plate.
local GL = GrudgeLedger
local T = {}
GL.Threats = T
-- One "targets you" and one "casts" per player and per encounter: it ends once they have not targeted
-- you for this long. A crowd (a raid outside) stops after a few alerts.
local PAUSE, CROWD, CROWD_TIME = 30, 3, 30
-- The game tells a cast before it tells the caster's new target: a player who leaves you for a monster
-- and casts at once still "targets you" when the cast starts (owner, 03/12). So whom a cast is for is
-- judged once, this long after its start, on the target they have then.
local JUDGE = 0.4
local plates, seen, recent, casts = {}, {}, {}, {}

local function bool(fn, ...) return GL.Clean(GL.Safe(fn, ...), "boolean") end
local function active()
    return GL.db and GL.Settings().targetAlerts and not GL.IsPvPInstance() and bool(UnitIsDeadOrGhost, "player") ~= true
end

-- Is this unit casting, and the spell's name when the game gives it. The name is often a "secret":
-- it may be shown, never read nor compared, so only its type is looked at. A craft is not a threat.
-- Asked for every player in sight four times a second: the two getters are tried in turn, with no
-- list built for them.
local function castWith(info, unit)
    if not info then return end
    local ok, name, _, _, _, _, craft = pcall(info, unit)
    if ok and type(name) ~= "nil" then return true, GL.Clean(craft) ~= true, name end
end
local function castOf(unit)
    local found, casting, name = castWith(UnitCastingInfo, unit)
    if found then return casting, name end
    found, casting, name = castWith(UnitChannelInfo, unit)
    if found then return casting, name end
    return false
end

local function crowded(now)
    for i = #recent, 1, -1 do
        if now - recent[i] > CROWD_TIME or now < recent[i] then table.remove(recent, i) end
    end
    return #recent >= CROWD
end

-- The cast under way, followed whoever they target: one started on a monster is not for you when they
-- pick you before its end. cast.mine: nil until it is judged, then true or false until it ends.
local function follow(unit, guid, started, targetsYou)
    local casting, spell = castOf(unit)
    if not casting then
        casts[guid] = nil
        return
    end
    local clock, cast = GetTime(), casts[guid]
    if started or not cast or clock - cast.last > 1 then
        cast = { at = clock }
        casts[guid] = cast
    end
    cast.last = clock
    if cast.mine == nil and clock - cast.at >= JUDGE then cast.mine = targetsYou end
    return cast, spell
end

-- started: the game just said this unit starts a cast.
function T.Look(unit, started)
    if not active() or bool(UnitIsPlayer, unit) ~= true then return end
    local guid = GL.Clean(GL.Safe(UnitGUID, unit), "string")
    if not guid then return end
    local targetsYou = bool(UnitIsUnit, unit .. "target", "player") == true
    local cast, spell = follow(unit, guid, started, targetsYou)
    if not targetsYou then return end
    -- Can they hurt you (both sides of the PvP flag)? Never a duel nor a player of your own side.
    if bool(UnitCanAttack, unit, "player") ~= true or bool(UnitIsDeadOrGhost, unit) == true then return end
    local identity = GL.Identity(unit, true)
    local mine = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    if not identity or not identity.guid or not mine or not identity.faction or identity.faction == mine then return end
    local now = GL.Now()
    local told = seen[identity.guid]
    if not told or now - told.at > PAUSE or now < told.at then
        told = {}
        seen[identity.guid] = told
    end
    told.at = now
    if told.cast then return end
    -- Already your target in a fight: you are looking at them, there is nothing to warn about.
    if bool(UnitAffectingCombat, "player") and bool(UnitIsUnit, unit, "target") then
        told.target, told.cast = true, true
        return
    end
    if GL.Relation(GL.Get(identity) or identity) == "friend" then return end
    -- A cast not judged yet: one alert in a moment rather than two in a row.
    if cast and cast.mine == nil then return end
    local casting = cast ~= nil and cast.mine
    if not casting and told.target then return end
    -- Never "spell or nil": a hidden name cannot even be tested.
    if not casting then spell = nil end
    if not told.target and crowded(now) then return end
    if not GL.Display.DangerAlert(casting and "casting" or "targeted", identity, unit, spell) then return end
    if not told.target then recent[#recent + 1] = now end
    told.target, told.cast = true, casting
end

local function lookAtAll()
    for unit in pairs(plates) do T.Look(unit) end
    T.Look("target")
    T.Look("focus")
    T.Look("mouseover")
end

local frame = CreateFrame("Frame", "GrudgeLedgerThreats")
local STARTS = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }
frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then
        plates, seen, recent, casts = {}, {}, {}, {}
        local list = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlates)
        for _, plate in ipairs(type(list) == "table" and list or {}) do
            local token = GL.Clean(plate.namePlateUnitToken, "string")
            if token then plates[token] = true end
        end
        return
    end
    unit = GL.Clean(unit, "string")
    -- A unit the game would not name: everyone in sight is looked at.
    if not unit then
        if STARTS[event] then lookAtAll() end
    elseif event == "NAME_PLATE_UNIT_ADDED" then plates[unit] = true
    elseif event == "NAME_PLATE_UNIT_REMOVED" then plates[unit] = nil
    elseif plates[unit] or unit == "target" or unit == "focus" then T.Look(unit, STARTS[event]) end
end)
-- The events tell at once; four times a second everyone in sight is looked at again, for a name plate
-- that just appeared and for what no event says.
local elapsed, lastPrune = 0, nil
frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.25 then return end
    elapsed = 0
    if not active() then return end
    lookAtAll()
    local now = GL.Now()
    if not lastPrune or now - lastPrune >= 300 or now < lastPrune then
        lastPrune = now
        for guid, told in pairs(seen) do if now - told.at > PAUSE then seen[guid] = nil end end
        for guid, cast in pairs(casts) do if GetTime() - cast.last > PAUSE then casts[guid] = nil end end
    end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_TARGET",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do
    GL.Safe(frame.RegisterEvent, frame, event)
end
