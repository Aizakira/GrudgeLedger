-- Fights kept small in the saved journal (0.70.0), without losing anything.
-- A fight keeps up to 64 blows, the death recap and both builds. Saved as they are, every blow wrote again
-- both player identifiers, both names, the spell and the name of each field, and every fight wrote again
-- the same gear: about 26 KB a fight. Packed, the names and spells are written once per fight, a blow is
-- one short line of numbers, and each build is kept once for all the fights where it did not change.
-- Every fight is unpacked again and compared with the original before it is replaced: a fight that does
-- not come back identical stays as it was. Fights of the current session are left alone until the next
-- login (a killing blow can still be added to them). Readers go through GL.FightReport and GL.FightBuild.
local GL = GrudgeLedger
local S = {}
GL.FightStore = S

-- Fights recorded since the addon was loaded: a killing blow can still be added to them.
local thisSession = setmetatable({}, { __mode = "k" })
GL.On("FIGHT_RECORDED", function(_, event)
    if type(event) == "table" then thisSession[event] = true end
end)
local unpackedReports = setmetatable({}, { __mode = "k" })

local function integer(n)
    return n == math.floor(n) and math.abs(n) < 1e14
end

-- One value of a blow. Strings go to the fight's word list; "d" is a time counted from the fight's start.
local function encodeValue(v, key, words, index, t0)
    local t = type(v)
    if t == "string" then
        local n = index[v]
        if not n then
            n = #words + 1
            words[n], index[v] = v, n
        end
        return "#" .. n
    elseif t == "boolean" then
        return v and "T" or "F"
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return nil end
        if integer(v) then
            if key == "at" and t0 and integer(v - t0) then return "d" .. tostring(v - t0) end
            return tostring(v)
        end
        return ("%.17g"):format(v)
    end
end

local function decodeValue(s, words, t0)
    if s == "" then return nil end
    local first = s:sub(1, 1)
    if first == "#" then return words[tonumber(s:sub(2))] end
    if s == "T" then return true end
    if s == "F" then return false end
    if first == "d" then return (t0 or 0) + tonumber(s:sub(2)) end
    return tonumber(s)
end

local function split(text, sep)
    local out, start = {}, 1
    while true do
        local at = text:find(sep, start, true)
        out[#out + 1] = text:sub(start, (at or 0) - 1)
        if not at then return out end
        start = at + 1
    end
end

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b or (a ~= a and b ~= b) end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end
S.Same = same

local LISTS = { live = true, recap = true }

-- A report as saved: {packed = 1, keys = "at,dst,...", words = {...}, t0 = n, live = "line;line", recap = ...}.
local function packReport(report)
    local keys, seenKey, t0 = {}, {}, nil
    for name in pairs(LISTS) do
        local list = report[name]
        if list ~= nil then
            if type(list) ~= "table" then return nil end
            for i, line in pairs(list) do
                if type(i) ~= "number" or type(line) ~= "table" then return nil end
                for key, value in pairs(line) do
                    if type(key) ~= "string" or not key:match("^[%a_][%w_]*$") or type(value) == "table" then return nil end
                    if not seenKey[key] then seenKey[key], keys[#keys + 1] = true, key end
                    if key == "at" and type(value) == "number" and value == value and integer(value) then
                        t0 = t0 and math.min(t0, value) or value
                    end
                end
            end
        end
    end
    table.sort(keys)
    local packed, words, index = { packed = 1, keys = table.concat(keys, ","), words = {}, t0 = t0 }, {}, {}
    packed.words = words
    for key, value in pairs(report) do
        if not LISTS[key] then
            if type(value) == "table" or packed[key] ~= nil then return nil end
            packed[key] = value
        end
    end
    for name in pairs(LISTS) do
        local list = report[name]
        if list then
            local lines = {}
            for i = 1, #list do
                local fields, last = {}, 0
                for k, key in ipairs(keys) do
                    local value = list[i][key]
                    if value == nil then
                        fields[k] = ""
                    else
                        fields[k] = encodeValue(value, key, words, index, t0)
                        if not fields[k] then return nil end
                        last = k
                    end
                end
                lines[i] = table.concat(fields, ",", 1, last)
            end
            packed[name] = table.concat(lines, ";")
            packed[name .. "Count"] = #list
        end
    end
    return packed
end

local function unpackReport(packed)
    local keys = packed.keys ~= "" and split(packed.keys, ",") or {}
    local words, t0 = type(packed.words) == "table" and packed.words or {}, packed.t0
    local report = {}
    for key, value in pairs(packed) do
        if key ~= "packed" and key ~= "keys" and key ~= "words" and key ~= "t0" and not LISTS[key]
            and not (key:sub(-5) == "Count" and LISTS[key:sub(1, -6)]) then
            report[key] = value
        end
    end
    for name in pairs(LISTS) do
        local text, count = packed[name], tonumber(packed[name .. "Count"]) or 0
        if type(text) == "string" then
            local list, lines = {}, count > 0 and split(text, ";") or {}
            for i = 1, count do
                local line, fields = {}, split(lines[i] or "", ",")
                for k, key in ipairs(keys) do
                    line[key] = decodeValue(fields[k] or "", words, t0)
                end
                list[i] = line
            end
            report[name] = list
        end
    end
    return report
end

-- The fight's report as the readers know it: {live = {...}, recap = {...}, clipped = n}.
function GL.FightReport(event)
    local report = type(event) == "table" and event.report
    if type(report) ~= "table" then return nil end
    if report.packed ~= 1 then return report end
    local open = unpackedReports[report]
    if not open then
        -- A damaged packed fight shows no blows instead of raising an error.
        local ok, result = pcall(unpackReport, report)
        if not ok or type(result) ~= "table" then return nil end
        open = result
        unpackedReports[report] = open
    end
    return open
end

-- Builds kept once: a stable text of each build finds the one already kept.
local function canon(v, out)
    local t = type(v)
    if t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) ~= type(b) then return type(a) < type(b) end
            return a < b
        end)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            canon(k, out)
            out[#out + 1] = "="
            canon(v[k], out)
            out[#out + 1] = ";"
        end
        out[#out + 1] = "}"
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "number" then
        out[#out + 1] = "n" .. ("%.17g"):format(v)
    else
        out[#out + 1] = t:sub(1, 1) .. tostring(v)
    end
    return out
end
local function canonText(v)
    return table.concat(canon(v, {}))
end

local buildIndex, lastBuild
local function builds()
    if type(GL.db.fightBuilds) ~= "table" then GL.db.fightBuilds = {} end
    return GL.db.fightBuilds
end
local function keepBuild(build)
    local store = builds()
    if not buildIndex then
        buildIndex, lastBuild = {}, 0
        for id, kept in pairs(store) do
            if type(id) == "number" then lastBuild = math.max(lastBuild, id) end
            if type(id) == "number" and type(kept) == "table" then buildIndex[canonText(kept)] = id end
        end
    end
    local text = canonText(build)
    local id = buildIndex[text]
    if not id then
        lastBuild = lastBuild + 1
        id = lastBuild
        store[id], buildIndex[text] = build, id
    end
    return id
end

local function packBuild(build)
    local packed = { packed = 1 }
    for key, value in pairs(build) do
        if type(key) ~= "string" or key == "packed" or type(value) ~= "table" then return nil end
        for _, v in pairs(value) do
            if type(v) == "number" and (v ~= v or v == math.huge or v == -math.huge) then return nil end
        end
    end
    for key, value in pairs(build) do
        packed[key] = keepBuild(value)
    end
    return packed
end

-- Both builds at the fight: {opponent = {...}, me = {...}}.
function GL.FightBuild(event)
    local build = type(event) == "table" and event.build
    if type(build) ~= "table" then return nil end
    if build.packed ~= 1 then return build end
    local store, open = builds(), {}
    for key, id in pairs(build) do
        if key ~= "packed" and id ~= nil and type(store[id]) == "table" then open[key] = store[id] end
    end
    return open
end

-- One fight packed, or left as it was when it would not come back identical.
local function pack(event)
    if type(event) ~= "table" or thisSession[event] then return false end
    local changed = false
    local report = event.report
    if type(report) == "table" and report.packed ~= 1 then
        local ok, packed = pcall(packReport, report)
        if ok and packed and same(unpackReport(packed), report) then
            event.report, changed = packed, true
        end
    end
    local build = event.build
    if type(build) == "table" and build.packed ~= 1 then
        local ok, packed = pcall(packBuild, build)
        if ok and packed then
            local store = builds()
            local back = {}
            for key, id in pairs(packed) do
                if key ~= "packed" then back[key] = store[id] end
            end
            if same(back, build) then event.build, changed = packed, true end
        end
    end
    return changed
end
-- An unexpected error leaves that fight as it was and never stops the packing of the others.
function S.Pack(event)
    local ok, changed = pcall(pack, event)
    if not ok then
        GL.Debug("FightStore: " .. tostring(changed))
        return false
    end
    return changed
end

-- Every fight of the open book, a little at a time, never in combat: about 3 ms of work every tenth of a
-- second (a fight takes about 1 ms, measured out of game: 3 000 fights in 3 s, the first login only).
local queue, running
local BUDGET_MS, MAX_PER_STEP = 3, 20
local function clock()
    local ms = GL.Safe(debugprofilestop)
    return type(ms) == "number" and ms or nil
end
local function step()
    if not queue then running = false return end
    if GL.Safe(InCombatLockdown) or GL.Safe(UnitAffectingCombat, "player") then
        C_Timer.After(5, step)
        return
    end
    local done, started = 0, clock()
    while done < MAX_PER_STEP and not (started and done > 0 and clock() - started >= BUDGET_MS) do
        local events = queue.records[queue.r]
        if not events then
            queue, running = nil, false
            return
        end
        local event = events[queue.e]
        if event == nil then
            queue.r, queue.e = queue.r + 1, 1
        else
            if type(event) == "table" and (event.report or event.build) then
                S.Pack(event)
                done = done + 1
            end
            queue.e = queue.e + 1
        end
    end
    C_Timer.After(0.1, step)
end
local function lists()
    local records = {}
    for _, record in pairs(type(GL.db.players) == "table" and GL.db.players or {}) do
        if type(record) == "table" and type(record.history) == "table" then records[#records + 1] = record.history end
    end
    return records
end
function S.Start(delay)
    if running or not (C_Timer and C_Timer.After) or type(GL.db) ~= "table" then return end
    running, buildIndex = true, nil
    C_Timer.After(delay or 0, function()
        queue = { records = lists(), r = 1, e = 1 }
        step()
    end)
end
-- Tests and /gl: all at once.
function S.PackAll()
    local count = 0
    for _, events in ipairs(lists()) do
        for _, event in ipairs(events) do
            if S.Pack(event) then count = count + 1 end
        end
    end
    return count
end
GL.On("READY", function() S.Start(30) end)
