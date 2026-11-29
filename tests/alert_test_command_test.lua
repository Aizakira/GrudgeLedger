-- /gl test (owner, 29/11): every alert as it shows in play, with its own sound, and nothing recorded
-- (no player in the journal, no bounty, no guild message).
local mock, _, sounds = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
SOUNDKIT.LOOT_WINDOW_COIN_SOUND, SOUNDKIT.MAP_PING = 3, 4
SOUNDKIT.PVP_THROUGH_QUEUE, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 = 5, 6
local printed = {}
local nativePrint = GL.Print
GL.Print = function(text) printed[#printed + 1] = text end
local later = {}
C_Timer = C_Timer or {}
local nativeAfter = C_Timer.After
C_Timer.After = function(delay, fn) later[#later + 1] = { delay, fn } end
local function orders() local n = 0 for _ in pairs(GL.Bounties.List()) do n = n + 1 end return n end
local bounties = orders()
local expected = {
    { "ennemi", false, "Ennemi à proximité", 1 }, { "mefiance", false, "Méfiance à proximité", 1 },
    { "ami", false, "Ami à proximité", 2 }, { "prime", false, "Cible de prime à proximité", 3 },
    { "tueur", true, "Tueur de guilde", 5 }, { "reperage", false, "Repéré par la guilde · Ennemi", 1 },
    { "aide", false, "Appel à l’aide de Thalya", 1 }, { "signal", false, "Signal indirect · Ennemi", 4 },
    { "revanche", true, "Revanche", 6 }, { "compte", true, "Compte réglé", 6 }, { "groupe", true, "Bon groupe", nil },
    { "gagnee", true, "Prime remportée", 3 }, { "paiement", true, "Paiement envoyé", 3 }, { "regler", true, "Prime à régler", 3 },
}
assert(#expected == #GL.Display.TestKinds, "one test per alert")
for i, case in ipairs(expected) do
    assert(GL.Display.TestKinds[i] == case[1], case[1])
    local heard = #sounds
    SlashCmdList.GRUDGELEDGER("test " .. case[1])
    local frame = case[2] and GrudgeLedgerNearbyAlert or GrudgeLedgerAlertPreview
    local other = case[2] and GrudgeLedgerAlertPreview or GrudgeLedgerNearbyAlert
    assert(frame and frame:IsShown() and frame.title:GetText() == case[3], case[1] .. ": " .. tostring(frame and frame.title:GetText()))
    assert(not (other and other:IsShown()), case[1] .. ": one alert at a time")
    if case[4] then assert(#sounds == heard + 1 and sounds[#sounds] == case[4], case[1] .. ": its own sound")
    else assert(#sounds == heard, case[1] .. ": no sound, as in play") end
    assert(printed[#printed]:find(case[1], 1, true), case[1] .. ": told in the chat")
end
-- The frame of the player's faction (ChatGPT's kit v1, 29/11): the enemy's the other side's, the
-- friend's yours; your deaths and the bounty on the line under the guild.
local mine = UnitFactionGroup("player") == "Horde" and "Horde" or "Alliance"
local other = mine == "Horde" and "Alliance" or "Horde"
SlashCmdList.GRUDGELEDGER("test ennemi")
local alertFrame = GrudgeLedgerAlertPreview
assert(alertFrame.dressed == other and alertFrame.art:IsShown() and alertFrame.summary:GetText():find("Vos morts : 3", 1, true))
assert(alertFrame.guild:IsShown() and alertFrame.guild:GetText() == "<Les Crocs du Couchant>" and alertFrame.name:GetText() == "Bastian Griseforge")
SlashCmdList.GRUDGELEDGER("test ami")
assert(GrudgeLedgerAlertPreview.dressed == mine)
SlashCmdList.GRUDGELEDGER("test prime")
assert(GrudgeLedgerAlertPreview.summary:GetText():find("Prime active : 50 po", 1, true), GrudgeLedgerAlertPreview.summary:GetText())
SlashCmdList.GRUDGELEDGER("test gagnee")
assert(GrudgeLedgerNearbyAlert.dressed == other and GrudgeLedgerNearbyAlert:GetHeight() == 104)
-- At a glance (owner, 29/11): each kind its sign on the medallion and its colour.
local signs = { ennemi = "RelationEnemy", ami = "RelationFriend", mefiance = "RelationWarning", tueur = "ennemis-guilde",
    prime = "a-chasser", reperage = "guildes", aide = "guildes", revanche = "rivalites", compte = "bilan", groupe = "membres-actifs",
    gagnee = "dettes", paiement = "dettes", regler = "dettes" }
for kind, sign in pairs(signs) do
    SlashCmdList.GRUDGELEDGER("test " .. kind)
    local shownFrame = GrudgeLedgerNearbyAlert:IsShown() and GrudgeLedgerNearbyAlert or GrudgeLedgerAlertPreview
    -- Whole paths: a lost backslash leaves the game without the file (29/11).
    assert(shownFrame.badge.texture:find("Interface\\AddOns\\GrudgeLedger\\Media\\", 1, true)
        and shownFrame.aura.texture:find("Media\\BalanceGlow", 1, true), kind .. ": " .. tostring(shownFrame.badge.texture))
    assert(shownFrame.badge:IsShown() and shownFrame.badge.texture:find(sign, 1, true) and shownFrame.aura:IsShown(),
        kind .. ": " .. tostring(shownFrame.badge.texture))
end
-- A banner about gold with no player, and the settings' preview: the plain frame.
GrudgeLedgerNearbyAlert:Hide()
GL.ShowStoryBanner("bounty:received", "friend", "Paiement envoyé", "Primes", "Une note.")
assert(GrudgeLedgerNearbyAlert:IsShown() and not GrudgeLedgerNearbyAlert.dressed and GrudgeLedgerNearbyAlert:GetHeight() == 112)
GrudgeLedgerNearbyAlert:Hide()
GrudgeLedgerAlertPreview:Hide()
assert(GL.Display.PreviewAlert("enemy") and not GrudgeLedgerAlertPreview.dressed and not GrudgeLedgerAlertPreview.art:IsShown())
-- The bounty's alert says what the guild offers; the killer's "Rechercher" posts nothing.
SlashCmdList.GRUDGELEDGER("test prime")
assert(GrudgeLedgerAlertPreview.note:GetText():find("50 po", 1, true), GrudgeLedgerAlertPreview.note:GetText())
SlashCmdList.GRUDGELEDGER("test tueur")
local action = assert(GrudgeLedgerNearbyAlert.action)
assert(action:IsShown() and action:GetText() == "Rechercher")
action:GetScript("OnClick")(action, "LeftButton")
assert(orders() == bounties and printed[#printed]:find("aucun avis", 1, true), "a test posts no wanted notice")
-- Nothing in the journal: the invented players stay invented.
assert(not GL.Get("test:enemy") and not GL.Get("test:friend") and #GL.SearchPlayers({ query = "Griseforge" }) == 0)
-- Other names, the list, and all of them one after another.
SlashCmdList.GRUDGELEDGER("test enemy")
assert(GrudgeLedgerAlertPreview:IsShown() and GrudgeLedgerAlertPreview.title:GetText() == "Ennemi à proximité")
SlashCmdList.GRUDGELEDGER("test")
assert(printed[#printed]:find("ennemi|mefiance", 1, true) and printed[#printed]:find("|tout", 1, true), printed[#printed])
SlashCmdList.GRUDGELEDGER("test inconnu")
assert(printed[#printed]:find("/gl test", 1, true))
later = {}
SlashCmdList.GRUDGELEDGER("test tout")
assert(#later == #expected - 1 and later[1][1] == 9 and later[#later][1] == 9 * (#expected - 1))
for _, call in ipairs(later) do call[2]() end
assert(GrudgeLedgerNearbyAlert:IsShown() and GrudgeLedgerNearbyAlert.title:GetText() == "Prime à régler")
-- Without sound in the settings: shown, silent, and said.
GL.Settings().sounds = false
local heard = #sounds
SlashCmdList.GRUDGELEDGER("test ennemi")
assert(GrudgeLedgerAlertPreview:IsShown() and #sounds == heard)
local said = false
for _, line in ipairs(printed) do if line:find("sons sont coupés", 1, true) then said = true end end
assert(said, "the missing sound is told")
GL.Settings().sounds = true
GL.Print, C_Timer.After = nativePrint, nativeAfter
print("PASS alert tests: /gl test shows every alert as in play, with its own sound, and records nothing")
