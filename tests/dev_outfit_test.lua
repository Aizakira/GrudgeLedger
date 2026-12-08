-- The developers' measure of an enemy's outfit (04/12): by itself at the first enemy targeted, never on an
-- ally, and told again by /gl tenue once the enemy is gone.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local printed, later, hostile, player, models = {}, {}, false, true, 0
GL.Print = function(text) printed[#printed + 1] = text end
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
UnitIsPlayer = function(unit) return unit == "target" and player end
UnitCanAttack = function() return hostile end
InCombatLockdown = function() return false end
local secret = 777
issecretvalue = function(value) return value == secret end
local pieces = {}
local create = CreateFrame
CreateFrame = function(kind, ...)
    local frame = create(kind, ...)
    if kind == "DressUpModel" then
        models = models + 1
        frame.ClearModel, frame.SetUnit = function() end, function() return true end
        frame.GetItemTransmogInfoList = function() return pieces end
    end
    return frame
end
local function run() local now = later later = {} for _, fn in ipairs(now) do fn() end end
local function last() return printed[#printed] end

mock.Fire("PLAYER_TARGET_CHANGED")
run()
assert(models == 0 and #printed == 0, "an ally is not measured by itself")
GL.DevCommands.tenue()
run()
assert(models == 1 and last() == "  pièces lues : 0, cachées par le jeu : 0", tostring(last()))

hostile = true
mock.Fire("PLAYER_TARGET_CHANGED")
run()
assert(last():find("Ennemi mesuré, 0 pièces", 1, true), "nothing read: the next enemy is tried")
pieces = { [1] = { appearanceID = 162982 }, [5] = { appearanceID = secret }, [15] = { appearanceID = 0 } }
mock.Fire("PLAYER_TARGET_CHANGED")
run()
assert(last():find("Ennemi mesuré, 1 pièces", 1, true), tostring(last()))
local count = #printed
mock.Fire("PLAYER_TARGET_CHANGED")
run()
assert(#printed == count and models == 1, "once read, silence")
player = false
GL.DevCommands.tenue()
assert(last() == "  pièces lues : 1, cachées par le jeu : 1", tostring(last()))

-- The faces: asked again by itself ten seconds later, for a killer never met.
local class
GetPlayerInfoByGUID = function() if class then return "Mage", class, "Orc", "Orc", 2, "Bastian", "" end end
GL.RelationsPages.GuildEnemies = function() return { { target = "Player-1-0000000A", name = "Bastian Griseforge" }, { name = "Ulric" } } end
GL.DevCommands.visages()
local function said(text) for _, line in ipairs(printed) do if line == text then return true end end end
assert(said("  1 : jamais vu, jeu : nil nil nil, équipement ou stats : non, visage : non, nom : complet"), printed[#printed - 2])
class = "MAGE"
run()
assert(said("  1 : jamais vu, jeu : MAGE Orc 2, équipement ou stats : non, visage : oui, nom : complet"), printed[#printed - 2])
assert(last():find("1 visages, 0 fiches d’équipement, 1 en attente de l’Armurerie, 0 au prénom seul", 1, true), last())
print("PASS developers' outfit measure: the first enemy by itself, never an ally, told again")
