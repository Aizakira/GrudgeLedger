local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
getmetatable(UIParent).__index.HighlightText = function(self) self.highlighted = true end
function GetBuildInfo() return "1.16.0", "63690", "Nov 1 2026", 16001 end
C_AddOns = { IsAddOnLoaded = function(name) return name == "TidyPlates_ThreatPlates" end }
assert(loadfile(TEST_ROOT .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(TEST_ROOT .. "/UITheme.lua"))()
assert(loadfile(TEST_ROOT .. "/UI.lua"))()
assert(loadfile(TEST_ROOT .. "/Social.lua"))()
local GL = GrudgeLedger
GL.InitDB()
assert(not GrudgeLedgerCorrections and not GrudgeLedgerDiagnostic, "no automatic popup")
local function button(parent, text)
    for _, child in ipairs(parent.children) do if child.text == text and child.scripts.OnClick then return child end end
    error("missing button " .. text)
end
local function click(frame)
    assert(frame.enabled ~= false, "disabled button")
    assert(frame.scripts.OnClick)(frame, "LeftButton")
end
local first = GL.Identity("target")
local record = GL.Remember(first)
GL.AddNote(first, "PRIVATE note inside journal")
for i = 1, 8 do GL.RecordPvP(first, "death", "confirmed", "Déduction " .. i, "death" .. i) end
GL.RecordAggression(first, "confirmed", "Preuve directe |cff00ff00", "aggression")
local latest = record.history[#record.history]
local historyLength = #record.history
GL.ShowLedger(record.key)
local function openCorrections()
    click(GrudgeLedgerWindow.tools)
    assert(GrudgeLedgerWindow.toolsMenu:IsShown())
    click(button(GrudgeLedgerWindow.toolsMenu, "Corriger le PvP"))
end
openCorrections()
local history = GrudgeLedgerWindow.historyPage
assert(history.kind == "pvp" and history.total:GetText():find("sur 9",1,true))
assert(not GrudgeLedgerCorrections, "selecting the PvP filter does not prompt or change a counter")
click(history.rows[1].details)
local f = GrudgeLedgerCorrections
assert(f:IsShown() and f.topLevel and f.raised > 0)
assert(f.certainty:GetText() == "JcJ" and f.scroll.fullText:find("||cff00ff00",1,true))
assert(f.who:GetText() == record.fullName and f.event == latest and not latest.voided)
click(f.keep) assert(not f:IsShown() and not latest.voided, "Conserver leaves the event and statistics unchanged")
click(history.next) click(history.next)
assert(history.offset == 6 and history.rows[3].event.evidence == "Déduction 1")
click(history.prev) click(history.prev)
click(history.rows[1].details)
local originalUndo = f.confirm.scripts.OnClick
mock.units.target = { name = "Megumin", surname = "Crimson", guid = "Player-1-megumin" }
local other = GL.SetReaction(GL.Identity("target"), "friend")
GL.RecordPvP(other,"death","confirmed","Autre personne","otherdeath")
GL.ShowLedger(other.key)
click(f.confirm)
assert(latest.voided and record.pvp.aggressions == 0 and #record.history == historyLength)
assert(other.pvp.deaths == 1 and other.reaction == "friend", "selection cannot redirect the pending correction")
originalUndo()
assert(record.pvp.aggressions == 0, "stale callbacks cannot subtract twice")
assert(not GL.RecordAggression(first,"confirmed","same observation","aggression"))
GL.ShowLedger(record.key)
click(GrudgeLedgerWindow.detailTabs.history)
assert(history.rows[1].badge:GetText():find("Annulé",1,true))
click(history.rows[1].details)
assert(not f.confirm.enabled and f.effect:GetText():find("exclu",1,true))
click(f.keep)
assert(#record.notes == 1 and record.notes[1].text == "PRIVATE note inside journal")
GL.ShowLedger(other.key) openCorrections()
click(history.rows[1].details)
originalUndo()
assert(other.pvp.deaths == 1, "stale confirmation cannot mutate a newly presented event")
click(f.confirm)
assert(other.pvp.deaths == 0 and other.reaction == "friend" and other.reputation == 1)
-- Two distinct victories after one death. Attesting to one preserves the original fight
-- and moves that one win between buckets, even if the UI callback fires twice.
GL.RecordPvP(other, "death", "confirmed", "log", "ambush")
local _, win1 = GL.RecordPvP(other, "kill", "confirmed", "honor", "win-1")
local _, win2 = GL.RecordPvP(other, "kill", "confirmed", "honor", "win-2")
assert(other.pvp.kills == 2 and GL.ContactMatchup(other).kills == 2)
GL.ShowLedger(other.key) openCorrections()
click(history.rows[2].details)
click(f.confirm)
assert(win1.voided and not win2.voided and other.pvp.kills == 1)
local _, sharedHonor = GL.RecordPvP(other, "kill", "confirmed", "Honneur partagé", "shared")
assert(GL.VoidPvP(other, sharedHonor, false, "other-killer"))
click(history.rows[1].details)
assert(not f.attest and f.scroll.fullText:find("un autre joueur", 1, true)
    and f.scroll.fullText:find("Honneur partagé", 1, true) and not f.scroll.fullText:find("à confirmer", 1, true))
click(f.keep)
local empty = GL.Remember(GL.IdentityFromName("Nobody","Else","Player-1-empty"))
GL.ShowLedger(empty.key) openCorrections()
assert(history.total:GetText() == "0 événement" and not history.rows[1]:IsShown() and history.rows[1].event == nil)

GL.SetGuildReaction("PRIVATE guild", "enemy", "PRIVATE guild note")
GL.errors = { { text = "PRIVATE raw error Aqua Player-1-aqua" }, { text = "PRIVATE more details" } }
GL.db.settings.unrelatedPrivateSetting = "PRIVATE hidden setting"
mock.cvars.nameplateShowFriendlyPlayers = 0
mock.cvars.nameplateShowEnemies = 1
mock.cvars.nameplateShowAll = "PRIVATE invalid CVar value"
SlashCmdList.GRUDGELEDGER("settings")
click(GrudgeLedgerSettings.tabs.data)
click(button(GrudgeLedgerSettings.pages.data, "Afficher le rapport"))
local d = GrudgeLedgerDiagnostic
local text = d.edit:GetText()
assert(d:IsShown() and d.edit.focus and d.edit.highlighted and d.topLevel)
assert(text:find("Client : 1.16.0", 1, true) and text:find("Build : 63690", 1, true) and text:find("Interface : 16001", 1, true))
assert(text:find("Intégration détectée : Threat Plates", 1, true))
assert(text:find("Erreurs conservées : 2", 1, true))
assert(text:find("markers : oui", 1, true) and text:find("CombatLogGetCurrentEventInfo : non", 1, true))
assert(text:find("nameplateShowFriendlyPlayers : 0", 1, true) and text:find("nameplateShowEnemies : 1", 1, true))
assert(text:find("nameplateShowAll : indisponible", 1, true), "only allowlisted boolean CVar values may be shared")
for _, forbidden in ipairs({ "PRIVATE", "Aqua", "Megumin", "Player-1-", "Déduction", "Autre personne", "Forever", "unrelatedPrivateSetting" }) do
    assert(not text:find(forbidden, 1, true), "diagnostic leaked " .. forbidden)
end
-- 0.61.0: the last errors are kept from one session to the next and listed in the report. In the
-- anonymous report a Lua error shows its file and line with player identifiers masked; any other
-- note is replaced, because it may name a player.
GL.db.errorLog = {
    { time = GL.Now(), version = "0.61.0", count = 3, text = "Interface\AddOns\GrudgeLedger\UI.lua:12: attempt to index Player-1-PRIVATEID (a nil value)" },
    { time = GL.Now(), version = "0.61.0", count = 1, text = "Entrée invalide : name:Megumin" },
}
SlashCmdList.GRUDGELEDGER("rapport")
text = d.edit:GetText()
assert(text:find("Dernières erreurs :", 1, true) and text:find("UI.lua:12: attempt to index Player-…", 1, true) and text:find("×3", 1, true), text)
assert(text:find("note interne", 1, true) and not text:find("Megumin", 1, true) and not text:find("PRIVATEID", 1, true), "no name in the anonymous report")
assert(text:find("Langue : ", 1, true) and text:find("Fiches : ", 1, true))
SlashCmdList.GRUDGELEDGER("traces")
assert(d.edit:GetText():find("Megumin", 1, true), "the local log keeps the full text")
-- 0.65.0: the bug button of every book. A link already selected, to paste in a browser: the report is in
-- it, percent-encoded, without any name; the window closes once the link is copied.
local afterCopy
C_Timer = { After = function(_, callback) afterCopy = callback end }
click(GrudgeLedgerSettings.bugButton)
local bug = GrudgeLedgerBugReport
local link = bug.edit:GetText()
local function decoded(address)
    return (address:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end
assert(bug:IsShown() and bug.edit.focus and bug.edit.highlighted)
assert(link:find("https://github.com/Aizakira/GrudgeLedger/issues/new?template=bug.md&title=", 1, true) == 1)
assert(not link:find("[^%w%-%._~%%:/%?=&]"), "only characters a browser's address takes: " .. link)
assert(decoded(link):find("Ce qui s’est passé", 1, true) and decoded(link):find("Grudge Ledger " .. GL.version, 1, true))
assert(decoded(link):find("UI.lua:12: attempt to index Player-…", 1, true), decoded(link))
for _, forbidden in ipairs({ "PRIVATE", "Aqua", "Megumin" }) do
    assert(not decoded(link):find(forbidden, 1, true), "the link leaked " .. forbidden)
end
bug.edit:SetText("x")
bug.edit:GetScript("OnTextChanged")(bug.edit, true)
assert(bug.edit:GetText() == link, "a typed letter does not break the link")
assert(bug.feedback:GetText() == "https://www.curseforge.com/wow/addons/grudge-ledger/comments")
IsControlKeyDown = function() return false end
bug.edit:GetScript("OnKeyDown")(bug.edit, "C")
assert(not afterCopy, "C alone copies nothing")
IsControlKeyDown = function() return true end
bug.edit:GetScript("OnKeyDown")(bug.edit, "C")
assert(bug:IsShown(), "the window stays until the game has read the selection")
afterCopy()
assert(not bug:IsShown() and mock.messages[#mock.messages]:find("Lien copié", 1, true))
IsControlKeyDown = nil
for i = 1, 20 do
    GL.db.errorLog[i] = { time = GL.Now(), version = "0.65.0", count = 1, text = "GrudgeLedger/UI.lua:" .. i .. ": " .. ("é"):rep(200) }
end
SlashCmdList.GRUDGELEDGER("bug")
assert(#bug.edit:GetText() <= 3600 and decoded(bug.edit:GetText()):find("UI.lua:20:", 1, true), "the latest error first, a bounded address")
bug:Hide()
C_Timer = nil
GL.db.errorLog = nil
local before = #GL.errors
GL.Debug("essai")
GL.Debug("essai")
assert(#GL.db.errorLog == 1 and GL.db.errorLog[1].count == 2 and GL.db.errorLog[1].version == GL.version, "a repeated error is counted, not piled")
GL.db.errorLog = nil
GL.errors[#GL.errors] = nil
GL.errors[#GL.errors] = nil
assert(#GL.errors == before, "the session list is as it was")
SlashCmdList.GRUDGELEDGER("debug")
local messageCount = #mock.messages
local raised = d.raised
SlashCmdList.GRUDGELEDGER("debug")
assert(#mock.messages == messageCount and d.raised > raised, "debug opens safe report and never prints raw errors")
d.edit.highlighted = false
click(button(d, "Tout sélectionner"))
assert(d.edit.highlighted)
C_AddOns.IsAddOnLoaded = function() return true, false end
SlashCmdList.GRUDGELEDGER("debug")
assert(d.edit:GetText():find("Intégration détectée : aucune", 1, true), "loading but not loaded is not an active integration")
GetBuildInfo = function() error("PRIVATE API failure") end
C_AddOns, IsAddOnLoaded = nil, nil
GL.Settings().markers = false
SlashCmdList.GRUDGELEDGER("debug")
text = d.edit:GetText()
assert(text:find("Client : indisponible", 1, true) and text:find("markers : non", 1, true))
assert(not text:find("PRIVATE", 1, true) and #GL.errors == 2, "unavailable metadata fails quietly without raw details")
GetBuildInfo = function() return mock.secret, mock.secret, "PRIVATE build date", mock.secret end
SlashCmdList.GRUDGELEDGER("debug")
assert(GrudgeLedgerDiagnostic.edit:GetText():find("Interface : indisponible", 1, true))
assert(#GL.errors == 2, "UI callbacks introduce no errors")
local scheduled, ran
local preparations = 0
GL.PrepareDruidRadar = function()
    preparations = preparations + 1
    return false, "Préparation indisponible en combat."
end
SlashCmdList.GRUDGELEDGER("debug")
assert(preparations == 0, "opening diagnostic never changes the minimap")
click(button(d, "Préparer la minimap"))
assert(preparations == 1 and d:IsShown() and not d.edit.focus and d.radarStatus:GetText():find("en combat", 1, true))
GL.PrepareDruidRadar = function() return true, "Minimap prête. Lancez « Validation druide »." end
click(button(d, "Préparer la minimap"))
assert(d:IsShown() and d.radarStatus:GetText():find("prête", 1, true) and not scheduled and not ran, "preparation stays open and never starts a scan")
C_Timer = { After = function(delay, callback) assert(delay == 3); scheduled = callback end }
SlashCmdList.GRUDGELEDGERDRUIDRADAR = function(command) assert(command == "validation"); ran = true end
click(button(d, "Validation druide"))
assert(not d:IsShown() and scheduled and not ran, "hide diagnostic and allow pointer repositioning before test")
scheduled()
assert(ran, "diagnostic invokes the installed druid test")
print("PASS correction/diagnostic UI: paginated immutable events, retained cancellations and manual opinions, empty states, selected safe allowlisted report.")
