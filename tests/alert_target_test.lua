-- Owner, 24/11: clicking an alert targets the player, through a secure button, out of combat. A known
-- enemy then gets our reticle over its name (never a raid mark). In combat the game locks the button: the alert opens the sheet as before.
local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
local methods = getmetatable(UIParent).__index
function methods:SetAttribute(key, value) self.attributes = self.attributes or {} self.attributes[key] = value end
function methods:GetAttribute(key) return self.attributes and self.attributes[key] end
function methods:HookScript(event, fn)
    local previous = self.scripts[event]
    self.scripts[event] = function(...) if previous then previous(...) end fn(...) end
end
local lockdown, marked = false, nil
InCombatLockdown = function() return lockdown end
function methods:GetLeft() return 24 end
function methods:GetBottom() return 320 end
function methods:GetEffectiveScale() return self.scale or 1 end
-- The client's rule (0.64.2): what carries a secure frame is protected with it, and in combat the game
-- refuses to show, hide or move it.
local carried = {}
for name, fn in pairs({ SetPoint = methods.SetPoint, ClearAllPoints = false, Show = methods.Show, Hide = methods.Hide }) do
    methods[name] = function(self, point, relative, ...)
        local secure = self.template == "SecureActionButtonTemplate"
        assert(not (lockdown and (secure or carried[self])), "ADDON_ACTION_BLOCKED: " .. name)
        if secure and name == "ClearAllPoints" then carried = {} end
        if secure and name == "SetPoint" and type(relative) == "table" and relative ~= UIParent then carried[relative] = true end
        if fn then return fn(self, point, relative, ...) end
    end
end
local create = CreateFrame
function CreateFrame(kind, name, parent, template, ...)
    local frame = create(kind, name, parent, template, ...)
    frame.template = template
    return frame
end
SetRaidTarget = function(unit, index) marked = { unit, index } end
IsInGroup = function() return false end
IsShiftKeyDown = function() return false end
-- The player's model in the medallion (owner, 30/11), set once per player.
local modelSets = 0
function methods:SetUnit(unit) self.modelUnit = unit modelSets = modelSets + 1 end
UnitIsVisible = function(unit) return unit == "target" end
GrudgeLedgerDB = nil
assert(loadfile(TEST_ROOT .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(TEST_ROOT .. "/Display.lua"))()
local GL = GrudgeLedger
GL.InitDB()
local enemy = GL.SetReaction(GL.Identity("target"), "enemy")
GL.Display.OnEvent(nil, "PLAYER_TARGET_CHANGED")
local alert = assert(GrudgeLedgerNearbyAlert)
local button = assert(GrudgeLedgerAlertTarget, "the secure targeting button exists")
-- Kit v4 (owner, 29/11): the whole banner left of the buttons targets; Fiche and the cross stay apart.
assert(button.width == 446 and button.height == 120 and alert.sheet and alert.sheet:IsShown(), tostring(button.width))
assert(alert:IsShown() and button:IsShown(), "out of combat the alert can target")
assert(alert.model:IsShown() and alert.model.modelUnit == "target" and not alert.portrait:IsShown(), "the player in sight moves")
GL.Display.Refresh()
assert(modelSets == 1, "the model is not set again at each refresh: " .. modelSets)
assert(button.attributes.type1 == "macro" and button.attributes.macrotext1 == "/targetexact " .. enemy.fullName,
    tostring(button.attributes.macrotext1))
assert(alert.hint:GetText():find("cibler", 1, true), "the hint says a click targets")
-- The click targets (the secure action is the game's), then the prey's reticle and the alert closes.
local prey
local mark = GL.Display.MarkPrey
GL.Display.MarkPrey = function(guid) prey = guid end
button.scripts.PostClick(button, "LeftButton")
GL.Display.MarkPrey = mark
assert(prey == enemy.guid and not marked, "a known enemy gets our reticle, never a raid mark")
assert(not alert:IsShown() and not button:IsShown(), "the alert and its button close")

-- A second enemy, then combat starts: the button goes away before the lock, the plain hint comes back.
mock.units.target = { name = "Second", surname = "Ennemi", guid = "Player-1-second" }
GL.SetReaction(GL.Identity("target"), "enemy")
GL.Display.OnEvent(nil, "PLAYER_TARGET_CHANGED")
assert(alert:IsShown() and button:IsShown() and button.attributes.macrotext1 == "/targetexact Second Ennemi")
for _, f in ipairs(mock.frames) do
    if f.events and f.events.PLAYER_REGEN_DISABLED and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_REGEN_DISABLED") end
end
lockdown = true
assert(not button:IsShown(), "no secure button stays armed in combat")
assert(not alert.hint:GetText():find("cibler", 1, true), "in combat the alert says its plain click")
-- In combat, an alert still closes and the next one still shows.
alert:Hide()
assert(not alert:IsShown())
mock.units.target = { name = "Troisieme", surname = "Ennemi", guid = "Player-1-third" }
GL.SetReaction(GL.Identity("target"), "enemy")
GL.Display.OnEvent(nil, "PLAYER_TARGET_CHANGED")
assert(alert:IsShown() and not button:IsShown(), "an alert shows in combat after one was clicked out of it")
lockdown = false
alert:Hide()
-- A banner that takes the place of an alert keeps its own click.
mock.units.target = { name = "Quatrieme", surname = "Ennemi", guid = "Player-1-fourth" }
local fourth = GL.SetReaction(GL.Identity("target"), "enemy")
GL.Display.OnEvent(nil, "PLAYER_TARGET_CHANGED")
assert(button:IsShown())
GL.Emit("REVENGE", fourth, 5, 0)
assert(alert:IsShown() and alert.banner and not button:IsShown(), "the banner's click is its own")
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS alert target: a click targets the player out of combat, reticle on an enemy, plain click in combat")
