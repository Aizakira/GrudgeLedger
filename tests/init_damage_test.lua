-- Audit 13/12, points 16 and 17. A sheet whose reading raises an error goes to the quarantine and
-- the journal still opens: READY is told, so the tracker listens and the session's fights count.
-- A lost list of migrations does not replay migration 4 over the weights the player chose.
local now = 1800000000
local function load(saved)
    local env = setmetatable({ _G = false, GrudgeLedgerDB = saved }, { __index = _G })
    env._G = env
    env.loadfile = function(p) return setfenv(assert(loadfile(p)), env) end
    env.loadfile(TEST_WORK .. "/tests/addon_mock.lua")()
    env.GetServerTime = function() return now end
    return env.GrudgeLedger, env
end

-- Point 17: the list of migrations is damaged in a journal migrated long ago. The player had set
-- 4 and 6 before 0.42.0, then chose 5 and 5 himself.
local GL = load({
    schema = 2, battlegroundCleanupVersion = 1, grimoireFontDefaultApplied = true, players = {},
    migrations = "broken",
    settings = { grudgeAggression = 5, grudgeDeath = 5, grudgeVictory = 3 },
    replacedWeights = { aggression = 4, death = 6, victory = 1 },
})
assert(GL.db.settings.grudgeAggression == 5 and GL.db.settings.grudgeDeath == 5, "the player's own weights stay: "
    .. tostring(GL.db.settings.grudgeAggression))
assert(GL.db.replacedWeights.aggression == 4 and GL.db.replacedWeights.death == 6, "what migration 4 replaced is kept")
assert(GL.db.migrations[4] == 0, "migration 4 counts as done")
assert(GL.db.quarantine and GL.db.quarantine.migrations == "broken", "the damaged list is kept in the quarantine")
assert(#GL.errors == 0, (GL.errors[1] or {}).text)
-- A journal from before 0.42.0 is still migrated.
GL = load({ schema = 2, players = {}, settings = { grudgeAggression = 5, grudgeDeath = 5 } })
assert(GL.db.replacedWeights and GL.db.replacedWeights.aggression == 5 and GL.db.settings.grudgeAggression == 2,
    "a journal from before 0.42.0 takes the new weights")

-- Point 16: one sheet raises an error while the book is read.
local good, bad = "guid:Player-1-00aa", "guid:Player-1-00bb"
local env
GL, env = load({ schema = 2, players = {
    [good] = { name = "Good", guid = "Player-1-00aa", pvp = {}, history = {} },
    [bad] = { name = "Bad", guid = "Player-1-00bb", pvp = {}, history = {} },
} })
assert(GL.db.players[good] and GL.db.players[bad])
env.GrudgeLedgerArmory = {}
GL.ArmoryProfile = function(record)
    if record.key == bad then error("damaged sheet") end
end
local ready = 0
GL.On("READY", function() ready = ready + 1 end)
local before = #GL.errors
local ok, err = pcall(GL.InitDB)
assert(ok, "a damaged sheet stopped the journal: " .. tostring(err))
assert(ready == 1, "READY is told")
assert(GL.db.players[good], "the other sheets are read")
assert(not GL.db.players[bad] and GL.db.quarantine[bad] and GL.db.quarantine[bad].name == "Bad", "the damaged sheet is kept aside")
for alias, key in pairs(GL.db.aliases) do assert(key ~= bad, "a name still points to the sheet set aside: " .. alias) end
assert(#GL.errors == before + 2 and GL.errors[before + 1].text:find("damaged sheet", 1, true), "the error is noted for /gl debug")
print("PASS init damage: a damaged sheet set aside without stopping READY, a lost migration list keeps the player's weights")
