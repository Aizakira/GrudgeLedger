-- Exercise the published UI entry points with real engine records and native-frame fixtures.
local mock=assert(loadfile(TEST_WORK.."/tests/wow_mock.lua"))()
local now=1800000000
GetServerTime=function() return now end
GetNormalizedRealmName=function() return "Realm" end
mock.units.player.guild="Test Guild"
for _,name in ipairs({"Core","Art","UITheme","UI","Transport","Bounties","DossierEquipment","DossierPanels","PlayerDossier","BountyUI"}) do
    assert(loadfile(TEST_ROOT.."/"..name..".lua"))("GrudgeLedger")
end
local GL=GrudgeLedger
GL.InitDB()
local function click(b)
    assert(b:IsVisible() and b:IsEnabled(),"unavailable button: "..b:GetText())
    b:GetScript("OnClick")(b,"LeftButton")
end
local function add(n)
    local p=GL.IdentityFromName(n,"Example","Player-42-"..n)
    p.level,p.race,p.class=53,"Tauren","DRUID"
    GL.Remember(p)
    return p
end
local a,b=add("Alpha"),add("Beta")
local ally=add("GuildAlly")
GL.Get(ally).faction="Alliance"
assert(not GL.ContactBountyMode(GL.Get(ally)))
assert(GL.ContactBountyMode(GL.Get(a))=="create")

assert(GL.Bounties.Post(b.guid,b.fullName,10000))
local f
-- Primes uses the same icon slot as Relations, including the creation entry.
do
    -- ponytail: capture construction calls; this fixture's GetPoint is a placeholder and SetTexture keeps no value.
    local regions = getmetatable(UIParent).__index
    local setPoint, setTexture = regions.SetPoint, regions.SetTexture
    function regions:SetPoint(...)
        setPoint(self, ...)
        self.sidebarAt = { ... }
    end
    function regions:SetTexture(value)
        setTexture(self, value)
        self.sidebarTexture = value
    end
    f = GL.OpenBounties()
    regions.SetPoint, regions.SetTexture = setPoint, setTexture
    for _, entry in ipairs({ { f.activeTab, "a-chasser" }, { f.historyTab, "historique" }, { f.new, "nouvelle-prime" } }) do
        local tab, name = entry[1], entry[2]
        assert(tab.icon and tab.icon.sidebarTexture == "Interface\\AddOns\\GrudgeLedger\\Media\\RelationsCarte\\" .. name, name)
        assert(tab.icon:GetWidth() == 18 and tab.icon:GetHeight() == 18, name .. ": icon size")
        local iconAt, captionAt = tab.icon.sidebarAt, tab.caption.sidebarAt
        assert(iconAt[1] == "LEFT" and iconAt[2] == 8 and iconAt[3] == 0, name .. ": icon anchor")
        assert(tab.caption.fitInset == 48 and tab.caption:GetWidth() == tab:GetWidth() - 48, name .. ": caption room")
        assert(captionAt[1] == "CENTER" and captionAt[2] == 10 and captionAt[3] == 0, name .. ": caption anchor")
    end
end
-- The narrow book (0.56.0): the lists and the key figures on the left, the list on the page, the
-- Journal's three controls above it. A click on a line opens the contract.
-- The bounties to hunt are contracts (owner's kit, 28/11): three a page, the richest in the middle.
-- The board (owner’s kit, 28/11 evening): the richest tall on the left, two wide on the right.
assert(f.list:IsShown() and not f.detail:IsShown() and f.count==1 and f.cards[1]:IsShown() and f.cards[1].amount:GetText()=="Prime · 1 po")
assert(not f.rows[1]:IsShown() and not f.cards[2]:IsShown() and f.cards[1].kicker:GetText()=="RECHERCHÉ" and f.board:IsShown())
assert(f.cards[1].ribbon:IsShown() and not f.cards[1].open and f.cards[1].pins[1]:IsShown() and not f.viewCycle.paper)
assert(f.tally[1].label:GetText()=="Primes ouvertes" and f.tally[1].value:GetText()=="1" and f.tally[2].value:GetText()=="1 po")
-- Long translations must fit the key figures' existing label column.
do
    local label = f.tally[1].label
    local previous = label:GetText()
    function label:GetStringWidth() return #self:GetText() * self.font[2] * 0.6 end
    label:SetText("Recompensas abiertas")
    assert(label:GetStringWidth() <= label:GetWidth() - 2, "the Spanish bounty label fits its column")
    label:SetText(previous)
    label.GetStringWidth = nil
    local value = f.tally[3].value
    previous = value:GetText()
    function value:GetStringWidth() return #self:GetText() * self.font[2] * 0.5 end
    value:SetText("13 po 1 pa 1 pc")
    assert(value:GetStringWidth() <= value:GetWidth() - 2, "fractional currency fits the key figures' value column")
    value:SetText(previous)
    value.GetStringWidth = nil
end
assert(f.viewCycle:GetText()=="En cours · 1" and f.openFilters:GetText()=="Filtres" and f.heading:GetText()=="Primes de la guilde")
assert(f.cards[1].lines[1]:GetText()=="0/1 victoires" and f.cards[1].lines[2]:GetText()=="Groupe · parts égales", f.cards[1].lines[2]:GetText())
assert(f.cards[1].lines[3]:GetText():find("Échéance",1,true) and f.cards[1].lines[4]:GetText()=="Sans souvenir demandé")
local function filter(group,i)
    if not f.filters:IsShown() then click(f.archiveFilters:IsShown() and f.archiveFilters or f.openFilters) end
    click(f.filterGroups[group].choices[i])
end
local function view(key)
    -- In the history the payment's views are in "Filtres": the tabs by closure took the list button's place.
    if f.tab=="history" then
        for i,entry in ipairs(f.filterPayments.entries) do
            if entry[1]==key then filter(4,i) end
        end
        assert(f.filterKey==key and not f.viewCycle:IsShown(),key)
        return
    end
    for _=1,6 do
        if f.filterKey==key then return end
        click(f.viewCycle)
    end
    assert(f.filterKey==key,key)
end
click(f.new)
-- Without a target the page first lists the players of the book: a click chooses one.
assert(f.choosing and f.list:IsShown() and f.heading:GetText()=="Choisir la cible" and not f.viewCycle:IsShown(), tostring(f.target and f.target.guid).."|"..f.form.quota:GetText().."|"..f.form.target:GetText())
f.search:SetText("GuildAlly")
assert(f.count==0)
f.search:SetText("Alpha")
assert(f.count==1 and f.rows[1].raceIcon and not f.target)
click(f.rows[1])
assert(not GrudgeLedgerPlayerDossier and f.form:IsVisible() and not f.list:IsShown())
assert(f.target.guid==a.guid and f.form.quota:GetText()=="1" and f.form.target:GetText()=="Alpha Example")
-- A free wanted notice is the first choice: no gold, the split shown but not usable (design
-- critique, 29/11: no hole in the form). The bounty in gold shows the gold; a group hunt the split.
assert(f.draft.kind=="free" and not f.form.gold:IsShown() and f.form.equal:IsShown() and not f.form.equal:IsEnabled())
assert(f.form.publish:GetText()=="Publier l’avis" and f.form.rewardStep:GetText()=="Victoires")
click(f.form.gift)
assert(f.form.gold:IsShown() and f.form.publish:GetText()=="Publier la prime" and not f.form.equal:IsEnabled())
f.form.gold:SetText("120"); f.form.quota:SetText("3"); f.form.note:SetText("Screenshot for the guild.")
for _,pair in ipairs(f.form.options) do
    if pair.value=="party" or pair.value=="equal" or pair.value=="screenshot" then click(pair.control) end
end
assert(f.form.rules:GetText():find("équipiers de guilde visibles",1,true))
f.form.note:SetText(string.rep("é",51))
assert(f.form.budget:GetText():find("102",1,true)); click(f.form.publish)
assert(f.form:IsShown() and f.feedback:GetText():find("Raccourcissez",1,true))
f.form.note:SetText("Screenshot for the guild.")
click(f.form.publish)
local o=f.order
assert(o and o.target==a.guid and o.quota==3 and o.group=="party" and o.split=="equal" and o.souvenir=="screenshot")
-- The contract: the rules as four short lines, the price on the right.
assert(f.detail:IsShown() and not f.list:IsShown() and f.detail.price:GetText()=="120 po" and f.detail.rewardLabel:GetText()=="Récompense totale")
assert(f.detail.keys.group:GetText()=="Groupe autorisé" and f.detail.keys.split:GetText()=="Parts égales" and f.detail.keys.souvenir:GetText()=="Capture d’écran")
assert(f.detail.rules:GetText():find("même chasseur",1,true) and f.detail.rules:GetText():find("Capture",1,true))
assert(o.pot[o.owner]==1200000 and o.note=="Screenshot for the guild.")
assert(f.detail.progress:GetText():find("0/3",1,true) and not f.form:IsShown())
click(f.tools.pledge); f.editor.field:SetText("3"); click(f.editor.ok)
assert(f.order.pot[o.owner]==1230000)
click(f.tools.note); f.editor.field:SetText("New instructions"); click(f.editor.ok)
assert(f.detail.note:GetText()=="New instructions")
now=now+60; click(f.tools.renew); assert(f.order.expires>o.expires)
-- Typing a search goes back to the list.
f.search:SetText("BeTa"); assert(f.count==1 and f.order.target==b.guid and f.list:IsShown() and not f.detail:IsShown())
click(f.cards[1])
assert(f:IsShown() and f.order.target==b.guid and f.detail.dossier:IsVisible() and f.detail.price:GetText()=="1 po")
click(f.detail.face)
assert(not f:IsShown() and GrudgeLedgerPlayerDossier:IsShown())
local dossier=GrudgeLedgerPlayerDossier
dossier.onReturn()
assert(f.search:GetText()=="BeTa" and f.order.target==b.guid and f:IsShown())
for _,button in ipairs({f.detail.nameLink,f.detail.dossier}) do
    click(button); assert(dossier:IsShown() and dossier.guid==b.guid)
    dossier.onReturn()
    assert(f.search:GetText()=="BeTa" and f.order.target==b.guid)
end
assert(f.detail.owner:GetText():find("Créée par ",1,true))
click(f.detail.ownerLink); assert(dossier.guid==f.order.owner); dossier.onReturn()
click(f.tools.pin)
f.search:SetText("")
view("pinned")
assert(f.count==1 and f.order.target==b.guid and f.viewCycle:GetText()=="Épinglées · 1")
-- "Fiche" and the portrait open the sheet without opening the contract.
click(f.cards[1].face); assert(dossier:IsShown() and dossier.guid==b.guid); dossier.onReturn()
assert(not f.cards[1].sheet)
click(f.cards[1].face); assert(dossier:IsShown() and dossier.guid==b.guid); dossier.onReturn()
assert(not f.detail:IsShown())
click(f.new)
f.search:SetText("Alpha")
assert(f.count==1)
-- A target the guild already hunts is shown, marked, and cannot be chosen again (design critique, 29/11).
assert(f.rows[1].open and not f.rows[1]:IsEnabled() and f.rows[1].badgeWord:GetText()=="Prime ouverte")
assert(f.rows[1].amount:GetText():find("morts",1,true))
-- From its contract, the same target can be chosen: "Publier" waits for a valid amount, and the
-- engine still refuses a second bounty.
GL.OpenBounties(a.guid,"create"); assert(f.target.guid==a.guid)
click(f.form.gift)
assert(not f.form.publish:IsEnabled(), "no gold typed yet")
f.form.gold:SetText("1"); f.form.quota:SetText("100")
assert(not f.form.publish:IsEnabled(), "100 victories are too many")
f.form.quota:SetText("1"); assert(f.form.publish:IsEnabled()); click(f.form.publish)
assert(f.form:IsShown() and f.feedback:GetText():find("déjà",1,true))
click(f.form.cancel)
GL.OpenBounties(a.guid,"view"); click(f.tools.withdraw); click(f.editor.cancel)
assert(f.order.state=="open")
click(f.tools.withdraw); click(f.editor.ok)
assert(f.tab=="history" and f.order.target==a.guid and f.order.state=="withdrawn")
click(f.activeTab)
assert(f.order.target==b.guid and f.count==1)
mock.units.player.guild=nil
mock.Fire("PLAYER_GUILD_UPDATE"); f:GetScript("OnUpdate")(f,0.016)
assert(not f.order and f.empty:GetText():find("guilde",1,true))
click(f.historyTab); assert(f.order.target==a.guid and f.order.state=="withdrawn")
mock.units.player.guild="Test Guild"
mock.units.party1={guid="Player-77-Helper",name="Helper",surname="Example"}
GetNumGroupMembers=function() return 2 end
UnitIsVisible=function(unit) return UnitExists(unit) end
-- Typing in the search does not replay the history for the key figures (review 0.58.0).
GL.OpenBounties(b.guid,"view")
local realHistory, replays = GL.Bounties.History, 0
GL.Bounties.History = function(...) replays = replays + 1 return realHistory(...) end
f.search:SetText("B"); f.search:SetText("Be"); f.search:SetText("")
assert(replays == 0, replays)
GL.Bounties.History = realHistory
-- The contract being read is won meanwhile: back to the list, with a message, not another bounty.
-- The helper in your group is a guildmate: only guildmates share a bounty (0.58.3).
local publisher,helper=mock.units.player.guid,"Player-77-Helper"
C_ChatInfo={RegisterAddonMessagePrefix=function() end,SendAddonMessage=function() end}
C_Timer=C_Timer or {}; C_Timer.NewTicker=function() end
GetNumGuildMembers=function() return 2 end
GetGuildRosterInfo=function(i)
    return unpack({[1]=i==1 and "Testeur-Realm" or "Helper-Realm",[17]=i==1 and publisher or helper},1,17)
end
mock.Fire("GUILD_ROSTER_UPDATE")
GL.OpenBounties(b.guid,"view")
assert(f.detail:IsShown() and f.order.target==b.guid)
GL.Bounties.Kill(b.guid)
f:GetScript("OnUpdate")(f,0.016)
assert(not f.detail:IsShown() and f.list:IsShown() and f.feedback:GetText():find("a changé",1,true), f.feedback:GetText())
GL.OpenBounties(b.guid,"view")
assert(f.order.state=="fulfilled" and f.tab=="history" and f.detail.kicker:GetText():find("Prime faite",1,true))
assert(f.detail.people[2].guid=="Player-77-Helper" and f.detail.payment:GetText():find("50 pa",1,true))
local completed=f.order.id
assert(f.detail.stars:IsVisible())
click(f.detail.back)
-- The history as a register (owner, 29/11): when, who, your part, the payment on a tinted label, the gold.
assert(f.list:IsShown() and f.rows[1].badge:IsShown() and f.rows[1].badgeWord:GetText()~="" and f.rows[1].amount:GetText()=="1 po")
assert(f.rows[1].badgeWord:GetText()=="Terminée" and f.rows[1].payment:GetText()=="À envoyer", "winning is not a received payment")
assert(f.ledgerBand:IsShown() and f.rows[1].when:GetText():find("/",1,true) and not f.rows[1].sheet:IsShown() and f.rows[1].face:IsShown())
-- "Mon rôle" lives in the panel of filters, shown in the history only.
filter(3,2); assert(f.count==1 and f.archiveFilters:GetText()=="Filtres · 1" and not f.openFilters:IsShown())
filter(3,3); assert(f.count==2)
view("due"); assert(f.count==1)
assert(GL.Bounties.ConfirmPayment(f.order.id,"Player-77-Helper",5000))
f:GetScript("OnUpdate")(f,0.016)
assert(f.count==0 and not f.detail:IsShown())
view("transit"); assert(f.order.state=="sent" and f.count==1)
assert(f.rows[1].badgeWord:GetText()=="Terminée" and f.rows[1].payment:GetText()=="Courrier en transit", "sent mail is not paid yet")
click(f.rows[1]); assert(f.detail.stars:IsVisible())
click(f.detail.back)
view("paid"); assert(f.count==0)
mock.units.player.guid=helper
mock.Fire("GUILD_ROSTER_UPDATE")
GL.OpenBounties(b.guid,"view"); click(f.detail.back); filter(3,2)
click(f.rows[1])
assert(f.order.id==completed and f.detail.kicker:GetText():find("À recevoir",1,true) and f.detail.stars:IsVisible())
click(f.detail.back); filter(3,3); assert(f.count==0); filter(3,2)
GetInboxNumItems=function() return 1 end
GetInboxHeaderInfo=function() return nil,nil,"Testeur","[GL:"..completed.."/0] Beta",5000,0 end
mock.Fire("MAIL_INBOX_UPDATE"); f:GetScript("OnUpdate")(f,0.016)
assert(f.detail.kicker:GetText():find("Payée",1,true) and not f.detail.stars:IsShown() and not f.rows[1].gold:IsShown())
mock.units.player.guid=publisher
GL.OpenBounties(b.guid,"view"); click(f.detail.back); filter(3,3); view("paid")
assert(f.count==1 and f.order.id==completed and not f.detail.stars:IsShown())
assert(f.rows[1].badgeWord:GetText()=="Terminée" and f.rows[1].payment:GetText()=="Payée", "received money settles the payment")
for i=1,8 do
    local person=add("Test"..i); assert(GL.Bounties.Post(person.guid,person.fullName,0))
end
GL.OpenBounties()
-- A wanted notice reads "Avis" where a bounty shows its gold.
assert(f.count==8 and f.cards[1].amount:GetText()=="Avis sans or" and not f.cards[1].ribbon:IsShown())
assert(f.cards[3]:IsShown() and f.page:GetText()=="1–3 sur 8" and f.next:IsEnabled() and not f.prev:IsEnabled())
-- Every paper turned a little, the second and third wide, the first tall.
assert(#f.cards[1].paper.texCoord==8 and f.cards[2]:GetWidth()>f.cards[2]:GetHeight() and f.cards[1]:GetHeight()>f.cards[1]:GetWidth())
click(f.next); assert(f.offset==3 and f.next:IsEnabled())
click(f.next); assert(f.offset==6 and not f.next:IsEnabled() and f.page:GetText()=="7–8 sur 8" and not f.cards[3]:IsShown())
for _=1,2 do click(f.prev) end; assert(f.offset==0)
filter(1,2); assert(f.count==0, "the type filter keeps bounties in gold")
filter(1,3); assert(f.count==8)
click(f.filters.clear); click(f.filters.close)
-- Choosing still shows six targets, independently of the four-row history and three-card board.
click(f.new)
f.search:SetText("Test")
assert(f.choosing and f.count==8 and f.rows[6]:IsShown() and f.page:GetText()=="1–6 sur 8")
assert(not f.rows[1].paper:IsShown() and not f.rows[1].when:IsShown(), "history decorations stay off target choices")
click(f.activeTab)
-- Expiry moves an issued order to history. Repost keeps rules and the issuer's own pledge only.
local fresh=f.order
assert(fresh and fresh.state=="open"); GL.OpenBounties(a.guid,"create")
assert(f.form:IsShown() and not f.choosing and f.target.guid==a.guid)
click(f.form.gift)
f.form.gold:SetText("120"); f.form.quota:SetText("3"); f.form.note:SetText("Keep a screenshot")
for _,pair in ipairs(f.form.options) do
    if pair.value=="party" or pair.value=="equal" or pair.value=="screenshot" then click(pair.control) end
end
click(f.form.publish)
local old=f.order
local issuer=mock.units.player.guid
mock.units.player.guid="Player-77-Partner"; assert(GL.Bounties.Pledge(old.id,50000))
mock.units.player.guid=issuer
click(f.historyTab); f.search:SetText("Alpha")
assert(f.count==1 and f.order.id~=old.id)
now=old.expires+1
f:GetScript("OnUpdate")(f,1.1)
assert(f.count==2,"history must gain expired contracts while it stays open")
click(f.activeTab); f.search:SetText("Alpha"); assert(f.count==0)
click(f.historyTab); f.search:SetText("Alpha")
for _,r in ipairs(f.rows) do if r.entry and r.entry.id==old.id then click(r); break end end
assert(f.order.id==old.id and f.order.state=="expired" and f.detail.repost:IsVisible())
click(f.detail.repost); click(f.form.cancel)
assert(f.tab=="history" and f.order.id==old.id)
click(f.detail.repost)
assert(f.form:IsVisible() and f.target.guid==a.guid and f.form.gold:GetText()=="120" and f.form.quota:GetText()=="3" and f.draft.kind=="gold")
assert(f.draft.group=="party" and f.draft.split=="equal" and f.draft.souvenir=="screenshot" and f.form.note:GetText()=="Keep a screenshot")
click(f.form.publish)
assert(f.order.id~=old.id and f.order.state=="open" and f.order.pot[issuer]==1200000 and not f.order.pot["Player-77-Partner"])
assert(GL.Bounties.History()[old.id].state=="expired" and GL.Bounties.Progress(f.order)==0)
-- Four complete archive rows, then the fifth; stamps keep the engine's payment meaning and closure date.
do
    local B, expected = GL.Bounties, {}
    local nativeDate = date
    date = function(_, timestamp) return tostring(timestamp) end
    for i, amount in ipairs({100,0,10101,10000,1}) do
        local target = add("ArchiveCheck"..i)
        local id = assert(B.Post(target.guid,target.fullName,amount,{quota=1,group="party",split="winner",souvenir="none",note=""}))
        local created = now
        now = now + (i==1 and 7*86400+1 or 60)
        if i==2 then B.Kill(target.guid) elseif i>2 then assert(B.Withdraw(id)) end
        local order = assert(B.History()[id])
        local ended = i==1 and order.expires or now
        if i>2 then
            assert(order.endedAt==ended and order.endedAt~=created and order.endedAt~=order.expires,
                "History must retain the withdrawal time separately from creation and expiry")
        end
        expected[id] = { status=i==1 and "Expirée" or i==2 and "Terminée" or "Annulée", ended=tostring(ended), amount=amount }
    end
    click(f.historyTab)
    f.search:SetText("ArchiveCheck")
    assert(f.count==5 and f.page:GetText()=="1–4 sur 5" and f.rows[4]:IsShown() and not f.rows[5]:IsShown())
    local first = f.rows[1].entry.id
    local seen = {}
    for page=1,2 do
        for _, row in ipairs(f.rows) do
            if row:IsShown() then
                local id = row.entry.id
                local want = assert(expected[id])
                assert(not seen[id], "turning the history page must not repeat a contract")
                seen[id] = true
                assert(not row.paper:IsShown() and row.rule:IsShown() and row.when:GetText()==want.ended
                    and row.badgeWord:GetText()==want.status and row.badgeBack:IsShown())
                assert(not row.amount:GetText():find("|T",1,true), "currency textures must not replace the plain amount")
                if want.amount==0 then assert(row.amount:GetText()=="Sans or" and not row.coin:IsShown()) end
                if want.amount==10101 then assert(row.amount:GetText()=="1 po 1 pa 1 pc" and row.coin:IsShown()) end
            end
        end
        if page==1 then
            click(f.next)
            assert(f.offset==4 and f.page:GetText()=="5–5 sur 5" and not f.rows[2]:IsShown() and not f.next:IsEnabled())
        end
    end
    for id in pairs(expected) do assert(seen[id], "every archived contract remains reachable") end
    click(f.prev)
    assert(f.offset==0 and f.rows[1].entry.id==first and not f.prev:IsEnabled())
    -- The tabs by closure (ChatGPT's mockup, 29/11), counted within the search; the archives on the left.
    local tabs=f.closureTabs
    assert(tabs[1]:GetText()=="Tous · 5" and tabs[2]:GetText()=="Terminées · 1" and tabs[3]:GetText()=="Expirées · 1"
        and tabs[4]:GetText()=="Annulées · 3" and not f.viewCycle:IsShown() and f.footnote:IsShown())
    click(tabs[3]); assert(f.count==1 and f.rows[1].badgeWord:GetText()=="Expirée")
    click(tabs[4]); assert(f.count==3 and f.rows[1].badgeWord:GetText()=="Annulée")
    click(tabs[1]); assert(f.count==5)
    assert(f.keyHeading:GetText()=="Archives" and f.tally[1].label:GetText():find("contrats",1,true)
        and f.tally[1].mark:IsShown() and f.tally[6]:IsShown() and not f.tally[6].mark:IsShown())
    -- The tabs as in the mockup: the chosen one underlined, never filled; the date ends the role's line.
    assert(tabs[1].underline:IsShown() and not tabs[2].underline:IsShown() and not f.rows[1].when:IsShown()
        and f.rows[1].meta:GetText():find(" · ",1,true))
    click(f.rows[1]); click(f.detail.back)
    assert(f.rows[1].chevron:IsShown() and not f.rows[2].chevron:IsShown(), "the contract last opened keeps its mark")
    assert(f.rows[1].glow:IsShown() and not f.rows[2].glow:IsShown() and not f.rows[1].selected:IsShown(),
        "the kit's glow on the contract opened, no square tint")
    assert(f.keySeparator:IsShown() and f.closureTabs[1].underline:IsShown() and f.searchSkin[2]:IsShown()
        and not f.search.skinParts[1]:IsShown(), "the kit's separator, tab and field in the archives")
    click(f.activeTab)
    assert(f.keyHeading:GetText()=="Chiffres clés" and not f.tally[5]:IsShown() and not tabs[1]:IsShown())
    date = nativeDate
end
print("PASS bounty UI: create, target and dossier return, rules, contribution, search, paging, update, hunt finished, history, payout states and guild change")

-- Owner report (0.47.0): "Créer la prime" did nothing and only said "check the contract". A
-- refusal now names its cause, and a client without GetNormalizedRealmName still has a guild scope.
do
    local B = GL.Bounties
    local rules = { quota = 1, group = "solo", split = "winner", souvenir = "none", note = "" }
    local id, err, why = B.Post(nil, "No Guid", 10000, rules)
    assert(id == nil and err == "invalid" and why == "target", tostring(why))
    id, err, why = B.Post(issuer, "My Self", 10000, rules)
    assert(id == nil and why == "self", tostring(why))
    GetNormalizedRealmName = nil
    id, err, why = B.Post("Player-77-Fresh0001", "Fresh Target", 10000, rules)
    assert(id and B.GuildScope().guildKey == "Forever/Test Guild", tostring(err) .. " " .. tostring(why))
    print("PASS bounty refusal: the cause is named, and the plain realm name serves when no normalized one exists")
    -- Owner report (0.47.1): "Guilde ou royaume illisible". The refusal says which part, a player
    -- without a guild is told so, and the realm number of your own identifier is the last resort.
    local realGuild, realRealm = GetGuildInfo, GetRealmName
    GetRealmName = function() return nil end
    -- The guild space already known for this guild is kept (review 0.58.0): nothing seems lost.
    GetGuildInfo = function() return "Test Guild" end
    assert(B.GuildScope().guildKey == "Forever/Test Guild", tostring(B.GuildScope() and B.GuildScope().guildKey))
    -- A guild never seen before: the realm number of your identifier names its space.
    GetGuildInfo = function() return "New Guild" end
    id, err, why = B.Post("Player-77-Fresh0002", "Other Target", 10000, rules)
    assert(id and B.GuildScope().guildKey == "1/New Guild", tostring(why) .. " " .. tostring(B.GuildScope() and B.GuildScope().guildKey))
    local asked = 0
    GuildRoster = function() asked = asked + 1 end
    GetGuildInfo = function() return nil end
    IsInGuild = function() return true end
    id, err, why = B.Post("Player-77-Fresh0003", "Third Target", 10000, rules)
    assert(id == nil and why == "scope:guild" and asked == 1, tostring(why))
    IsInGuild = function() return false end
    id, err, why = B.Post("Player-77-Fresh0003", "Third Target", 10000, rules)
    assert(id == nil and why == "scope:noguild" and asked == 1, tostring(why))
    GetGuildInfo, GetRealmName, IsInGuild, GuildRoster = realGuild, realRealm, nil, nil
    print("PASS bounty refusal: no guild, a guild name not yet arrived and an unreadable realm are told apart")
end
