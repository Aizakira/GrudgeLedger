-- Exercise the real Core/UI together; synthetic records only, no live game input.
local mock = assert(loadfile(TEST_WORK .. "/tests/wow_mock.lua"))()
local now = os.time({ year = 2026, month = 11, day = 12, hour = 12 })
GetServerTime = function() return now end
date = os.date
assert(loadfile(TEST_ROOT .. "/Core.lua"))("GrudgeLedger")
assert(loadfile(TEST_ROOT .. "/UITheme.lua"))()
assert(loadfile(TEST_ROOT .. "/UI.lua"))()
assert(loadfile(TEST_ROOT .. "/Social.lua"))()
local GL = GrudgeLedger
GL.InitDB()
-- These assertions were written with the weights of before 0.42.0; they are pinned here.
GL.SetSetting("grudgeAggression", 5) GL.SetSetting("grudgeDeath", 5) GL.SetSetting("grudgeVictory", 1)
local selfGUID = mock.units.player.guid
local function click(control)
    assert(control.enabled ~= false, "cannot click a disabled control")
    control.scripts.OnClick(control, "LeftButton")
end
local function person(name, faction)
    local id = GL.IdentityFromName(name, "Example", "Player-1-" .. name)
    id.faction, id.guild = faction or "Horde", "Golden Library"
    return id
end
local a, b = person("Alpha"), person("Beta", "Alliance")
local ra = GL.RecordPvP(a, "death", "confirmed", "fixture", "own-death")
GL.RecordPvP(a, "kill", "confirmed", "fixture", "own-kill")
GL.RecordPvP(a, "death", "confirmed", "corrected fixture", "voided")
GL.VoidPvP(ra, ra.history[#ra.history])
GL.SetReaction(b, "friend") GL.RecordSeen(b, true)
GL.AddNote(b, "Excellent dungeon companion")
local rb, note = GL.Get(b), GL.Get(b).notes[1]
mock.units.player.guid = "Player-1-alt"
mock.units.player.name = "Autre"
GL.RecordPvP(a, "kill", "confirmed", "fixture", "alt-kill")
mock.units.player.guid, mock.units.player.name = selfGUID, "Testeur"
GL.RecordPvP(a, "death", "confirmed", "legacy", "legacy-death")
local legacy = ra.history[#ra.history]
legacy.actorGUID, legacy.actorName = nil, nil
GL.InitDB()

-- The detailed tables are a page of the Relations book (23/11); without Relations.lua, of a narrow
-- book of their own. Their figures are the key figures of the left column.
GL.ShowJournal("summary")
local f = GrudgeLedgerJournal
local function tally(caption)
    for _, line in ipairs(GL.HonorTally()) do if line[1] == caption then return line[2] end end
end
local function period(key, year)
    for _ = 1, 12 do
        if f.period == key and (not year or f.year == year) then return end
        click(f.periodButton)
    end
    error("period not reached: " .. key)
end
assert(f.views.summary:IsShown() and not f.views.history:IsShown())
assert(tally("Morts") == 1 and tally("Victoires") == 1)
assert(tally("Sans auteur connu") == 1)
assert(f.table:IsShown() and f.breakdownRows[1].item.record == ra and not f.breakdownRows[2]:IsShown())
assert(f.breakdownRows[1].kills:GetText() == "1" and f.breakdownRows[1].deaths:GetText() == "1")
assert(f.breakdownRows[1].face.raceIcon:IsShown() and f.breakdownRows[1].name:GetText() == ra.fullName)
click(f.chips.race)
assert(f.breakdownRows[1].kills:GetText() == "1" and f.breakdownRows[1].deaths:GetText() == "1",
    "breakdown must agree with the scoped summary and keep probable facts distinct")
assert(f.lead:GetText():find("1 rapport annulé", 1, true))
local zoneReads = 0
GL.ZoneTimes = function()
    zoneReads = zoneReads + 1
    return { ["Hurlevent"] = 3600 }, true
end
click(f.chips.zone)
assert(f.dimension == "zone" and f.table:IsShown() and f.breakdownRows[1].name:GetText() ~= "")
assert(f.lead:GetText():find("1 rapport annulé", 1, true) and f.lead:GetText():find("archives de présence partielles", 1, true))
assert(f.zoneTracking:IsShown() and f.columnTime:IsShown())
local area = f.breakdownRows[1].name:GetText()
local beforeZoom = zoneReads
click(f.breakdownRows[1])
assert(f.zoneKey == area and f.zoneBack:IsShown() and f.columnName:GetText() == area)
assert(zoneReads == beforeZoom, "the subzone view does not read or show zone-wide presence")
click(f.zoneBack)
GL.ZoneTimes = nil
assert(not f.zoneKey and not f.zoneBack:IsShown())
click(f.chips.class)
assert(f.dimension == "class" and f.breakdownRows[1]:IsShown())
assert(not f.search:IsVisible() and not f.kindButton:IsVisible(), "history controls must not imply they affect the summary")
click(f.scopeButton)
assert(f.scope == "all" and tally("Victoires") == 2 and tally("Morts") == 2)
click(f.scopeButton)
assert(f.scope == "legacy" and tally("Morts") == 1)
click(f.scopeButton)
f.year = nil GL.ShowJournal("summary")
assert(not f.periodButton:GetText():find("nil", 1, true))
period("year") assert(f.periodButton:GetText():find("2026", 1, true))
period("week") period("all")
click(f.tabs.year)
assert(f.views.year:IsShown() and f.annual.metrics.deaths:GetText() == "1" and f.annual.metrics.kills:GetText() == "1")
assert(f.annual.recaps.mostDeaths.record == ra)
click(f.periodButton)
assert(f.period == "year", "Mon année only turns through the years")
f.year = 2026 GL.ShowJournal("year")
click(f.copyAnnual)
assert(f.cardCopy.children[2].highlighted == f.annualText)
assert(f.cardCopy:IsShown() and f.annualText:find("1 mort", 1, true) and not f.annualText:find("Alpha", 1, true)
    and not f.annualText:find("Golden Library", 1, true) and not f.annualText:find("dungeon", 1, true))
f.year = 2025 GL.ShowJournal("year")
assert(not f.cardCopy:IsShown(), "a previous selection must not remain available as the new year's copy")
assert(f.annual.metrics.deaths:GetText() == "0" and f.annual.coverage:GetText():find("Aucun fait PvP", 1, true) and not f.annual.recaps.mostDeaths.record)
f.year = 2026 GL.ShowJournal("year")
click(f.annual.events)
assert(f.mode == "history" and f.period == "year" and f.kind == "pvp" and f.scope == "character")
click(f.reset)
period("all")
click(f.tabs.story)
assert(f.views.story:IsShown() and not f.views.summary:IsShown() and not f.views.history:IsShown())
assert(f.storyPages.fullText:find("remporté 1 victoire", 1, true), "story must use the selected character, not account totals")
click(f.scopeButton)
assert(f.storyPages.fullText:find("remporté 2 victoires et subi 2 morts", 1, true))
f.storyPages.page = 99
period("week")
assert(f.storyPages.page <= #f.storyPages.pages, "the story stays on an existing page")
click(f.scopeButton) click(f.scopeButton) period("all")

click(f.tabs.history)
assert(f.search:IsVisible() and f.kindButton.enabled and not f.views.summary:IsShown())
local before = f.count:GetText()
f.search:SetText("dungeon")
assert(f.count:GetText() == before, "large history is not searched on every keystroke")
f.search.scripts.OnEnterPressed(f.search)
assert(f.rows[1].item.record == rb and f.rows[1].item.event.kind == "note" and not f.rows[2]:IsShown())
assert(f.reset:IsShown(), "a search shows the clear button")
f.search:SetText("") f.search.scripts.OnEnterPressed(f.search)
click(f.kindButton)
assert(f.kind == "pvp" and f.kindButton:GetText():find(" · ", 1, true))
local corrected
for _, row in ipairs(f.rows) do
    if row.item and row.item.event.voided then corrected = row end
end
assert(corrected and corrected.action:GetText():find("exclu des compteurs", 1, true), "corrections remain readable in the chronicle")
click(corrected.details)
assert(GrudgeLedgerCorrections.event == corrected.item.event and not GrudgeLedgerCorrections.confirm:IsEnabled())
click(GrudgeLedgerCorrections.keep)
click(f.scopeButton)
local alt
for _, row in ipairs(f.rows) do
    if row.item and row.item.event.actorGUID == "Player-1-alt" then alt = row end
end
assert(alt and alt.action:GetText():find("Autre Exemple", 1, true), "account history identifies the actor")
click(f.rows[1])
assert(not GrudgeLedgerJournalBook:IsShown() and GrudgeLedgerWindow:IsShown())

-- Every chronicle page remains bounded, including the final partial page.
for i = 1, 10 do now = now + 1 GL.AddNote(b, "Page note " .. i) end
GL.ShowJournal("history")
while f.kind ~= "all" do click(f.kindButton) end
assert(f.next.enabled)
local first = f.rows[1].item.event
click(f.next) assert(f.previous.enabled and f.rows[1].item.event ~= first)
while f.next.enabled do click(f.next) end
assert(f.rows[1].item and not f.next.enabled)
f.search:SetText("nothing matches this") f.search.scripts.OnEnterPressed(f.search)
assert(not f.rows[1]:IsShown() and not f.previous.enabled and not f.next.enabled)

-- Rich search composes with notes-only, and display/sort choices persist.
GL.ShowLedger(b.key)
local ledger = GrudgeLedgerWindow
GL.SetSetting("guideSeen", false)
GL.ShowLedger()
assert(GrudgeLedgerGuide:IsShown() and GL.Settings().guideSeen, "first opening offers the guide once")
GrudgeLedgerGuide:Hide()
GL.ShowLedger()
assert(not GrudgeLedgerGuide:IsShown(), "later openings do not interrupt the journal")
GL.ShowLedger(ra.key)
-- The Face-à-face page left the Journal in 0.38.0 (the sheet replaced it); the same reckoning
-- still feeds the "Mes face-à-face" filter of the detailed history.
local face = GL.ContactMatchup(ra)
assert(face.kills == 1 and face.deaths == 1,
    "face-to-face separates probable results and excludes other characters, unknown authors and corrections")
assert(ledger.detailTabs.matchup == nil and ledger.detailTabs.dossier == nil and ledger.matchupHistory == nil)
click(ledger.detailTabs.history)
click(ledger.historyPage.options.matchup)
assert(ledger.historyPage.kind == "matchup" and ledger.historyPage.total:GetText() == "1–2 sur 2")
assert(ledger.historyPage.rows[1].event.eventId == "own-kill" and ledger.historyPage.rows[2].event.eventId == "own-death")
GL.ShowLedger(rb.key)
assert(GL.ContactMatchup(rb).deaths == 0 and #GL.ContactMatchup(rb).recent == 0)
local _, probableLoss = GL.RecordPvP(b, "death", "confirmed", "fixture", "uncertain")
assert(GL.ContactMatchup(rb).deaths == 1 and #GL.ContactMatchup(rb).recent == 1)
local upgrade = {}
for field, value in pairs(probableLoss) do upgrade[field] = value end
upgrade.confidence = "confirmed"
table.insert(rb.history, upgrade)
local upgraded = GL.ContactMatchup(rb, true)
assert(upgraded.deaths == 1 and #upgraded.indices == 1)
assert(rb.history[upgraded.indices[1]] == probableLoss)
table.remove(rb.history)
GL.ShowLedger(ra.key)
do
    local opponent = person("Rematch")
    local start = now
    local contact = GL.RecordPvP(opponent, "death", "confirmed", nil, "first")
    now = start + 180
    GL.RecordPvP(opponent, "death", "confirmed", nil, "second")
    now = start + 600
    GL.RecordPvP(opponent, "kill", "confirmed", nil, "revenge")
    now = start + 601
    GL.RecordPvP(opponent, "kill", "confirmed", nil, "another")
    local last = contact.history[#contact.history]
    table.insert(contact.history, 1, last) -- duplicate upon legacy identity merge
    local balance = GL.AutomaticBalance(contact)
    local m = GL.ContactMatchup(contact)
    assert(m.kills == 2 and m.deaths == 2 and m.run == 2 and m.lastKind == "kill")
    assert(m.recent[1] == last and #m.recent == 4 and m.closeDeaths.eventId == "second" and m.comeback.eventId == "revenge")
    assert(GL.AutomaticBalance(contact) == balance and balance == -8)
    assert(GL.VoidPvP(contact, last))
    assert(GL.ContactMatchup(contact).run == 1, "correcting an event takes effect on the next read")
end
click(ledger.detailTabs.summary)
assert(ledger.balancePanel:IsShown() and ledger.metrics.kills.caption:GetText() == "Vous l’avez tué")
assert(ledger.reactions.neutral.active and not ledger.reactions[GL.Relation(ra)].active
    and ledger.reactions[GL.Relation(ra)].outline[1]:IsShown(),
    "automatic PvP danger lights Automatique and outlines the real dangerous relation")
click(ledger.reactions.friend)
assert(GL.RelationSource(ra) == "manual" and ledger.reactions.friend.active and not ledger.reactions.neutral.active)
click(ledger.reactions.neutral)
assert(GL.RelationSource(ra) == "pvp" and ledger.reactions.neutral.active and ledger.reactions[GL.Relation(ra)].outline[1]:IsShown(),
    "Automatic removes a manual override and restores the outstanding PvP debt")
local historicalNeutral = GL.Remember(person("HistoricalNeutral"))
historicalNeutral.reaction, historicalNeutral.reactionSource = "neutral", "manual"
historicalNeutral.reputation, historicalNeutral.pvp.deaths = -10, 1
GL.ShowLedger(historicalNeutral.key)
assert(GL.Relation(historicalNeutral) == "neutral" and ledger.reactions.neutral.active,
    "an existing explicit neutral override stays visible and is not rewritten by viewing")
GL.ShowLedger(b.key)
ledger.search:SetText("Golden dungeon")
ledger.search.scripts.OnEnterPressed(ledger.search)
assert(ledger.rows[1].key == b.key and not ledger.rows[2]:IsShown())
click(ledger.notesOnly)
assert(ledger.rows[1].key == b.key)
GL.SetSetting("listDetail", "identity")
click(ledger.detail)
assert(GL.Settings().listDetail == "guild" and ledger.rows[1].identity:GetText() == "Golden Library")
click(ledger.sort) assert(GL.Settings().listSort == "name")
click(ledger.factions.Horde)
assert(not ledger.rows[1]:IsShown())
click(ledger.reset)
assert(ledger.search:GetText() == "" and ledger.query == "" and ledger.filters.all.active and ledger.factions.all.active)
assert(not ledger.notesOnly.active and GL.Settings().listSort == "name" and GL.Settings().listDetail == "guild",
    "reset clears search filters without discarding display preferences")
GL.SetSetting("listSort", "reputation")
now = now + 1 GL.RecordPvP(a, "death", "confirmed", "witness", "chronology-test")
assert(ledger.rows[1].key == a.key and ledger.sort:GetText() == "Tri : Dernière interaction" and not ledger.sort:IsEnabled())
ledger.search:SetText("Golden")
assert(ledger.rows[1].key == a.key and not ledger.sort:IsEnabled(), "typing alone preserves chronology")
click(ledger.searchButton)
assert(ledger.sort:IsEnabled() and ledger.sort:GetText() == "Tri : Réputation" and ledger.rows[1].key ~= a.key)
ledger.search:SetText(" ")
assert(ledger.query == "" and ledger.rows[1].key == a.key and not ledger.sort:IsEnabled(), "clearing text immediately restores chronology")
now = now + 601 GL.RecordSeen(b, true)
assert(ledger.rows[1].key == b.key, "new direct visit reorders an already open journal")
now = now + 1
local visible = UnitIsVisible
UnitIsVisible = function(unit) return unit == "target" end
click(ledger.addTarget)
local added = GL.Get(GL.Identity("target"))
assert(added and ledger.rows[1].key == added.key, "adding a visible target starts its first encounter")
UnitIsVisible = visible
for i = 1, 12 do GL.SetReaction(person("AAAA" .. i), "enemy") end
GL.ShowLedger(b.key)
local found
for _, row in ipairs(ledger.rows) do if row:IsShown() and row.key == b.key then found = true end end
assert(found, "opening a specific record jumps to its actual page")
click(ledger.settingsButton)
for _, category in ipairs({ "appearance", "alerts", "relations", "shortcuts", "data" }) do
    GrudgeLedgerSettings:SelectCategory(category)
    for key, panel in pairs(GrudgeLedgerSettings.pages) do assert(panel:IsShown() == (key == category)) end
end
GrudgeLedgerSettings:SelectCategory("alerts")
assert(not GL.Settings().partyWarnings and not GrudgeLedgerSettings.checks.partyWarnings:GetChecked())
GrudgeLedgerSettings.checks.partyWarnings:SetChecked(true)
click(GrudgeLedgerSettings.checks.partyWarnings)
assert(GL.Settings().partyWarnings)

-- Editing keeps the original object and count; drafts cannot cross identities.
local count = #rb.notes
GL.EditNote(rb, note)
local n = GrudgeLedgerNote
assert(n.parent == ledger and ledger.detailTab == "notes" and n.rows[1].note == note,
    "opening an existing note jumps to its page in the selected player's book")
click(n.previous)
local picked = n.rows[1].note
click(n.rows[1]) n.edit:SetText("Temporary revision")
assert(n.draft:GetText():find("non enregistré",1,true))
click(n.rows[2]) click(n.rows[1])
assert(n.edit:GetText() == "Temporary revision" and n.selectedNote == picked, "switching dated notes preserves their individual drafts")
click(n.cancel)
assert(n.edit:GetText() == picked.text and n.draft:GetText() == "", "Cancel discards just this edit")
GL.EditNote(rb,note)
n.edit:SetText("Updated dungeon memory") click(n.save)
assert(#rb.notes == count and rb.notes[1] == note and note.text == "Updated dungeon memory")
GL.EditNote(rb, note) n.edit:SetText("Unfinished edit") n:Hide()
GL.EditNote(rb, note) assert(n.edit:GetText() == "Unfinished edit")
click(n.new) n.edit:SetText("New draft") n:Hide()
GL.EditNote(ra) assert(n.edit:GetText() == "")
GL.EditNote(rb) assert(n.edit:GetText() == "New draft")
GL.EditNote(rb, note)
click(n.remove) assert(#rb.notes == count, "deletion requires confirmation")
n.edit:SetText("Changing text cancels deletion")
click(n.remove) assert(#rb.notes == count)
click(n.remove) assert(#rb.notes == count - 1 and n.selectedNote == nil)
GL.EditNote(rb, rb.notes[1])
local stale = n.selectedNote
assert(GL.DeleteNote(rb, stale))
n.edit:SetText("Stale update") click(n.save)
assert(n:IsShown() and n.error:GetText() ~= "" and #rb.notes == count - 2,
    "an outdated editor cannot overwrite a different note")
click(n.new) n.edit:SetText("  ") click(n.save)
assert(n:IsShown() and n.error:GetText() ~= "", "empty notes are rejected without closing the draft")
local formatDate = date
date = function(format, at) return format == "%Y" and "?" or formatDate(format, at) end
f.year = nil
GL.ShowJournal("year")
assert(f.annual.period:GetText() == "Année inconnue")
date = formatDate
do
    IsInInstance = function() return false, "none" end
    local opponent = person("Opening")
    local other = person("OpeningOther")
    local function win(target, opener, grudge, id)
        local opening = assert(GL.RecordOpening(target, opener, grudge, id))
        local _, kill = GL.RecordPvP(target, "kill", "confirmed", nil, id .. "-kill", opening)
        assert(kill)
        return kill
    end
    win(opponent, "player", false, "no-grudge")
    win(opponent, "player", true, "grudge")
    win(other, "opponent", false, "response")
    GL.RecordAggression(other, "confirmed", nil, "other-hit")
    GL.RecordPvP(opponent, "death", "confirmed", nil, "prior-death")
    now = now + 1
    local revenge = win(opponent, "player", true, "revenge")
    GL.ShowJournal("summary")
    f.scope = "character"
    period("all") click(f.chips.initiative)
    local fields = f.initiative.values
    assert(f.initiative:IsShown() and not f.table:IsShown() and not f.next:IsShown())
    assert(fields.initiatedKillsNoGrudge:GetText() == "1" and fields.initiatedKillsGrudge:GetText() == "1")
    assert(fields.responseKills:GetText() == "1" and fields.revengeKills:GetText() == "1")
    assert(tonumber(fields.unknownOpeningKills:GetText()) > 0 and tonumber(fields.victims:GetText()) >= 2)
    local ratio = tonumber((fields.ratio:GetText():gsub(",", ".")))
    assert(math.abs(ratio - tonumber(fields.victims:GetText()) / tonumber(fields.attackers:GetText())) < 0.006)
    assert(fields.initiated:GetText() == "3 · 75 %" and fields.responded:GetText() == "1 · 25 %")
    click(f.scopeButton) click(f.scopeButton)
    assert(f.scope == "legacy" and fields.revengeKills:GetText() == "0" and fields.initiated:GetText() == "0")
    click(f.scopeButton)
    assert(fields.revengeKills:GetText() == "1")
    period("year")
    f.year = 2025 GL.ShowJournal("summary")
    assert(fields.ratio:GetText() == "—" and fields.initiated:GetText() == "0" and fields.revengeKills:GetText() == "0")
    GL.ShowLedger(opponent.key)
    click(ledger.detailTabs.history) click(ledger.historyPage.options.pvp)
    local row = ledger.historyPage.rows[1]
    assert(row.event == revenge)
    click(row.details)
    assert(GrudgeLedgerCorrections.scroll.fullText:find("Revanche", 1, true))
    local report = GrudgeLedgerCorrections
    assert(report.proof:GetText():find("Aucun relevé de dégâts", 1, true))
    click(report.keep)
    revenge.report = {live = {
        {kind="SPELL_DAMAGE", at=10, src=revenge.actorGUID, dst=opponent.guid, spell="Éclair", amount=81},
        {kind="SWING_DAMAGE", at=11, src=opponent.guid, dst=revenge.actorGUID, amount=32},
        {kind="SWING_DAMAGE", at=12, src="Creature-1-wolf", from="Loup gris", dst=revenge.actorGUID, amount=12},
    }, recap={{kind="SWING_DAMAGE", at=12, src=opponent.guid, dst=revenge.actorGUID, amount=32}}}
    click(row.details)
    local function shows(s) return report.scroll.fullText:find(s, 1, true) end
    -- Three sub-tabs: the summary first, then builds and the blow-by-blow evidence.
    assert(report.views.summary:IsShown() and shows("Infligés à l’adversaire  81") and shows("Reçus de l’adversaire  32")
        and shows("Reçus d’autres sources  12") and not report.all:IsShown())
    click(report.views.proof)
    assert(shows("+2 s   Loup gris") and shows("Éclair") and report.otherSource:IsShown())
    click(report.pair)
    assert(not shows("Loup gris") and shows("Éclair"))
    click(report.otherSource)
    assert(report.otherSource:GetText() == "Voir les actions observées" and not shows("Éclair"))
    click(report.views.summary)
    assert(shows("Reçus de l’adversaire  32") and shows("Infligés à l’adversaire  —"))
    click(report.views.proof)
    click(report.otherSource) click(report.all)
    assert(shows("Loup gris"))
end
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS journal UI: scoped evidence, legacy/alt labels, bounded submitted search, correction audit, paging, configurable index, opt-in warning, stable note editing/deletion/drafts")
