-- Fights packed in the saved journal (0.70.0): nothing lost, much smaller, read the same everywhere.
local now = 1800000000
local timers = {}
local function client(saved)
    local env = setmetatable({ _G = false, GrudgeLedgerDB = saved }, { __index = _G })
    env._G = env
    env.loadfile = function(p) return setfenv(assert(loadfile(p)), env) end
    env.C_Timer = { After = function(delay, fn) timers[#timers + 1] = fn end }
    local mock = env.loadfile(TEST_WORK .. "/tests/addon_mock.lua")()
    env.GetServerTime = function() return now end
    env.UnitLevel = function(unit) return unit == "player" and 60 or 58 end
    env.UnitHealthMax = function(unit) return unit == "player" and 5230 or 4000 end
    env.GetAverageItemLevel = function() return 62, 61 end
    env.GetInventoryItemID = function(unit, slot) if unit == "player" then return 19000 + slot, 0 end end
    return { env = env, GL = env.GrudgeLedger, m = mock }
end
local function serialize(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then
        if value ~= value then return "0/0" end
        if type(value) == "number" and value ~= math.floor(value) then return string.format("%.17g", value) end
        return tostring(value)
    end
    local fields = {}
    for key, item in pairs(value) do fields[#fields + 1] = "[" .. serialize(key) .. "] = " .. serialize(item) end
    return "{\n" .. table.concat(fields, ",\n") .. "\n}"
end
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local saved = {}
local c = client(saved)
local GL = c.GL
local me = GL.Safe(UnitGUID, "player") or c.env.UnitGUID("player")
local foes = {
    GL.IdentityFromName("Vexira", "Cendrelame", "Player-1-000000AB"),
    GL.IdentityFromName("Torvin", "Roche'noire", "Player-1-000000CD"),
    GL.IdentityFromName("Ilsa", "Brume", "Player-1-000000EF"),
}
-- Spells with the separators of the packed form in their names: they live in the word list.
local spells = { "Fireball", "Frost; Bolt", "Mortal, Strike", "Shadow \"Bolt\"", "Sinister Strike" }
local seed = 7
local function roll(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed % n + 1 end
local function report(foe, start, size)
    local live, recap = {}, {}
    for i = 1, size do
        local out = roll(2) == 1
        local line = { kind = ({ "SPELL_DAMAGE", "SWING_DAMAGE", "SPELL_PERIODIC_DAMAGE", "SPELL_CAST_SUCCESS" })[roll(4)],
            at = start + i, src = out and me or foe.guid, dst = out and foe.guid or me,
            from = out and "Gaelor Brumeval" or foe.fullName, to = out and foe.fullName or "Gaelor Brumeval",
            spell = spells[roll(#spells)], amount = roll(2400) }
        if line.kind == "SPELL_CAST_SUCCESS" then line.amount = nil end
        if roll(9) == 1 then line.srcPet = true end
        if i == size then line.fatal = true end
        live[i] = line
    end
    for i = 1, 12 do
        recap[i] = { kind = "SPELL_DAMAGE", at = start + size - 12 + i + 0.125 * i, src = foe.guid, dst = me, from = foe.fullName,
            spell = spells[roll(#spells)], amount = roll(900), order = i, fatal = i == 12 or nil }
    end
    recap[13] = { kind = "ENVIRONMENTAL_DAMAGE", at = start + size + 0.5, dst = me, environment = "Falling", amount = 120, order = 13 }
    return { live = live, recap = recap, clipped = size == 64 and 9 or nil }
end

-- Thirty fights of an earlier session, builds attached by the journal itself.
local events = {}
for i = 1, 30 do
    local foe = foes[(i - 1) % 3 + 1]
    local record, event = GL.RecordPvP(foe, i % 2 == 0 and "kill" or "death", "confirmed", "Combat log", "fight-" .. i,
        { opponentLevel = 58, duration = 30 }, report(foe, now - 9000 + i * 100, i % 4 == 0 and 20 or 64), true)
    assert(record and event and event.build and event.report, "fight " .. i .. " recorded with its builds")
    events[i] = { guid = foe.guid, id = event.eventId }
end
-- Two fights the packed form cannot hold exactly: they stay as they are.
local odd = GL.RecordPvP(foes[1], "death", "confirmed", "Combat log", "odd-1", nil, { live = { { kind = "SPELL_DAMAGE", at = now, extra = { 1 } } } }, true)
local nan = GL.RecordPvP(foes[2], "death", "confirmed", "Combat log", "odd-2", nil, { live = { { kind = "SPELL_DAMAGE", at = now, amount = 0 / 0 } } }, true)
assert(odd and nan)

local function find(GLx, guid, id)
    for _, e in ipairs(GLx.Get("guid:" .. guid).history) do
        if e.eventId == id then return e end
    end
end
-- What every reader shows before packing.
local function views(GLx)
    local out = {}
    for i, ref in ipairs(events) do
        local e = find(GLx, ref.guid, ref.id)
        local rows, source = GLx.ReportRows(e)
        out[i] = { report = copy(GLx.FightReport(e)), build = copy(GLx.FightBuild(e)), rows = copy(rows), source = source,
            text = GLx.FightBuildText(e), death = GLx.DeathReport.Text(e, ref.guid, "Foe") }
    end
    for _, foe in ipairs(foes) do
        out[foe.guid] = GLx.DeathReport.Export(foe.guid)
    end
    return out
end
local before = views(GL)
local sizeBefore = #serialize(saved)

-- Next login: the earlier session's fights are packed.
now = now + 3600
saved = assert(loadstring("return " .. serialize(saved)))()
c = client(saved)
GL = c.GL
local recent = GL.RecordPvP(foes[3], "kill", "confirmed", "Combat log", "today", nil, report(foes[3], now, 30), true)
local packed = GL.FightStore.PackAll()
assert(packed == 32, "the earlier session's fights are packed (the two odd ones: their builds only): " .. packed)
assert(GL.FightStore.PackAll() == 0, "packing twice changes nothing")
for _, ref in ipairs(events) do
    local e = find(GL, ref.guid, ref.id)
    assert(e.report.packed == 1 and type(e.report.live) == "string", "report packed")
    assert(e.build.packed == 1 and type(e.build.me) == "number", "builds kept once")
end
local function stillPlain(guid, id)
    local e = find(GL, guid, id)
    return e.report.packed == nil and type(e.report.live) == "table"
end
assert(stillPlain(foes[1].guid, "odd-1"), "a blow holding a table stays as it was")
assert(stillPlain(foes[2].guid, "odd-2"), "a blow holding NaN stays as it was")
assert(stillPlain(foes[3].guid, "today"), "a fight of the current session waits for the next login")
local kept = 0
for _ in pairs(saved.fightBuilds) do kept = kept + 1 end
assert(kept <= 6, "my build once, each foe's build once: " .. kept)

-- Every reader shows the same thing, here and after the journal is saved and read again.
local function check(GLx, label)
    local after = views(GLx)
    for i in ipairs(events) do
        local b, a = before[i], after[i]
        assert(GLx.FightStore.Same(b.report, a.report), label .. ": report of fight " .. i .. " identical")
        assert(GLx.FightStore.Same(b.build, a.build), label .. ": builds of fight " .. i .. " identical")
        assert(GLx.FightStore.Same(b.rows, a.rows) and b.source == a.source, label .. ": blows of fight " .. i)
        assert(b.text == a.text and b.death == a.death, label .. ": texts of fight " .. i)
    end
    for _, foe in ipairs(foes) do
        assert(before[foe.guid] == after[foe.guid], label .. ": death export of " .. foe.fullName)
    end
end
check(GL, "packed")
local sizeAfter = #serialize(saved)
now = now + 3600
saved = assert(loadstring("return " .. serialize(saved)))()
c = client(saved)
GL = c.GL
check(GL, "saved and read again")
assert(sizeAfter < sizeBefore * 0.35, ("journal at least 65%% smaller: %d -> %d bytes"):format(sizeBefore, sizeAfter))

-- At login the packing runs by itself, a little at a time, and waits outside combat.
timers = {}
now = now + 3600
local fresh = {}
c = client(fresh)
GL = c.GL
local foe = foes[1]
for i = 1, 250 do GL.RecordPvP(foe, "death", "confirmed", "Combat log", "bulk-" .. i, nil, report(foe, now - 5000, 10), true) end
now = now + 3600
fresh = assert(loadstring("return " .. serialize(fresh)))()
timers = {}
c = client(fresh)
GL = c.GL
GL.Emit("READY")
local fighting = true
c.env.UnitAffectingCombat = function() return fighting end
local guard = 0
while #timers > 0 and guard < 100 do
    local run = table.remove(timers, 1)
    run()
    guard = guard + 1
    if guard == 3 then fighting = false end
end
local left = 0
for _, e in ipairs(GL.Get("guid:" .. foe.guid).history) do
    if e.report and e.report.packed ~= 1 then left = left + 1 end
end
assert(left == 0 and guard > 3, "every fight packed in steps after login: " .. left .. " left, " .. guard .. " steps")
print(("PASS fight store: 30 fights packed, readers unchanged, saved and read again, %d -> %d bytes, odd fights kept as they were"):format(sizeBefore, sizeAfter))

-- A damaged packed fight: no error, no blows shown, and the packing of the others goes on.
local broken = { time = 1, report = { packed = 1, keys = 12, words = "x", live = {}, liveCount = "a" }, build = { packed = 1, me = {} } }
assert(GL.FightReport(broken) == nil, "a damaged packed report shows nothing")
assert(type(GL.FightBuild(broken)) == "table", "a damaged packed build shows nothing")
local strange = { time = 1, report = { [7] = "seven", live = { { kind = "SPELL_DAMAGE", at = 5 } } } }
assert(GL.FightStore.Pack(strange) == false and strange.report.live[1].at == 5, "a report with a numbered key stays as it was, without error")
print("PASS fight store: damaged packed fights and odd keys raise no error")
