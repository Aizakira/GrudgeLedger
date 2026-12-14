-- A player only the guild judged (not in your book) seen on a name plate (audit 01/12): the enemy's
-- alert stays its six seconds (it was hidden half a second later), the friend's comes once with one
-- sound (it flickered and sounded every two seconds while the player was in sight).
assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local mock = GL_TEST_MOCK
local seconds = 0
GetTime = function() return seconds end
local clock = GL.Now()
GetServerTime = function() return math.floor(clock) end
GL.db.settings.sounds, GL.db.settings.friendAlerts = true, true
mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
mock.units.target = nil
local plates, list = {}, {}
C_NamePlate.GetNamePlates = function() return list end
C_NamePlate.GetNamePlateForUnit = function(unit) return plates[unit] end
local played = 0
local realPlay = PlaySound
PlaySound = function(...) played = played + 1 if realPlay then return realPlay(...) end end
local function watch(relation, id)
    local guid = "Player-1-" .. id
    local plate = CreateFrame("Frame", nil, UIParent)
    plate.namePlateUnitToken = "nameplate1"
    plates.nameplate1, list[1] = plate, plate
    mock.units.nameplate1 = { name = "Vu", surname = id, guid = guid }
    GL.SetGuildOpinions({ [guid] = { relation = relation, score = relation == "enemy" and -12 or 12, count = 2, tags = 0 } })
    assert(not GL.Get("guid:" .. guid), "not in the journal")
    played = 0
    mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local frames = 0
    for _ = 1, 60 * 20 do
        seconds, clock = seconds + 1 / 60, clock + 1 / 60
        for _, f in ipairs(mock.frames) do
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1 / 60) end
        end
        if GrudgeLedgerNearbyAlert and GrudgeLedgerNearbyAlert:IsShown() then frames = frames + 1 end
    end
    mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    list[1], plates.nameplate1 = nil, nil
    return frames, played
end
local frames, sounds = watch("enemy", "foe")
assert(frames >= 60 * 5 and frames <= 60 * 7 and sounds == 1, "the enemy's alert stays six seconds: " .. frames .. " frames, " .. sounds .. " sounds")
frames, sounds = watch("friend", "pal")
assert(sounds == 1 and frames <= 60 * 7, "the friend's alert comes once: " .. frames .. " frames, " .. sounds .. " sounds")
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS guild opinion alert: an enemy only the guild judged stays six seconds, a friend comes once")
