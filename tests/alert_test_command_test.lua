-- /gl test (owner, 29/11): every alert as it shows in play, with its own sound, and nothing recorded
-- (no player in the journal, no bounty, no guild message).
local mock, _, sounds = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
-- Where each piece is laid, to check that none leaves the frame.
local methods = getmetatable(UIParent).__index
local nativePoint = methods.SetPoint
function methods:SetPoint(...) nativePoint(self, ...) self.anchor = { ... } end
SOUNDKIT.LOOT_WINDOW_COIN_SOUND, SOUNDKIT.MAP_PING = 3, 4
SOUNDKIT.UI_RAID_BOSS_WHISPER_WARNING, SOUNDKIT.RAID_BOSS_EMOTE_WARNING = 7, 8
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
    { "ami", false, "Ami à proximité", 2 }, { "prime", false, "Cible de prime à proximité · Ennemi", 3 },
    { "tueur", true, "Tueur de guilde", 5 }, { "reperage", false, "Repéré par la guilde · Ennemi", 1 },
    { "aide", false, "Appel à l’aide de Thalya", 1 }, { "signal", false, "Signal indirect · Ennemi", 4 },
    { "revanche", true, "Revanche · Ennemi", 6 }, { "compte", true, "Compte réglé · Ennemi", 6 }, { "groupe", true, "Bon groupe", nil },
    { "gagnee", true, "Prime remportée", 3 }, { "paiement", true, "Paiement envoyé", 3 }, { "regler", true, "Prime à régler", 3 },
    { "cible", true, "Vous prend pour cible", 7 }, { "sort", true, "Vous cible et lance un sort", 8 },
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
-- ChatGPT's kit v4 (29/11): one 560 x 120 banner; the frame by the player's relation (or the
-- guild's missive, or the plain one for gold), the relation's badge, the faction's shield, the
-- event's seal, the bounty's or the message's ornament, the amount on its strip, two buttons.
local mine = UnitFactionGroup("player") == "Horde" and "Horde" or "Alliance"
local other = mine == "Horde" and "Alliance" or "Horde"
local ART = "Interface\\AddOns\\GrudgeLedger\\Media\\Alerte\\"
local function showing() return GrudgeLedgerNearbyAlert:IsShown() and GrudgeLedgerNearbyAlert or GrudgeLedgerAlertPreview end
local function on(region, file) return region:IsShown() and region.texture == ART .. file end
local looks = {
    -- kind = { frame, badge, faction, seal, ornament, strip, errand }
    -- The relation's badge is the name plates' sign (owner, 29/11); a guild killer wears the enemy's
    -- frame even unknown to you.
    ennemi = { "Ennemi", "RelationEnemy", other }, mefiance = { "Mefiance", "RelationWarning", other },
    ami = { "Ami", "RelationFriend", mine },
    prime = { "Ennemi", "RelationEnemy", other, "SceauPrime", "OrnementPrime", "Prime active : 50 po   Vos morts : 3", "Contrat" },
    tueur = { "Ennemi", "RelationNeutral", other, "SceauTueur", nil, nil, "Rechercher" },
    reperage = { "Missive", "RelationEnemy", other, nil, "OrnementMissive" },
    aide = { "Missive", "RelationEnemy", other, "BadgeEnnemi", "OrnementMissive" },
    signal = { "Missive", "RelationEnemy", other, nil, "OrnementMissive" },
    revanche = { "Ennemi", "RelationEnemy", other, "SceauRevanche" },
    compte = { "Ennemi", "RelationEnemy", other, "SceauCompteRegle" },
    groupe = { "Neutre", "RelationNeutral", mine, "SceauBonGroupe", nil, nil, "Ajouter en ami" },
    gagnee = { "Neutre", nil, nil, nil, "OrnementPrime", "50 po", "Contrat" },
    paiement = { "Neutre", nil, nil, nil, "OrnementPrime", "75 po", "À recevoir" },
    regler = { "Neutre", nil, nil, nil, "OrnementPrime", "50 po", "À régler" },
    -- Whoever they are to you, the enemy's frame and the call for help (0.66.0).
    cible = { "Ennemi", "RelationNeutral", other, "BadgeEnnemi", nil, nil, "Appel à l’aide" },
    sort = { "Ennemi", "RelationNeutral", other, "BadgeEnnemi", nil, nil, "Appel à l’aide" },
}
for kind, look in pairs(looks) do
    SlashCmdList.GRUDGELEDGER("test " .. kind)
    local f = showing()
    local why = kind .. ": " .. tostring(f.art.texture) .. " " .. tostring(f.badge.texture) .. " " .. tostring(f.seal.texture)
    assert(f:GetWidth() == 560 and f:GetHeight() == 120 and on(f.art, "Cadre" .. look[1]), why)
    assert(f.portraitMask == nil or f.portraitMask.texture == ART .. "Masque" .. look[1], why)
    assert(look[2] and f.badge:IsShown() and f.badge.texture == "Interface\\AddOns\\GrudgeLedger\\Media\\" .. look[2]
        or not look[2] and not f.badge:IsShown(), why)
    assert(look[3] and on(f.insignia, "Insigne" .. look[3]) or not look[3] and not f.insignia:IsShown(), why)
    assert(look[4] and on(f.seal, look[4]) or not look[4] and not f.seal:IsShown(), why)
    assert(look[5] and on(f.ornament, look[5]) or not look[5] and not f.ornament:IsShown(), why)
    assert(look[6] and f.strip:IsShown() and f.summary:GetText() == look[6] or not look[6] and not f.strip:IsShown(),
        why .. " " .. tostring(f.summary:GetText()))
    assert(look[7] and f.action:IsShown() and f.action:GetText() == look[7] or not look[7] and not f.action:IsShown(), why)
    -- The sheet for a player, never for gold; the cross on every alert.
    assert(f.sheet:IsShown() == (look[2] ~= nil) and f.close:IsShown(), why)
    -- No alert spills out of the frame.
    for _, region in ipairs({ f.badge, f.insignia, f.seal, f.ornament, f.portrait, f.title, f.name, f.guild, f.context, f.summary }) do
        local x, y = region.anchor[2], -region.anchor[3]
        assert(x >= 0 and y >= 0 and x + region.width <= 560 and y + region.height <= 120, why)
    end
end
-- The note stays (it is no longer hidden by the figures): the guild, the note, then your deaths.
SlashCmdList.GRUDGELEDGER("test ennemi")
local alertFrame = GrudgeLedgerAlertPreview
assert(alertFrame.guild:GetText() == "<Les Crocs du Couchant>" and alertFrame.name:GetText() == "Bastian Griseforge")
assert(alertFrame.context:IsShown() and alertFrame.context:GetText():find("pêchais", 1, true), alertFrame.context:GetText())
assert(alertFrame.summary:GetText() == "Vos morts : 3")
-- A bounty (always on the other side): the bounty's note, the amount and your deaths on the strip.
SlashCmdList.GRUDGELEDGER("test prime")
assert(GrudgeLedgerAlertPreview.context:GetText():find("cimetière", 1, true) and GrudgeLedgerAlertPreview.personRelation == "enemy")
-- Gold: its emblem in the medallion, no portrait to target.
SlashCmdList.GRUDGELEDGER("test regler")
assert(GrudgeLedgerNearbyAlert.portrait.texture == ART .. "EmblemeARegler" and not GrudgeLedgerAlertTarget)
-- A banner about gold from the bounties, and the settings' preview: the plain frame, dressed.
GrudgeLedgerNearbyAlert:Hide()
GL.ShowStoryBanner("bounty:received", "friend", "Paiement envoyé", "Primes", "Une note.", nil, nil, "wanted", nil, nil, { amount = 20000 })
assert(GrudgeLedgerNearbyAlert:IsShown() and GrudgeLedgerNearbyAlert.look == "Neutre" and GrudgeLedgerNearbyAlert.summary:GetText() == "2 po")
GrudgeLedgerNearbyAlert:Hide()
GrudgeLedgerAlertPreview:Hide()
assert(GL.Display.PreviewAlert("enemy") and GrudgeLedgerAlertPreview.look == "Ennemi" and GrudgeLedgerAlertPreview.art:IsShown())
assert(GrudgeLedgerAlertPreview.fullNote:find("Exemple", 1, true))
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
assert(GrudgeLedgerNearbyAlert:IsShown() and GrudgeLedgerNearbyAlert.title:GetText() == "Vous cible et lance un sort")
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
