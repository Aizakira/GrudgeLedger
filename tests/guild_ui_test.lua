-- Guild actions exercise the actual UI/Menu/Core against native-frame mocks. The old guild form left
-- in 0.63.1 (owner, 01/12): every way to it now opens the guild's sheet in the book.
local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
assert(loadfile(TEST_ROOT .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(TEST_ROOT .. "/UITheme.lua"))()
assert(loadfile(TEST_ROOT .. "/UI.lua"))()
assert(loadfile(TEST_ROOT .. "/Menu.lua"))()
local GL, units = GrudgeLedger, mock.units
GL.InitDB()
assert(GL.ShowGuilds == nil and not GrudgeLedgerGuilds, "the old guild form is gone")
-- The book's pages are Relations.lua's: only the way there is checked here.
local opened = {}
GL.RelationsPages = {
    OpenGuildSheet = function(name, realm, faction) opened[#opened + 1] = { sheet = name, realm = realm, faction = faction } end,
    OpenGuild = function(page) opened[#opened + 1] = { book = page or "default" } end,
}
local function last() return opened[#opened] end

local function click(frame)
    assert(frame.enabled ~= false, "disabled button")
    frame.scripts.OnClick(frame, "LeftButton")
end
local function open(context)
    local root = mock.NewMenu()
    mock.menuHooks.MENU_UNIT_PLAYER(nil, root, context)
    local submenu = assert(root.children["Grudge Ledger"])
    assert(#root.entries == 2 and not next(root.buttons), "guilds must not expand the root menu")
    assert(not submenu.buttons["Guilde : ennemie"], "guild actions belong in their own nested submenu")
    return submenu.children.Guilde or submenu
end

assert(not open({ unit = "target" }).buttons["Guilde : ennemie"], "guild actions only when guild known")
units.target.guild = "Les Voyageurs Test"
local captured = open({ unit = "target" })
assert(captured.buttons["Guilde : amie"] and captured.buttons["Guilde : méfiance"] and captured.buttons["Guilde : ennemie"] and captured.buttons["Guilde : neutre"])
assert(not next(GL.db.guilds) and not next(GL.db.players), "opening menu must not create guild or person")
units.target = { name = "Megumin", surname = "Crimson", guid = "Player-1-megumin", guild = "Crimson Demons" }
captured.buttons["Guilde : ennemie"]()
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "enemy", "menu keeps original guild after target switch")
assert(not GL.GetGuildRule("Crimson Demons"), "switched target guild remains untouched")
captured.buttons["Guilde : gérer / ajouter une note"]()
assert(last().sheet == "Les Voyageurs Test", "the menu opens the captured guild's sheet in the book")

-- Exact names and realms: the same name on another realm is another guild.
GL.SetGuildReaction("Guildes lointaines", "friend", "Très bon groupe", "Forever")
GL.SetGuildReaction("Guildes lointaines", "enemy", "", "Autre royaume")
assert(GL.GetGuildRule("Guildes lointaines", "Forever").reaction == "friend", "realm remains part of guild identity")
assert(GL.GetGuildRule("Guildes lointaines", "Forever").note == "Très bon groupe" and GL.GetGuildRule("Guildes lointaines", "Autre royaume").note == "")
assert(not GL.SetGuildReaction("Guildes lointaines", "enemy", string.rep("é", 1001), "Autre royaume"), "a note over 2000 bytes is refused")
assert(GL.GetGuildRule("Guildes lointaines", "Autre royaume").note == "", "a refused note keeps the saved one")
assert(not GL.SetGuildReaction("|cff00ff00Bad", "enemy"), "invalid exact names rejected")
assert(not GL.GetGuildRule("|cff00ff00Bad"))

units.target = { name = "Joueur", surname = "Exemple", guid = "Player-1-guild-test", guild = "Les Voyageurs Test" }
SlashCmdList.GRUDGELEDGER("guilde ennemi")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "enemy")
GL.SetGuildReaction("Les Voyageurs Test", "enemy", "Agression en groupe |cff00ff00")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "enemy", "note edit preserves guild reaction")
local gros = GL.Remember(GL.Identity("target"))
GL.ShowLedger(gros.key)
assert(GL.Relation(gros) == "enemy" and GL.RelationSource(gros) == "guild")
assert(GrudgeLedgerWindow.detailSource:GetText():find("Avis hérité de la guilde", 1, true))
-- An inherited opinion is computed, not chosen: Automatique is lit, Ennemi only outlined (owner 23/11).
assert(GrudgeLedgerWindow.reactions.neutral.active and not GrudgeLedgerWindow.reactions.enemy.active
    and GrudgeLedgerWindow.reactions.enemy.outline[1]:IsShown(), "guild inheritance outlines the effective reaction")
assert(GrudgeLedgerWindow.detailGuild:GetText() == "Guilde : Les Voyageurs Test")
assert(GrudgeLedgerWindow.detailScroll.fullText:find("||cff00ff00", 1, true), "guild note is rendered literally")
local before = #opened
click(GrudgeLedgerWindow.tools) click(GrudgeLedgerWindow.guildButton)
assert(#opened == before + 1 and last().sheet == "Les Voyageurs Test", "the sheet's Guilde button opens the guild's sheet")
GL.SetReaction(gros, "friend")
assert(GL.Relation(gros) == "friend", "individual opinion takes priority over guild")
assert(GrudgeLedgerWindow.detailSource:GetText() == "Avis personnel")
assert(GrudgeLedgerWindow.reactions.friend.selection:IsShown() and not GrudgeLedgerWindow.reactions.enemy.selection:IsShown(),
    "manual override updates the selected reaction without hiding its provenance")
SlashCmdList.GRUDGELEDGER("guilde mefiance")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "warning")
SlashCmdList.GRUDGELEDGER("guilde ami")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "friend")
SlashCmdList.GRUDGELEDGER("guilde neutre")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "neutral")
SlashCmdList.GRUDGELEDGER("guilde")
assert(last().sheet == "Les Voyageurs Test", "/gl guilde opens the target's guild sheet")
assert(open({ name = "Joueur Exemple", guid = gros.guid }).buttons["Guilde : ennemie"], "chat can use an exact known player's guild")
units.target.guild = nil
assert(open({ unit = "target" }).buttons["Guilde : ennemie"], "missing lookup retains last known guild")
GL.Remember({ name = gros.name, surname = gros.surname, guid = gros.guid, guildKnown = true })
assert(not open({ unit = "target" }).buttons["Guilde : ennemie"], "explicit cleared membership invalidates cached guild too")
units.target.guild = mock.secret
assert(not open({ unit = "target" }).buttons["Guilde : ennemie"], "secret guild must not be used")
units.target = nil
SlashCmdList.GRUDGELEDGER("guilde ennemi")
assert(GL.GetGuildRule("Les Voyageurs Test").reaction == "neutral", "macro cannot reuse stale target guild")
SlashCmdList.GRUDGELEDGER("guilde")
assert(last().book == "default", "/gl guilde without a target's guild opens the guild's book")
assert(#GL.errors == 0, "guild callbacks must not silently error")
print("PASS guild_ui: immutable menu guilds, exact names/realms, note bounds, manual priority, macro safety, every way to a guild opens its sheet in the book.")
