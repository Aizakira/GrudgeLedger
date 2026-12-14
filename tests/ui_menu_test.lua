-- Actual Core + UI + Menu under the shared deterministic WoW-frame fixture.
local addon = assert(TEST_ROOT, "Set TEST_ROOT to the GrudgeLedger addon directory")
local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
getmetatable(UIParent).__index.HighlightText = function(self) self.highlighted = true end
local menuHooks, units, secret = mock.menuHooks, mock.units, mock.secret
local cvars = mock.cvars
assert(loadfile(addon .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(addon .. "/UITheme.lua"))()
assert(loadfile(addon .. "/UI.lua"))()
assert(loadfile(addon .. "/Social.lua"))()
assert(loadfile(addon .. "/Menu.lua"))()
local GL = GrudgeLedger
GL.InitDB()
-- These assertions were written with the weights of before 0.42.0; they are pinned here.
GL.SetSetting("grudgeAggression", 5) GL.SetSetting("grudgeDeath", 5) GL.SetSetting("grudgeVictory", 1)
assert(GrudgeLedgerMinimapButton and not GrudgeLedgerWindow, "login must not open the journal")

local function open(context, tag)
    local root = mock.NewMenu()
    assert(menuHooks[tag or "MENU_UNIT_PLAYER"])(nil, root, context)
    local submenu = root.children["Grudge Ledger"]
    if submenu then
        assert(#root.entries == 2 and root.entries[1].kind == "divider", "one compact addon entry at the top level")
        assert(root.entries[2].text == "Grudge Ledger" and not root.entries[2].callback, "native hover submenu has no action on its parent")
        assert(not next(root.buttons), "all player actions belong inside the submenu")
    else assert(#root.entries == 0, "invalid contexts must not add empty menus") end
    return submenu or root
end
assert(not next(open(nil).buttons), "nil context")
assert(not next(open(secret).buttons), "secret context")
assert(not next(open({ unit = secret, name = secret }).buttons), "secret fields")
assert(not next(open({ unit = "npc" }).buttons), "no NPC records")
assert(not next(open({ unit = "player" }).buttons), "no self records")
assert(not next(open({ name = "Ambiguous" }).buttons), "no bare-name guesses")

local r = open({ unit = "target" })
local texture = { SetSize = function() end, SetPoint = function() end, SetTexture = function(self, path) self.path = path end }
local menuRow = { AttachTexture = function() return texture end, fontString = { GetUnboundedStringWidth = function() return 56 end } }
for label, name in pairs({ Ami = "Friend", ["Méfiance"] = "Warning", Ennemi = "Enemy", Automatique = "Neutral" }) do
    local width, height = r.children[label].initializer(menuRow)
    assert(texture.path:match("Relation" .. name .. "$") and width > 56 and height >= 16)
end
assert(r.buttons.Ami and r.buttons.Ennemi and r.buttons.Automatique and not r.buttons.Neutre and r.buttons["Ajouter une note"])
assert(not next(GL.db.players), "opening a menu must not create a record")
units.target = { name = "Megumin", surname = "Crimson", guid = "Player-1-megumin" }
r.buttons.Ami()
local aqua = GL.Get("guid:Player-1-aqua")
assert(aqua and GL.Relation(aqua) == "friend", "menu action must use original target")
assert(not GL.Get("guid:Player-1-megumin"), "new target must be untouched")
r.buttons.Ennemi()
assert(GL.Relation(aqua) == "enemy", "direct enemy state, no arithmetic")
r.buttons.Automatique()
assert(GL.Relation(aqua) == "neutral" and aqua.reactionSource == "automatic", "automatic is neutral without debt")
assert(r.buttons["Méfiance"] and r.buttons["Avis positif (+1)"] and r.buttons["Avis négatif (-1)"])
r.buttons["Méfiance"]()
assert(GL.Relation(aqua) == "warning" and aqua.reputation == -1)
r.buttons["Avis positif (+1)"]()
assert(GL.Relation(aqua) == "neutral" and aqua.reputation == 0)
r.buttons["Avis négatif (-1)"]()
assert(GL.Relation(aqua) == "warning" and aqua.reputation == -1)
r.buttons.Ennemi()
r.buttons["Avis positif (+1)"]()
assert(GL.Relation(aqua) == "warning" and aqua.reputation == -9, "positive step can leave red tier")
r.buttons.Automatique()

open({ unit = "gone", lineID = 10 }, "MENU_UNIT_CHAT_ROSTER").buttons.Ami()
assert(GL.Get("guid:Player-1-darkness").surname == "FordDustiness", "chat surname preserved")
open({ name = "Same", server = "SurnameOne" }).buttons.Ami()
open({ name = "Same", server = "SurnameTwo" }).buttons.Ennemi()
assert(GL.Relation(GL.Get("name:same surnameone")) == "friend")
assert(GL.Relation(GL.Get("name:same surnametwo")) == "enemy", "identical first names stay separate")

-- The chat's links write "First-Last", with or without a realm (0.64.2).
open({ name = "Link-Writing" }).buttons.Ami()
open({ name = "Other Writing-CAMWOWEU5Realm2PvP" }).buttons.Ennemi()
assert(GL.Relation(GL.Get("name:link writing")) == "friend" and GL.Relation(GL.Get("name:other writing")) == "enemy")
-- Forever's friend list is Battle.net's: the menu knows the account, the game says the character.
local accounts = {
    [31] = { gameAccountInfo = { characterName = "Battle Friend", playerGuid = "Player-1-bnet" } },
    [32] = { gameAccountInfo = { characterName = "Some Hero" } },
}
C_BattleNet = { GetAccountInfoByID = function(id) return accounts[id] end }
open({ name = "|Kq31|k", bnetIDAccount = 31 }, "MENU_UNIT_BN_FRIEND").buttons.Ami()
local battle = GL.Get("guid:Player-1-bnet")
assert(battle and battle.fullName == "Battle Friend" and GL.Relation(battle) == "friend", "a Battle.net friend's character")
assert(not next(open({ name = "|Kq32|k", bnetIDAccount = 32 }, "MENU_UNIT_BN_FRIEND").buttons), "playing another game: no entry")
assert(not next(open({ name = "|Kq33|k", bnetIDAccount = 33 }, "MENU_UNIT_BN_FRIEND").buttons), "away: no entry")
C_BattleNet = nil

local function childButton(parent, text)
    for _, child in ipairs(parent.children) do if child.text == text and child.scripts.OnClick then return child end end
    error("missing button " .. text)
end
local function click(frame) assert(frame.enabled ~= false, "disabled button") frame.scripts.OnClick(frame, "LeftButton") end

r.buttons["Ajouter une note"]()
assert(GrudgeLedgerNote:IsShown())
GrudgeLedgerNote.edit:SetText("Super donjon, personne cool |cff00ff00")
click(childButton(GrudgeLedgerNote, "Enregistrer"))
assert(#aqua.notes == 1 and aqua.notes[1].text:find("Super donjon", 1, true))
assert(GrudgeLedgerNote.selectedNote == aqua.notes[1] and GrudgeLedgerNote.draft:GetText() == "Note enregistrée" and not GL.Get("guid:Player-1-megumin"))
GL.EditNote(aqua)
GrudgeLedgerNote.edit:SetText("Brouillon conservé")
GrudgeLedgerNote:Hide()
GL.EditNote(aqua)
assert(GrudgeLedgerNote.edit:GetText() == "Brouillon conservé", "Escape/close keeps unsaved draft")
GrudgeLedgerNote.edit:SetText(string.rep("Ligne de note\n", 40))
assert(GrudgeLedgerNote.edit:GetHeight() > GrudgeLedgerNote.scroll:GetHeight(), "multiline editor child must grow beyond viewport")
GrudgeLedgerNote.edit.scripts.OnCursorChanged(GrudgeLedgerNote.edit, 0, -520, 1, 13)
assert(GrudgeLedgerNote.scroll:GetVerticalScroll() >= 533-GrudgeLedgerNote.scroll:GetHeight(), "cursor follows down beyond viewport")
GrudgeLedgerNote.edit.scripts.OnCursorChanged(GrudgeLedgerNote.edit, 0, -2, 1, 13)
assert(GrudgeLedgerNote.scroll:GetVerticalScroll() == 2, "cursor follows back to top")
GrudgeLedgerNote.edit:SetText("Court")
assert(GrudgeLedgerNote.scroll:GetVerticalScroll() == 0, "shortening note clamps stale scroll offset")
GrudgeLedgerNote.edit:SetText(string.rep("é", 1001))
click(childButton(GrudgeLedgerNote, "Enregistrer"))
assert(GrudgeLedgerNote:IsShown() and #aqua.notes == 1, "over-byte-limit note rejected without losing editor")

r.buttons["Ouvrir la fiche"]()
assert(GrudgeLedgerWindow:IsShown())
assert(GrudgeLedgerWindow.detailScroll.fullText:find("||cff00ff00", 1, true), "notes rendered as literal text")
GL.RecordPvP(aqua, "death", "confirmed", "Déduction", "ui-test")
assert(GL.Relation(aqua) == "enemy" and aqua.reputation == -5, "automatic keeps new PvP debt visible")
assert(GrudgeLedgerWindow.metrics.deaths.value:GetText() == "1 fois" and GrudgeLedgerWindow.metrics.deaths.value:GetText() == "1 fois", "summary separates the probable death from confirmed deaths")
assert(GrudgeLedgerWindow.balance:GetText() == "-5")
GL.RecordPvP(aqua, "kill", "confirmed", "Direct", "ui-repayment")
r.buttons.Automatique()
assert(GL.Relation(aqua) == "warning" and aqua.reputation == -4)
-- Owner report (0.61.1): once you are ahead, the figure says so ("+n") instead of "0", with a
-- sentence; the relation still does not become a friendship.
do
    local probe = GL.IdentityFromName("Avance", "Exemple", "Player-1-ahead-example")
    GL.RecordPvP(probe, "aggression", "confirmed", "Direct", "ahead-a")
    GL.RecordPvP(probe, "death", "confirmed", "Direct", "ahead-d")
    for i = 1, 12 do GL.RecordPvP(probe, "kill", "confirmed", "Direct", "ahead-k" .. i) end
    local score, raw, gestures = GL.AutomaticBalance(GL.Get(probe))
    assert(score == 0 and raw > 0 and gestures == 0, score .. " " .. raw)
    GL.ShowLedger(GL.Get(probe).key)
    assert(GrudgeLedgerWindow.balance:GetText() == "+" .. raw, GrudgeLedgerWindow.balance:GetText())
    assert(GrudgeLedgerWindow.scoreContext:GetText():find("Vous menez de " .. raw, 1, true), GrudgeLedgerWindow.scoreContext:GetText())
    assert(GL.Relation(GL.Get(probe)) ~= "friend")
    -- 0.61.2, then 24/11: the figure is gold, with a breathing halo and a gold star on each side; a debt
    -- turns them red, with ruby stars; an even balance has no light.
    local light = GrudgeLedgerWindow.balanceLight
    assert(light:IsShown() and #light.stars == 3 and light.kind == "gold")
    for _ = 1, 40 do light:GetScript("OnUpdate")(light, 0.1) end
    light:GetScript("OnUpdate")(light, 0.1)
    GL.ShowLedger(aqua.key)
    assert(light:IsShown() and light.kind == "ruby", "a debt has ruby stars")
    -- Owner, 26/11: a +1 earned by friendly gestures is a friend's, in green, not the gold of victories.
    local pal = GL.IdentityFromName("Copain", "Exemple", "Player-1-friend-example")
    GL.Remember(pal)
    table.insert(GL.Get(pal).history, { kind = "reputation", source = "emote", delta = 1, time = GetServerTime() })
    local friendly = GL.AutomaticBalance(GL.Get(pal))
    assert(friendly == 1, "one friendly gesture: " .. tostring(friendly))
    for _, star in ipairs(light.stars) do star.SetTexture = function(self, value) self.texture = value end end
    GL.ShowLedger(GL.Get(pal).key)
    local r, g = unpack(GrudgeLedgerWindow.balance.color)
    assert(GrudgeLedgerWindow.balance:GetText() == "+1" and light.kind == "friend" and g > r, "the friend's +1 is green")
    assert(tostring(light.stars[1].texture):find("RelationFriend", 1, true), "green hearts, not gold stars")
    GL.ShowLedger(aqua.key)
end
assert(GrudgeLedgerWindow.reactions.neutral.active and not GrudgeLedgerWindow.reactions.warning.active
    and GrudgeLedgerWindow.reactions.warning.outline[1]:IsShown(), "automatic outlines the effective dangerous relation")
assert(GrudgeLedgerWindow.detailStatus:GetText():find("Méfiance", 1, true))
GL.SetReaction(aqua, "friend")
click(GrudgeLedgerWindow.reactions.neutral)
assert(GL.Relation(aqua) == "warning" and aqua.reputation == -4, "journal button shares the same automatic calculation")
click(GrudgeLedgerWindow.detailTabs.history)
assert(GrudgeLedgerWindow.historyPage.rows[1].title:GetText():find("Classement automatique réactivé",1,true))
GL.SetReaction(aqua, "warning")
local status = GrudgeLedgerWindow.detailStatus
assert(status:GetText():find("Méfiance", 1, true) and status.color[1] > status.color[2] and status.color[2] > status.color[3], "warning uses readable orange ink and an explicit status label")
for _,row in ipairs(GrudgeLedgerWindow.historyPage.rows) do assert(not row.event or row.event.kind ~= "aggression","history does not invent aggression events") end
click(GrudgeLedgerWindow.detailTabs.summary)
assert(GrudgeLedgerWindow.detailScroll.fullText:find("0 agression", 1, true))
click(GrudgeLedgerWindow.actions[1])
assert(GL.Relation(aqua) == "friend")
GrudgeLedgerWindow.search:SetText("%")
click(GrudgeLedgerWindow.searchButton)
assert(GrudgeLedgerWindow.total:GetText():find("0 personne", 1, true), "search is literal, no Lua pattern")
GrudgeLedgerWindow.search:SetText("")
click(GrudgeLedgerWindow.searchButton)

SlashCmdList.GRUDGELEDGER("options")
assert(GrudgeLedgerSettings:IsShown())
click(GrudgeLedgerSettings.tabs.alerts)
local check = GrudgeLedgerSettings.checks.sounds
check:SetChecked(false) click(check)
assert(GL.Settings().sounds == false)
click(GrudgeLedgerSettings.tabs.relations)
local socialCheck = GrudgeLedgerSettings.checks.socialTracking
socialCheck:SetChecked(false) click(socialCheck)
assert(GL.Settings().socialTracking == false)
assert(not next(cvars), "no automatic changes to nameplate settings")
mock.SetCombat(true)
click(GrudgeLedgerSettings.tabs.appearance)
local recognition = childButton(GrudgeLedgerSettings.pages.appearance, "Activer le repérage")
click(recognition)
SlashCmdList.GRUDGELEDGER("reperage")
assert(not next(cvars), "no restricted CVar changes in combat")
assert(not GL.Settings().nameColor, "combat rejection also preserves addon preferences")
mock.SetCombat(false)
local allowed = { nameplateShowFriendlyPlayers = true, nameplateShowEnemies = true, nameplateShowAll = true }
C_CVar = {
    SetCVar = function(key, value) assert(allowed[key], "obsolete or unrelated CVar") cvars[key] = value end,
    GetCVar = function(key) return cvars[key] and tostring(cvars[key]) or "0" end,
}
click(recognition)
assert(cvars.nameplateShowFriendlyPlayers == 1 and cvars.nameplateShowEnemies == 1 and cvars.nameplateShowAll == 1)
assert(not cvars.nameplateShowFriends, "use Forever's current friendly-player filter")
assert(GL.Settings().markers and GL.Settings().nameColor)
assert(GrudgeLedgerSettings.checks.nameColor:GetChecked())
assert(GrudgeLedgerSettings.plateStatus:GetText():find("Barres alliées : activées", 1, true))
GL.SetSetting("markers", false) GL.SetSetting("nameColor", false)
cvars.nameplateShowFriendlyPlayers = 0
SlashCmdList.GRUDGELEDGER("reperage")
assert(cvars.nameplateShowFriendlyPlayers == 1 and GL.Settings().markers and GL.Settings().nameColor,
    "command and button share the complete setup")
C_CVar.SetCVar = function() error("CVar refused") end
cvars.nameplateShowFriendlyPlayers = 0
SlashCmdList.GRUDGELEDGER("repérage")
assert(mock.messages[#mock.messages]:find("pas confirmé", 1, true), "do not claim success after a refused setting")
C_CVar = nil
SlashCmdList.GRUDGELEDGER("reperage")
assert(cvars.nameplateShowFriendlyPlayers == 1, "legacy global API fallback")
SlashCmdList.GRUDGELEDGER("+ Super donjon")
local megumin = GL.Get("guid:Player-1-megumin")
assert(megumin.reputation == 1 and GL.Relation(megumin) == "friend")
assert(megumin.history[#megumin.history].evidence == "Super donjon", "macro reason preserves text")
SlashCmdList.GRUDGELEDGER("- Mauvais souvenir")
assert(megumin.reputation == 0)
SlashCmdList.GRUDGELEDGER("mefiance")
assert(megumin.reputation == -1 and GL.Relation(megumin) == "warning")
SlashCmdList.GRUDGELEDGER("ennemi")
assert(megumin.reputation == -10 and GL.Relation(megumin) == "enemy")
SlashCmdList.GRUDGELEDGER("ami")
assert(GL.Relation(megumin) == "friend")
SlashCmdList.GRUDGELEDGER("neutre")
assert(GL.Relation(megumin) == "neutral")
GL.RecordPvP(megumin, "death", "confirmed", "Observed", "command-death")
GL.RecordPvP(megumin, "kill", "confirmed", "Direct", "command-repayment")
for _, command in ipairs({ "auto", "automatique", "neutre" }) do
    GL.SetReaction(megumin, "friend")
    SlashCmdList.GRUDGELEDGER(command)
    assert(megumin.reputation == -4 and GL.Relation(megumin) == "warning" and megumin.reactionSource == "automatic")
end
SlashCmdList.GRUDGELEDGER("note Très bon donjon avec cette personne !")
assert(megumin.notes[1].text == "Très bon donjon avec cette personne !")
SlashCmdList.GRUDGELEDGER("note")
assert(GrudgeLedgerNote:IsShown() and GrudgeLedgerNote.identity.guid == megumin.guid)
local beforeReputation = megumin.reputation
units.target = nil
SlashCmdList.GRUDGELEDGER("- Sans cible")
assert(megumin.reputation == beforeReputation, "missing target must not reuse old macro identity")
SlashCmdList.GRUDGELEDGER("debug")
for _, frame in ipairs({ GrudgeLedgerWindow, GrudgeLedgerSettings }) do
    assert(frame.topLevel and frame.raised > 0, "all windows must be top-level and raised on opening")
end
local raised = GrudgeLedgerWindow.raised
GL.EditNote(aqua)
assert(GrudgeLedgerWindow.raised > raised and GrudgeLedgerNote:IsShown(), "reopening the embedded editor raises its book")
raised = GrudgeLedgerWindow.raised
GL.ShowLedger(aqua.key)
assert(GrudgeLedgerWindow.raised > raised, "reopening visible ledger raises it")
raised = GrudgeLedgerSettings.raised
SlashCmdList.GRUDGELEDGER("settings")
assert(GrudgeLedgerSettings.raised > raised, "reopening visible settings raises it")
assert(#GL.errors == 0, "UI callbacks must not silently error")
print("PASS ui_menu: immutable click targets, context validation, exact identities, direct relations, notes/drafts, rendering, settings, no forced UI/CVars.")
