-- Guild contracts share the book's navigation, portraits and character dossier. Since 0.56.0 the
-- page has the narrow format of Relations and Guilde: the lists and the key figures on the left,
-- the list, a bounty or the creation on the right.
local GL = GrudgeLedger
local UI, B = GL.UITheme, GL.Bounties
local f, refresh, startForm, selectOrder, paintPreview
local t = UI.theme
local media="Interface\\AddOns\\GrudgeLedger\\Media\\"
local pageSize = 6
-- ponytail: four archives a page leave room for the role, the date and the payment's own line.
local historySize = 4
local HISTORY = GL.Art and GL.Art.BountyHistory or media.."PrimesHistorique\\"
local L = GL.L
local function mine() return GL.Safe(UnitGUID, "player") end
local function contact(id) return id and GL.Get("guid:" .. id) end
local function who(id)
    local r = contact(id)
    local name=(r and r.fullName) or B.MemberName(id)
    if not name and id==mine() then
        local first,last=GL.Safe(UnitName,"player")
        if first then name=first..(last and last~="" and (" "..last) or "") end
    end
    return name or id
end
local function targetInfo(record)
    local profile=GL.ArmoryProfile(record) or {}
    local a=profile.identity or {}
    local faction,race,class=GL.IdentityLabels(record)
    return (record.race or record.raceName) and race or a.race or race,
        (record.class or record.className) and class or a.class or class,
        record.faction and faction or a.faction or faction, GL.ValidLevel(record.level) or GL.ValidLevel(profile.level)
end
local function total(o)
    local n = 0
    for _, amount in pairs(o.pot) do n = n + amount end
    return n
end
local function money(n)
    if n % 10000 == 0 then return math.floor(n / 10000) .. " " .. L("po") end
    local parts={}
    for _,unit in ipairs({{math.floor(n/10000),L("po")},{math.floor(n/100)%100,L("pa")},{n%100,L("pc")}}) do
        if unit[1]>0 then parts[#parts+1]=unit[1].." "..unit[2] end
    end
    return table.concat(parts," ")
end
GL.BountyMoney, GL.BountyTotal = money, total
local function copper(value)
    local whole, fraction = value:match("^%s*(%d+)[.,](%d+)%s*$")
    if not whole then whole, fraction = value:match("^%s*(%d+)%s*$"), "" end
    if whole and #fraction <= 4 and tonumber(whole) <= 1000 then
        local amount = tonumber(whole) * 10000 + tonumber((fraction .. "0000"):sub(1, 4))
        if amount <= 10000000 then return amount end
    end
end
local states = {
    open=L("En cours"), claimed=L("Objectif atteint · en attente du commanditaire"),
    superseded=L("Prime remplacée"),
    fulfilled=L("Prime faite · règlement en attente"),
    sent=L("Courrier en transit"), paid=L("Payée"),
    withdrawn=L("Retirée"), expired=L("Expirée")
}
local souvenirs = { none=L("Aucun"), screenshot=L("Capture d’écran"), video=L("Vidéo") }
-- The lists the list button shows in turn, as in the Journal; the other choices are in "Filtres".
local filterLists = {
    active={{"all",L("En cours")},{"pinned",L("Épinglées")},{"issued",L("Mes contrats")}},
    history={{"all",L("Tout")},{"incoming",L("Or à recevoir")},{"due",L("Or à envoyer")},
        {"transit",L("Courrier en transit")},{"paid",L("Payées")}}
}
local function members(o)
    local w=o.winner or o.priorWinner or o.first
    if not w then return {} end
    local result = {w.actor}
    for id in (w.detail or ""):gmatch("[^,]+") do result[#result+1] = id end
    return result
end
local function account(o,me)
    local a={due=0,incoming=0,received=0,transit=0,amount=0,remaining=0}
    -- Once the guild roster is read, what is still to send to someone gone from the guild is set
    -- aside: the mailbox no longer offers it. Mail already sent and what they received stay counted.
    local roster=B.IsMember(me)
    for _,h in ipairs(members(o)) do
        if h==me then a.hunted=true end
        local gone=roster and not B.IsMember(h)
        for payer in pairs(o.pot) do
            local send,waiting,received=B.Payment(o,payer,h)
            if gone then
                waiting=waiting-send
                send=0
            end
            if payer==me then a.due=a.due+send end
            if h==me then a.incoming=a.incoming+waiting; a.received=a.received+received end
            if payer==me or h==me or o.owner==me then
                a.transit=a.transit+waiting-send
                a.amount=a.amount+waiting+received
                a.remaining=a.remaining+waiting
            end
        end
    end
    a.role=o.owner==me and (a.hunted and L("Chasseur et commanditaire") or L("Commanditaire"))
        or a.hunted and L("Chasseur") or (o.pot[me] and L("Contributeur") or L("Participant"))
    a.status=states[o.state]
    if o.winner and not o.supersededBy then
        a.status=a.amount==0 and L("Terminée") or a.remaining==0 and states.paid
            or a.due>0 and L("À envoyer") or a.incoming>0 and L("À recevoir")
            or a.transit==a.remaining and states.sent or L("Paiement en attente")
    end
    return a
end
local function pins(create)
    local me = mine()
    if not me or not GL.db then return {} end
    if create then
        GL.db.bountyPins = GL.db.bountyPins or {}
        GL.db.bountyPins[me] = GL.db.bountyPins[me] or {}
    end
    return GL.db.bountyPins and GL.db.bountyPins[me] or {}
end
local function isOpen(o) return o.state == "open" end
local function passFilter(o, filter, me, pinned, a)
    if filter == "issued" then return o.owner == me end
    if filter == "pinned" then return pinned[o.id] end
    if filter == "party" or filter == "solo" then return o.group == filter end
    if filter=="paid" then return a.amount>0 and a.remaining==0 end
    if filter=="due" or filter=="incoming" or filter=="transit" then return a[filter]>0 end
    return true
end
local function visible(region, yes) if yes then region:Show() else region:Hide() end end
-- A texture of the archives' kit (v2) in three slices across its owner: each end keeps its bevel
-- (edge pixels of 64 high, scaled to the owner's height), the middle stretches to the word.
local function slices(owner,file,size,height,sub)
    local s,edge={},48
    for i=1,3 do
        s[i]=owner:CreateTexture(nil,"BACKGROUND",nil,sub or 0)
        s[i]:SetTexture(HISTORY..file)
        s[i]:Hide()
    end
    local cut,cap=edge/size,height*edge/64
    s[1]:SetTexCoord(0,cut,0,1)
    s[2]:SetTexCoord(cut,1-cut,0,1)
    s[3]:SetTexCoord(1-cut,1,0,1)
    s[1]:SetPoint("TOPLEFT",0,0)
    s[1]:SetSize(cap,height)
    s[3]:SetPoint("TOPRIGHT",0,0)
    s[3]:SetSize(cap,height)
    s[2]:SetPoint("TOPLEFT",s[1],"TOPRIGHT",0,0)
    s[2]:SetPoint("BOTTOMRIGHT",s[3],"BOTTOMLEFT",0,0)
    function s.show(on) for i=1,3 do visible(s[i],on) end end
    function s.alpha(a) for i=1,3 do s[i]:SetAlpha(a) end end
    function s.tint(...) for i=1,3 do s[i]:SetVertexColor(...) end end
    return s
end
local function goldStars(parent,x,y,size)
    local mark=CreateFrame("Frame",nil,parent)
    mark:SetPoint("TOPLEFT",x,-y); mark:SetSize(size*2,size+3)
    for i=0,1 do
        local star=mark:CreateTexture(nil,"OVERLAY")
        star:SetPoint("TOPLEFT",i*size,-i*3); star:SetSize(size-i*3,size-i*3)
        star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    end
    mark:Hide()
    return mark
end
local function tip(button, text)
    button:SetScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText(text); GameTooltip:Show() end
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
local function text(parent, x, y, w, h, size, color, value)
    local s = UI.label(parent,value or "",nil,x,-y,w)
    s:SetHeight(h)
    UI.journalFont(s, "GameFontHighlight", size)
    s:SetTextColor(unpack(color or t.ink))
    return s
end
local function input(parent,x,y,w,max,paper)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetPoint("TOPLEFT",x,-y); e:SetSize(w,28); e:SetAutoFocus(false); e:SetMaxLetters(max)
    UI.styleInput(e,false,paper)
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    return e
end
local function button(parent, title, x,y,w,fn,paper)
    return UI.button(parent,title,x,-y,w,fn,nil,paper)
end
local function message(msg) f.feedback:SetText(msg or "") end
local function showDossier(id,name)
    if id then GL.OpenPlayerDossier(id, function() GL.ShowBookPage(f); refresh() end, name) end
end
local function resetList()
    f.offset = 0
    -- Emptied by the page, not by the player: the box may only say so a moment later, and that must not
    -- close what opened meanwhile (0.64.2).
    f.typed = ""
    f.search:SetText("")
    visible(f.placeholder,true)
end
local function chooseTab(tab)
    f.tab, f.filterKey, f.role, f.selected, f.editing, f.origin = tab,"all","all",nil,nil,nil
    f.kind, f.group, f.viewing, f.choosing, f.creating = "all","all",nil,nil,nil
    f.closure, f.opened = "all", nil
    f.form:Hide()
    f.filters:Hide()
    resetList()
    message()
    refresh()
end
local function actionResult(id,err,why)
    if id then f.cachedOrders=nil; return true end
    -- A refusal names its cause: "check the contract" alone left the player with nothing to do.
    local causes = {
        scope=L("Guilde ou royaume illisible pour l’instant. Réessayez dans un instant, ou après un /reload."),
        target=L("Ce joueur n’a pas encore d’identifiant dans votre livre. Ciblez-le une fois, puis recommencez."),
        self=L("Vous ne pouvez pas poser une prime sur vous-même."),
        name=L("Le nom de ce joueur ne peut pas être envoyé à la guilde."),
    }
    local part=type(why)=="string" and why:match("^scope:(%a+)$")
    if part then
        if part=="noguild" then
            message(L("Vous n’êtes dans aucune guilde. Une prime se dépose dans une guilde : ses membres la voient et la chassent."))
            return false
        end
        local parts={guild=L("Le nom de votre guilde n’est pas encore arrivé. Réessayez dans quelques secondes."),
            realm=L("Le royaume ne peut pas être lu."),
            player=L("Votre propre identifiant ne peut pas être lu.")}
        message((parts[part] or causes.scope)..(part=="guild" and "" or " "..L("Faites une capture de ce message.")))
        return false
    end
    if err=="invalid" and causes[why] then
        message(causes[why])
        return false
    end
    local errors = {
        ally=L("Cet allié peut recevoir des étiquettes dans le Journal."),
        duplicate=L("Une prime est déjà ouverte sur ce joueur."),
        guild=L("Une guilde est nécessaire pour publier."),
        limit=L("Limite de contrats, de montant ou de renouvellement atteinte."),
        invalid=L("Vérifiez le contrat, le montant et la consigne.")
    }
    message(errors[err] or L("Opération refusée. Actualisez le contrat."))
    return false
end
local function compactDate(ts)
    return (ts and GL.Safe(date,"%d/%m/%Y %H:%M",ts)) or "—"
end
local function noteError(value)
    if #value>100 then return L("Raccourcissez la consigne. Les caractères accentués occupent plus de place.") end
    if GL.ContainsControlOrMarkup(value) or value:find(";",1,true) then
        return L("Retirez les points-virgules et les codes de mise en forme.")
    end
end
local function showNoteBudget(edit,label)
    label:SetText(L("Espace utilisé : %d %%"):format(#edit:GetText()))
end
local function huntRules(group,split)
    local rule=L("Les coups fatals doivent venir du même chasseur ou de son familier.")
    if group=="solo" then return rule.." "..L("Chasse en solo.") end
    if split=="equal" then
        return rule.." "..L("Groupe de 5 maximum. Parts égales entre le vainqueur et ses équipiers de guilde visibles à la dernière victoire.")
    end
    return rule.." "..L("Groupe de 5 maximum. Toute la prime revient au vainqueur.")
end
local function showEditor(kind)
    local o = f.order
    if not o then return end
    f.editing = kind
    f.tools:Hide(); f.editor:Show()
    local titles = {pledge=L("Votre contribution en PO (jusqu’à 1 000)"),
        note=L("Consigne libre"),
        withdraw=L("Retirer ce contrat de la guilde ?")}
    visible(f.editor.budget,kind=="note")
    f.editor.title:SetText(titles[kind]); visible(f.editor.field,kind ~= "withdraw")
    f.editor.field:SetText(kind == "note" and (o.note or "") or "")
    f.editor.ok:SetText(kind=="withdraw" and L("Confirmer le retrait") or L("Valider"))
    if kind ~= "withdraw" then f.editor.field:SetFocus() end
    message()
end
local function commitEdit()
    local o, kind = f.order, f.editing
    if not o or not kind then return end
    local id,err
    if kind=="pledge" then
        local amount = copper(f.editor.field:GetText())
        if not amount or amount <= 0 then return message(L("Saisissez une contribution supérieure à zéro.")) end
        id,err=B.Pledge(o.id,amount)
    elseif kind=="note" then
        local value=f.editor.field:GetText()
        local problem=noteError(value)
        if problem then return message(problem) end
        id,err=B.Update(o.id,value,false)
    elseif kind=="withdraw" then id,err=B.Withdraw(o.id) end
    if actionResult(id,err) then
        f.editing=nil
        if kind=="withdraw" then chooseTab("history"); selectOrder(o.id) else refresh() end
        message(L("Modification enregistrée."))
    end
end
local function setTarget(record)
    f.target = GL.BountyTargetEligible(record) and record or nil
    record = f.target
    f.form.target:SetText(record and UI.plain(record.fullName or record.name) or L("Aucune cible choisie"))
    if record and record.faction~="Alliance" and record.faction~="Horde" then
        f.form.target:SetText(UI.plain(record.fullName or record.name).." · "..L("Faction inconnue"))
    end
    f.form.change:SetText(record and L("Changer") or L("Choisir"))
end
-- The form shows only what the chosen kind needs: no gold for a wanted notice, no split without a
-- group. The rules sum up in one line.
-- Whether the amounts typed can be posted: 1 to 1 000 gold for a bounty, 1 to 99 victories.
local function formReady()
    local quota=tonumber(f.form.quota:GetText() or "")
    if not quota or quota<1 or quota>99 or quota~=math.floor(quota) then return false end
    if f.draft.kind~="gold" then return true end
    local amount=copper(f.form.gold:GetText() or "")
    return amount~=nil and amount>0 and amount<=1000*10000
end
local function syncOptions()
    local gold=f.draft.kind=="gold"
    if f.draft.group=="solo" or not gold then f.draft.split="winner" end
    for _, pair in ipairs(f.form.options) do UI.selectButton(pair.control, f.draft[pair.key]==pair.value) end
    UI.selectButton(f.form.free,not gold)
    UI.selectButton(f.form.gift,gold)
    visible(f.form.goldLabel,gold)
    visible(f.form.gold,gold)
    local split=gold and f.draft.group=="party"
    -- Always there, usable for a group hunt in gold only: no hole in the form (design critique, 29/11).
    for _, pair in ipairs(f.form.options) do
        if pair.key=="split" then
            visible(pair.control,true)
            pair.control:SetEnabled(split)
        end
    end
    f.form.rewardStep:SetText(gold and L("Récompense et victoires") or L("Victoires"))
    f.form.rules:SetText(huntRules(f.draft.group,f.draft.split).." "..L("Souvenir facultatif."))
    f.form.publish:SetText(gold and L("Publier la prime") or L("Publier l’avis"))
    f.form.publish:SetEnabled(f.target~=nil and formReady())
    -- The gold and its unit only for a bounty in gold; the preview follows every choice.
    visible(f.form.goldLabel,gold)
    if paintPreview then paintPreview() end
end
startForm = function(record, origin)
    f.editing, f.origin, f.tab, f.repostFrom, f.viewing, f.creating = nil, origin, "active", nil, nil, true
    f.draftGuild=GL.Safe(GetGuildInfo,"player")
    f.filters:Hide()
    f.detail:Hide()
    f.form:Show()
    f.draft={kind="free",group="solo",split="winner",souvenir="none"}
    f.form.gold:SetText("")
    f.form.quota:SetText("1")
    f.form.note:SetText("")
    setTarget(record)
    -- Without a target the page first lists the players of the book: a click chooses one.
    f.choosing=f.target==nil
    syncOptions()
    resetList()
    message()
    refresh()
    if record and not f.target then actionResult(nil,"ally") end
end
local function cancelForm()
    local origin,previous=f.origin,f.repostFrom
    f.repostFrom=nil
    f.choosing=nil
    if previous then
        chooseTab("history")
        selectOrder(previous)
        return
    end
    chooseTab("active")
    if origin then GL.ShowLedger("guid:" .. origin) end
end
local function publish()
    if not f.target then return end
    local guild=GL.Safe(GetGuildInfo,"player")
    if not guild then return message(L("Rejoignez une guilde pour publier la prime.")) end
    if f.draftGuild and guild~=f.draftGuild then
        return message(L("Vous avez changé de guilde. Rouvrez la création pour la nouvelle guilde."))
    end
    -- A wanted notice carries no gold: the guild is told and alerted all the same.
    local reward = f.form.gold:GetText()
    local amount = f.draft.kind=="free" and 0 or copper(reward)
    local q = tonumber(f.form.quota:GetText():match("^%d+$"))
    if not amount or (f.draft.kind=="gold" and amount==0) then return message(L("La récompense doit être comprise entre 1 et 1 000 PO.")) end
    if not q or q < 1 or q > 99 then return message(L("Choisissez entre 1 et 99 victoires.")) end
    local note = f.form.note:GetText()
    local problem=noteError(note)
    if problem then return message(problem) end
    local options = {quota=q,group=f.draft.group,split=f.draft.split,souvenir=f.draft.souvenir,note=note}
    local id,err,why = B.Post(f.target.guid,f.target.fullName or f.target.name,amount,options)
    if actionResult(id,err,why) then
        chooseTab("active")
        selectOrder(id)
        message(amount==0 and L("Avis de recherche publié à la guilde, sans or.") or L("Prime publiée à la guilde."))
    end
end
-- The creation page: first what you publish (a free wanted notice or a bounty in gold), then the
-- target, then only the choices that kind needs.
-- A new bounty (owner, 29/11): six numbered steps on the left, and on the right, on a piece of the
-- board, the poster exactly as the guild will see it, drawn again at every change.
local function makeForm(host)
    local form=CreateFrame("Frame",nil,host)
    f.form=form
    form:SetAllPoints(host)
    form.options={}
    form.heading=text(form,26,18,600,30,21,nil,L("Nouvelle prime"))
    UI.journalFont(form.heading,"GameFontNormalLarge",21)
    text(form,26,48,600,20,13,t.inkMuted,L("Échéance 7 jours · jusqu’à 1 000 PO · une prime par cible."))
    -- A step's heading: its number in a small red seal, its words in ink.
    local function step(n,y,words)
        local seal=form:CreateTexture(nil,"ARTWORK")
        seal:SetTexture(GL.Art and GL.Art.GuildLabel)
        seal:SetTexCoord(2/128,126/128,2/32,30/32)
        seal:SetVertexColor(.55,.07,.06,1)
        seal:SetPoint("TOPLEFT",26,-y)
        seal:SetSize(20,17)
        local number=text(form,26,y,20,17,11,{1,.94,.82},tostring(n))
        UI.journalFont(number,"GameFontNormalLarge",11)
        number:SetJustifyH("CENTER")
        GL.Safe(number.SetJustifyV,number,"MIDDLE")
        local label=text(form,52,y,294,18,13,t.ink,words)
        UI.journalFont(label,"GameFontNormalLarge",13)
        UI.oneLine(label)
        return label
    end
    local function choice(key, value, label, x, y, w)
        local c=button(form,label,x,y,w,function()
            f.draft[key]=value
            syncOptions()
        end,true)
        form.options[#form.options+1]={key=key,value=value,control=c}
        return c
    end
    step(1,80,L("Ce que vous publiez"))
    form.free=button(form,L("Avis de recherche · gratuit"),26,100,158,function()
        f.draft.kind="free"
        syncOptions()
    end,true)
    form.gift=button(form,L("Prime en or"),190,100,156,function()
        f.draft.kind="gold"
        syncOptions()
    end,true)
    step(2,138,L("La cible"))
    form.target=text(form,26,160,236,24,16,t.ink)
    UI.journalFont(form.target,"GameFontNormalLarge",16)
    GL.Safe(form.target.SetWordWrap,form.target,false)
    UI.oneLine(form.target)
    form.change=button(form,"",268,158,78,function()
        f.choosing=true
        resetList()
        refresh()
    end,true)
    form.rewardStep=step(3,196,L("Récompense et victoires"))
    form.goldLabel=text(form,124,222,40,20,13,t.inkMuted,L("PO"))
    form.gold=input(form,26,216,94,12,true)
    form.quota=input(form,190,216,48,2,true)
    form.quotaLabel=text(form,244,222,102,20,13,t.inkMuted,L("victoires"))
    UI.oneLine(form.quotaLabel)
    step(4,254,L("La chasse"))
    choice("group","solo",L("Hors groupe"),26,274,158)
    choice("group","party",L("Groupe autorisé"),190,274,156)
    form.splitLabel=form:CreateTexture(nil,"ARTWORK")
    choice("split","winner",L("Au vainqueur"),26,304,158)
    form.equal=choice("split","equal",L("Parts égales"),190,304,156)
    GL.Safe(form.equal.SetMotionScriptsWhileDisabled,form.equal,true)
    tip(form.equal,L("Entre le vainqueur et les membres de guilde de son groupe présents à proximité de la dernière victoire."))
    step(5,342,L("Souvenir demandé"))
    choice("souvenir","none",souvenirs.none,26,362,104)
    choice("souvenir","screenshot",L("Capture"),134,362,104)
    choice("souvenir","video",L("Vidéo"),242,362,104)
    step(6,400,L("Consigne · facultative"))
    form.budget=text(form,196,400,150,18,11,t.inkMuted)
    form.budget:SetJustifyH("RIGHT")
    form.note=input(form,26,420,320,100,true)
    GL.Safe(form.note.SetMaxBytes,form.note,101)
    form.note:SetScript("OnTextChanged",function(self)
        showNoteBudget(self,form.budget)
        if paintPreview then paintPreview() end
    end)
    -- The rules in words, under the poster's preview.
    form.rules=text(form,374,382,252,60,11,{.95,.86,.66})
    GL.Safe(form.rules.SetWordWrap,form.rules,true)
    GL.Safe(form.rules.SetJustifyV,form.rules,"TOP")
    form.cancel=button(form,L("Annuler"),26,462,150,cancelForm,true)
    form.publish=button(form,L("Publier l’avis"),366,462,272,publish,true)
    UI.selectButton(form.publish,true)
    form:Hide()
end

-- The bounty itself: who and how much on top, the progress, the rules as four short lines, the
-- order and the note, then one bar of actions. The issuer's own actions have their line.
local function makeDetail(host)
    local p=CreateFrame("Frame",nil,host)
    f.detail=p
    p:SetAllPoints(host)
    p.back=button(p,"‹ "..L("Liste"),26,14,120,function()
        f.viewing=nil
        f.editing=nil
        refresh()
    end)
    local face=CreateFrame("Button",nil,p)
    p.face=face
    face:SetPoint("TOPLEFT",26,-50)
    face:SetSize(96,96)
    UI.surface(face,t.gold)
    face.raceIcon=face:CreateTexture(nil,"ARTWORK")
    face.raceIcon:SetPoint("TOPLEFT",3,-3)
    face.raceIcon:SetPoint("BOTTOMRIGHT",-3,3)
    local rim=face:CreateTexture(nil,"OVERLAY")
    rim:SetAllPoints(face)
    rim:SetTexture(media.."JournalReferencePortrait")
    -- The 3D head is drawn in a child frame. Named like the Journal's, the frame and the level
    -- medallion are kept above it by the shared portrait overlay (owner report, 0.56.0).
    face.portraitRim=rim
    face.classIcon=face:CreateTexture(nil,"OVERLAY")
    face.classIcon:SetSize(19,19)
    face.classIcon:SetPoint("BOTTOMRIGHT",-3,3)
    p.level=CreateFrame("Frame",nil,face)
    p.level:SetPoint("BOTTOMLEFT",-3,-3)
    p.level:SetSize(28,28)
    face.levelBadge=p.level
    local medallion=p.level:CreateTexture(nil,"ARTWORK")
    medallion:SetAllPoints(p.level)
    medallion:SetTexture(media.."LevelMedallion")
    p.level.caption=text(p.level,0,0,28,28,14,t.paper)
    p.level.caption:SetJustifyH("CENTER")
    GL.Safe(p.level.caption.SetJustifyV,p.level.caption,"MIDDLE")
    face:SetScript("OnClick",function() if f.order then showDossier(f.order.target,f.order.name) end end)
    tip(face,L("Ouvrir la fiche du joueur"))
    p.name=text(p,136,50,300,30,21,t.ink)
    UI.journalFont(p.name,"GameFontNormalLarge",21)
    GL.Safe(p.name.SetWordWrap,p.name,false)
    p.nameLink=CreateFrame("Button",nil,p)
    p.nameLink:SetAllPoints(p.name)
    p.nameLink:SetScript("OnClick",face:GetScript("OnClick"))
    tip(p.nameLink,L("Ouvrir la fiche du joueur"))
    p.identity=text(p,136,82,300,20,13,t.inkMuted)
    p.kicker=text(p,136,104,300,22,14,t.red)
    p.price=text(p,438,48,200,34,26,t.red)
    p.price:SetJustifyH("RIGHT")
    p.stars=goldStars(p,436,54,16)
    p.rewardLabel=text(p,438,84,200,20,12,t.inkMuted)
    p.rewardLabel:SetJustifyH("RIGHT")
    for _,y in ipairs({156,300}) do
        local rule=p:CreateTexture(nil,"ARTWORK")
        rule:SetPoint("TOPLEFT",26,-y)
        rule:SetSize(612,1)
        rule:SetColorTexture(unpack(t.gold))
        rule:SetAlpha(.6)
    end
    p.progress=text(p,26,166,420,26,17,t.red)
    p.track=CreateFrame("Frame",nil,p)
    p.track:SetSize(160,6)
    p.track:SetPoint("TOPLEFT",p,"TOPLEFT",478,-176)
    UI.surface(p.track,t.gold)
    UI.surface(p.track,{.85,.75,.55},1,1)
    p.fill=p.track:CreateTexture(nil,"ARTWORK")
    p.fill:SetPoint("LEFT",p.track,"LEFT",1,0)
    p.fill:SetHeight(4)
    p.fill:SetColorTexture(.77,.52,.16,1)
    -- The rules, as four short lines in two columns.
    p.keys={}
    for i,entry in ipairs({{"group",L("Chasse")},{"split",L("Partage")},{"souvenir",L("Souvenir")},{"deadline",L("Échéance")}}) do
        local x,y=26+((i-1)%2)*312,200+math.floor((i-1)/2)*26
        text(p,x,y,96,22,13,t.inkMuted,entry[2])
        p.keys[entry[1]]=text(p,x+96,y,210,22,14,t.ink)
    end
    p.deadline=p.keys.deadline
    p.rules=text(p,26,254,612,40,12,t.inkMuted)
    p.owner=text(p,26,308,400,22,15,t.red)
    p.ownerLink=CreateFrame("Button",nil,p)
    p.ownerLink:SetAllPoints(p.owner)
    p.ownerLink:SetScript("OnClick",function() if f.order then showDossier(f.order.owner,who(f.order.owner)) end end)
    tip(p.ownerLink,L("Ouvrir la fiche du joueur"))
    p.note=text(p,26,334,612,36,14)
    p.payment=text(p,26,372,612,22,14)
    p.people={}
    for i=1,4 do
        local c=button(p,"",26+((i-1)%2)*310,396+math.floor((i-1)/2)*28,302,
            function(self) if self.guid then showDossier(self.guid,who(self.guid)) end end,true)
        p.people[i]=c
    end
    local bar=CreateFrame("Frame",nil,p)
    f.tools=bar
    bar:SetAllPoints(p)
    bar.manage=text(bar,26,412,150,22,13,t.inkMuted,L("Votre contrat"))
    bar.note=button(bar,L("Modifier la consigne"),140,406,200,function() showEditor("note") end,true)
    bar.renew=button(bar,L("Prolonger"),346,406,140,function()
        if f.order and actionResult(B.Update(f.order.id,nil,true)) then
            refresh()
            message(L("Contrat renouvelé."))
        end
    end,true)
    bar.withdraw=button(bar,L("Retirer"),492,406,146,function() showEditor("withdraw") end,true)
    bar.pledge=button(bar,L("Contribuer"),26,446,160,function() showEditor("pledge") end,true)
    bar.pin=button(bar,"",192,446,160,function()
        local o=f.order
        if o then
            local saved=pins(true)
            saved[o.id]=not saved[o.id] or nil
            refresh()
        end
    end,true)
    p.dossier=button(p,L("Fiche"),518,446,120,face:GetScript("OnClick"),true)
    p.retained=button(p,L("Voir la prime retenue"),26,446,260,function()
        local previous=f.order
        local current=B.OpenFor(previous.target)
        if current and current.id==previous.supersededBy and current.state=="open" then
            chooseTab("active")
            selectOrder(current.id)
        else
            message(L("La prime retenue est déjà terminée."))
        end
    end,true)
    p.repost=button(p,L("Republier la prime"),26,446,260,function()
        local o=f.order
        if not B.CanRepost(o) then return end
        startForm(contact(o.target) or {guid=o.target,fullName=o.name})
        f.repostFrom=o.id
        f.draft.group,f.draft.split,f.draft.souvenir=o.group or "party",o.split or "equal",o.souvenir or "none"
        local mise=(o.pot[o.owner] or 0)
        f.draft.kind=mise>0 and "gold" or "free"
        f.form.gold:SetText(mise>0 and tostring(mise/10000) or "")
        f.form.quota:SetText(tostring(o.quota or 1))
        f.form.note:SetText(o.note or "")
        syncOptions()
        message(L("Nouveau contrat : seule votre mise est reprise. Vérifiez puis publiez."))
    end,true)
    local edit=CreateFrame("Frame",nil,p)
    f.editor=edit
    edit:SetAllPoints(p)
    edit.title=text(edit,26,384,400,22,14)
    edit.budget=text(edit,410,384,228,22,12,t.inkMuted)
    edit.budget:SetJustifyH("RIGHT")
    edit.field=input(edit,26,408,612,100,true)
    edit.field:SetScript("OnTextChanged",function(self) showNoteBudget(self,edit.budget) end)
    edit.ok=button(edit,"",26,446,240,commitEdit,true)
    edit.cancel=button(edit,L("Annuler"),274,446,160,function()
        f.editing=nil
        refresh()
    end,true)
    edit:Hide()
end
local groupNames={solo=L("Hors groupe"),party=L("Groupe autorisé")}
local splitNames={winner=L("Au vainqueur"),equal=L("Parts égales")}
local function renderDetail(o)
    local p=f.detail
    visible(p,o~=nil and f.viewing==true)
    if not o then return end
    local record=contact(o.target) or {guid=o.target,fullName=o.name}
    GL.PaintBookPortrait(p.face,record)
    local race,class,faction,lvl=targetInfo(record)
    p.name:SetText(UI.plain(o.name))
    visible(p.level,lvl~=nil)
    if lvl then p.level.caption:SetText(tostring(lvl)) end
    p.identity:SetText(UI.plain(table.concat({race,class,faction}," · ")))
    local pot=total(o)
    p.price:SetText(pot>0 and money(pot) or L("Gratuit"))
    p.rewardLabel:SetText(pot>0 and L("Récompense totale") or L("Avis de recherche"))
    local final=o.winner or o.priorWinner
    local winner=final and final.actor
    local me=mine()
    local a=account(o,me)
    visible(p.stars,a.remaining>0)
    if a.remaining>0 then p.kicker:SetTextColor(.43,.23,.025) else p.kicker:SetTextColor(unpack(t.red)) end
    for _,c in ipairs(p.people) do
        c.guid=nil
        c:Hide()
    end
    if winner then
        p.kicker:SetText(o.supersededBy and states.superseded or L("Prime faite · ")..a.status)
        for i,h in ipairs(members(o)) do
            local c=p.people[i]
            if c then
                c.guid=h
                local share,waiting,toSend=0,0,0
                local _,retained=B.Share(o,h,h)
                for payer in pairs(o.pot) do
                    local send,unreceived,received=B.Payment(o,payer,h)
                    share,waiting,toSend=share+unreceived+received,waiting+unreceived,toSend+send
                end
                local status=share==0 and L("Sans courrier") or waiting==0 and L("Reçu")
                    or toSend==0 and L("En transit") or L("En attente")
                c:SetText(UI.plain(who(h)).." · "..status)
                local breakdown=UI.plain(who(h)).."\n"..status
                if share>0 then breakdown=breakdown.." · "..money(share-waiting).." / "..money(share) end
                if retained>0 then breakdown=breakdown.."\n"..L("Part conservée : ")..money(retained) end
                tip(c,breakdown)
                c:Show()
            end
        end
        local detail={a.role}
        if a.due>0 then detail[#detail+1]=L("À envoyer : ")..money(a.due) end
        if a.incoming>0 then detail[#detail+1]=L("À recevoir : ")..money(a.incoming) end
        if a.received>0 then detail[#detail+1]=L("Reçu : ")..money(a.received) end
        if a.due+a.incoming==0 and a.transit>0 then detail[#detail+1]=L("En transit : ")..money(a.transit) end
        p.payment:SetText(table.concat(detail,"  ·  "))
        p.progress:SetText(L("Victoires : ")..(o.quota or 1).."/"..(o.quota or 1))
    else
        p.kicker:SetText(states[o.state] or "")
        if o.state=="claimed" then
            p.progress:SetText(L("Victoires : ")..(o.quota or 1).."/"..(o.quota or 1))
        else
            p.progress:SetText(L("Vos victoires : ")..B.Progress(o).."/"..(o.quota or 1))
        end
        p.payment:SetText("")
    end
    local gauge=o.state=="open" and (o.quota or 1)>1
    visible(p.track,gauge)
    if gauge then
        local part=math.min(1,B.Progress(o)/(o.quota or 1))
        visible(p.fill,part>0)
        if part>0 then p.fill:SetWidth(158*part) end
    end
    p.keys.group:SetText(groupNames[o.group] or groupNames.party)
    p.keys.split:SetText(o.group=="solo" and "—" or splitNames[o.split] or splitNames.winner)
    p.keys.souvenir:SetText(souvenirs[o.souvenir] or souvenirs.none)
    p.deadline:SetText(winner and L("Terminée le ")..compactDate(final.time) or compactDate(o.expires))
    local rules=huntRules(o.group,o.split)
    if o.souvenir and o.souvenir~="none" then
        rules=rules.." "..L("Souvenir facultatif : %s."):format(souvenirs[o.souvenir] or souvenirs.none)
    end
    p.rules:SetText(rules)
    p.owner:SetText(L("Créée par %s"):format(UI.plain(who(o.owner))))
    p.note:SetText(o.note and o.note~="" and UI.plain(o.note) or L("Aucune consigne particulière."))
    visible(p.retained,o.state=="superseded")
    visible(p.repost,o.state~="superseded" and B.CanRepost(o))
    if o.state~="open" then f.editing=nil end
    visible(f.tools,isOpen(o) and not f.editing)
    visible(f.editor,f.editing~=nil)
    f.tools.pin:SetText(pins()[o.id] and L("Désépingler") or L("Épingler"))
    f.tools.pledge:SetEnabled(o.state=="open")
    local owner=o.state=="open" and o.owner==mine()
    visible(f.tools.manage,owner)
    visible(f.tools.note,owner)
    visible(f.tools.renew,owner)
    visible(f.tools.withdraw,owner)
end
selectOrder=function(id)
    f.selected, f.editing, f.reveal, f.viewing, f.opened = id,nil,true,true,id
    f.filters:Hide()
    message()
    refresh()
end
local function filteredContacts(query)
    local list, seen={},{}
    local current=GL.Identity("target")
    if GL.BountyTargetEligible(current) and (current.fullName or ""):lower():find(query:lower(),1,true) then
        list[#list+1]=current
        seen[current.guid]=true
    end
    local found={}
    for _,record in ipairs(GL.SearchPlayers({query=query,sort="name"})) do
        if GL.BountyTargetEligible(record) and not seen[record.guid] then found[#found+1]=record end
    end
    -- Those who killed you most first: the ones a bounty is for (design critique, 29/11).
    local function deaths(r) return r.pvp and r.pvp.deaths or 0 end
    table.sort(found,function(x,y)
        if deaths(x)~=deaths(y) then return deaths(x)>deaths(y) end
        return (x.fullName or "")<(y.fullName or "")
    end)
    for _,record in ipairs(found) do list[#list+1]=record end
    return list
end
local function currentOrders()
    -- The engine replays the guild log. Scrolling or typing must only filter its current result.
    if f.cachedTab~=f.tab or not f.cachedOrders or (f.nextExpiry and GL.Now()>f.nextExpiry) then
        f.cachedTab=f.tab
        f.tallyLines=nil
        if f.tab=="history" then
            f.cachedOrders,f.nextExpiry=B.History()
        else
            f.cachedOrders,f.nextExpiry=B.List(),nil
            for _,o in pairs(f.cachedOrders) do
                if o.state=="open" and (not f.nextExpiry or o.expires<f.nextExpiry) then f.nextExpiry=o.expires end
            end
        end
    end
    return f.cachedOrders
end
-- How an ended contract closed: done (a winner), expired, or cancelled (withdrawn or replaced).
local function closureOf(o)
    if o.supersededBy or o.state=="superseded" or o.state=="withdrawn" then return "withdrawn" end
    if o.state=="expired" then return "expired" end
    if o.winner or o.priorWinner then return "done" end
    return "other"
end
-- The key figures of the left column, each with the list it opens.
local function tally()
    local me,openCount,inPlay,incoming,due=mine(),0,0,0,0
    for _,o in pairs(B.List()) do
        if isOpen(o) then
            openCount=openCount+1
            inPlay=inPlay+total(o)
        end
    end
    for _,o in pairs(B.History()) do
        local a=account(o,me)
        incoming=incoming+a.incoming
        due=due+a.due
    end
    local owed={{L("À recevoir"),incoming>0 and money(incoming) or "0","history","incoming"},
        {L("À envoyer"),due>0 and money(due) or "0","history","due"}}
    if f.tab=="history" then
        local count={all=0,done=0,expired=0,withdrawn=0}
        for _,o in pairs(B.History()) do
            local k=closureOf(o)
            count.all=count.all+1
            count[k]=(count[k] or 0)+1
        end
        local function words(n,one,many) return (n==1 and L(one) or L(many)):format(n) end
        return {{words(count.all,"%d contrat","%d contrats"),"","history","all","all",HISTORY.."ArchiveContrats"},
            {words(count.done,"%d terminé","%d terminés"),"","history","all","done",HISTORY.."ArchiveTerminees"},
            {words(count.expired,"%d expiré","%d expirés"),"","history","all","expired",HISTORY.."ArchiveExpirees"},
            {words(count.withdrawn,"%d annulé","%d annulés"),"","history","all","withdrawn",HISTORY.."ArchiveAnnulees"},
            owed[1],owed[2]}
    end
    return {{L("Primes ouvertes"),tostring(openCount),"active","all"},{L("Or en jeu"),inPlay>0 and money(inPlay) or "0","active","all"},
        owed[1],owed[2]}
end
local function paintTally()
    f.tallyLines=f.tallyLines or tally()
    local lines=f.tallyLines
    f.keyHeading:SetText(f.tab=="history" and L("Archives") or L("Chiffres clés"))
    visible(f.keySeparator,f.tab=="history")
    for i,cell in ipairs(f.tally) do
        local line=lines[i]
        visible(cell,line~=nil)
        if line then
            cell.label:SetText(line[1])
            cell.value:SetText(line[2])
            cell.tab,cell.view,cell.closure=line[3],line[4],line[5]
            -- A mark before the archives' counts (mockup, 29/11); the figures keep their column.
            local mark=line[6]
            visible(cell.mark,mark~=nil)
            if mark then cell.mark:SetTexture(mark) end
            cell.label:ClearAllPoints()
            cell.label:SetPoint("TOPLEFT",mark and 24 or 0,-1)
            cell.label:SetWidth(mark and 144 or 100)
            local gold=line[3]=="history" and (line[4]=="incoming" or line[4]=="due")
            if gold and line[2]~="0" then cell.value:SetTextColor(.91,.77,.48) else cell.value:SetTextColor(unpack(t.paper)) end
        end
    end
end
-- Where an ended bounty stands for you, as a colour: paid green, gold to receive, gold to send red,
-- mail on its way blue, waiting ochre, ended without gold brown, withdrawn or expired grey.
local SETTLED = { paid = { 0.26, 0.42, 0.22 }, incoming = { 0.70, 0.50, 0.08 }, due = { 0.70, 0.24, 0.12 },
    transit = { 0.30, 0.36, 0.48 }, waiting = { 0.50, 0.44, 0.32 }, done = { 0.48, 0.34, 0.20 }, gone = { 0.33, 0.35, 0.38 } }
local function settledOf(o, a)
    if o.state == "withdrawn" or o.state == "expired" or o.state == "superseded" or o.supersededBy then return "gone" end
    if not (o.winner or o.priorWinner) then return "waiting" end
    if a.amount == 0 then return "done" end
    if a.remaining == 0 then return "paid" end
    if a.due > 0 then return "due" end
    if a.incoming > 0 then return "incoming" end
    if a.transit == a.remaining then return "transit" end
    return "waiting"
end
local function kindOf(o)
    return total(o)>0 and "gold" or "free"
end
-- The bounties to hunt as a board of posters (owner and ChatGPT's kit "tableau de bois", 28/11
-- evening): dark wood framed with iron, the richest bounty of the page tall on the left, two wide
-- ones on the right, every paper pinned and turned a little, free to overlap a neighbour as long
-- as everything stays readable. The papers are those of the guild's enemies, by the same rule: an
-- Alliance guild posts on its peoples' papers, a Horde guild on the Horde's; gold for a bounty,
-- plain for a notice without gold. A click on a paper opens the contract, "Fiche" the player's sheet.
local CARDS = 3
local BOARD = "Interface\\AddOns\\GrudgeLedger\\Media\\Primes\\"
local RATIO = { PapierOrcGrand = 0.647, PapierHumainLarge = 1.734, PapierTaurenLarge = 1.741, Ornements = 61.333, CartoucheOr = 5.319,
    CartoucheRouge = 5.294, MarqueRecherche = 5.642, ClouSimpleFace = 0.854, ClouSimpleGauche = 0.801, ClouSimpleDroite = 0.849 }
-- Where the writing goes on the board's own papers: the share of the drawing left, above, right,
-- below the printed frame and its corners.
local ZONE = { PapierOrcGrand = { 0.10, 0.08, 0.10, 0.08 }, PapierHumainLarge = { 0.07, 0.12, 0.07, 0.11 },
    PapierTaurenLarge = { 0.07, 0.12, 0.07, 0.11 } }
-- The tall papers by faction: the enemies' families (gold "Prime", plain "Affiche"), and the board's.
-- The Horde's orc and troll papers of the v8 collection come back here (owner, 01/12): the tribal
-- ones of Ennemis de la guilde have no gold edition, and the Horde had three papers to the Alliance's six.
local TALL = { Alliance = { "Humain", "ElfeNuit", "ElfeSang", "Aerien", "Roublard", "Demoniste" },
    Horde = { "+PapierOrcGrand", "Orc", "Troll", "Tauren", "MortVivant" } }
local WIDE = { Alliance = "PapierHumainLarge", Horde = "PapierTaurenLarge" }
local NAILS = { "ClouSimpleFace", "ClouSimpleGauche", "ClouSimpleDroite", "*ClouFace", "*ClouGauche", "*ClouDroite" }
local splitShort = { winner = L("Groupe · au vainqueur"), equal = L("Groupe · parts égales") }
local souvenirLines = { none = L("Sans souvenir demandé"), screenshot = L("Souvenir : capture"), video = L("Souvenir : vidéo") }
local function cardLines(o)
    return {
        L("%d/%d victoires"):format(B.Progress(o), o.quota or 1),
        o.group == "solo" and groupNames.solo or splitShort[o.split] or splitShort.winner,
        L("Échéance %s"):format(GL.Safe(date, "%d/%m", o.expires) or "—"),
        souvenirLines[o.souvenir] or souvenirLines.none,
    }
end
local ICON_RATIO = { 1, 1.685, 0.945, 1.312 }
local function icons()
    local A = GL.Art or {}
    return { A.Swords, A.Wanted and A.Wanted .. "IconeMembres", A.BountyDeadline, A.BountySouvenir }
end
local function hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483647 end
    return h
end
local function wanted() return GL.Art and GL.Art.Wanted or "" end
-- The paper's texture and its writing zone.
local function paperOf(o, tall, faction, gold)
    if not tall then return BOARD .. WIDE[faction], ZONE[WIDE[faction]], RATIO[WIDE[faction]] end
    local pool = TALL[faction] or TALL.Alliance
    local style = pool[hash(tostring(o.target)) % #pool + 1]
    if style:sub(1, 1) == "+" then
        local name = style:sub(2)
        return BOARD .. name, ZONE[name], RATIO[name]
    end
    local name = (gold and "Prime" or "Affiche") .. style .. "Grande"
    local zone = GL.Art and GL.Art.WantedText and GL.Art.WantedText[name] or { 0.12, 0.1, 0.12, 0.09 }
    local ratio = GL.Art and GL.Art.WantedRatio and GL.Art.WantedRatio[name] or 0.66
    return wanted() .. name, zone, ratio
end
local function makeCard(parent)
    local c = CreateFrame("Button", nil, parent)
    local pictures = icons()
    c.paper = c:CreateTexture(nil, "BACKGROUND", nil, 1)
    c.light = c:CreateTexture(nil, "HIGHLIGHT")
    GL.Safe(c.light.SetBlendMode, c.light, "ADD")
    c.light:SetAlpha(0.2)
    c.pins = {}
    for i = 1, 2 do c.pins[i] = c:CreateTexture(nil, "OVERLAY", nil, 4) end
    c.ribbon = c:CreateTexture(nil, "OVERLAY", nil, 2)
    c.ribbon:SetTexture(BOARD .. "CartoucheRouge")
    c.ribbonWord = text(c, 0, 0, 100, 18, 13, { 1, 0.94, 0.82 })
    c.ribbonWord:SetJustifyH("CENTER")
    GL.Safe(c.ribbonWord.SetDrawLayer, c.ribbonWord, "OVERLAY", 7)
    UI.oneLine(c.ribbonWord)
    c.mark = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.mark:SetTexture(BOARD .. "MarqueRecherche")
    c.kicker = text(c, 0, 0, 100, 16, 13, { 1, 0.94, 0.82 })
    UI.journalFont(c.kicker, "GameFontNormalLarge", 13)
    c.kicker:SetJustifyH("CENTER")
    GL.Safe(c.kicker.SetJustifyV, c.kicker, "MIDDLE")
    UI.oneLine(c.kicker)
    c.title = text(c, 0, 0, 100, 34, 20, t.ink)
    c.title:SetJustifyH("CENTER")
    GL.Safe(c.title.SetJustifyV, c.title, "MIDDLE")
    GL.Safe(c.title.SetMaxLines, c.title, 2)
    c.face = CreateFrame("Button", nil, c)
    c.face.raceIcon = c.face:CreateTexture(nil, "ARTWORK")
    c.face.raceIcon:SetAllPoints()
    c.face.classIcon = c.face:CreateTexture(nil, "OVERLAY")
    c.face.classIcon:SetSize(15, 15)
    c.face.classIcon:SetPoint("BOTTOMRIGHT", 2, -2)
    -- The portrait opens the player's sheet, the rest of the paper the contract (owner, 29/11: no
    -- "Fiche" button on the posters).
    c.face:SetScript("OnClick", function() if c.entry then showDossier(c.entry.target, c.entry.name) end end)
    c.cartouche = c:CreateTexture(nil, "ARTWORK", nil, 2)
    c.cartouche:SetTexture(BOARD .. "CartoucheOr")
    c.amount = text(c, 0, 0, 100, 24, 18, t.ink)
    UI.journalFont(c.amount, "GameFontNormalLarge", 18)
    c.amount:SetJustifyH("CENTER")
    GL.Safe(c.amount.SetJustifyV, c.amount, "MIDDLE")
    UI.oneLine(c.amount)
    c.icons, c.lines = {}, {}
    for i = 1, 4 do
        c.icons[i] = c:CreateTexture(nil, "ARTWORK", nil, 3)
        c.icons[i]:SetTexture(pictures[i])
        c.icons[i]:SetVertexColor(0.42, 0.23, 0.09, 1)
        c.lines[i] = text(c, 0, 0, 100, 18, 13, t.ink)
        GL.Safe(c.lines[i].SetJustifyV, c.lines[i], "MIDDLE")
        UI.oneLine(c.lines[i])
    end
    c.ownerRule = c:CreateTexture(nil, "ARTWORK", nil, 3)
    c.ownerRule:SetColorTexture(0.49, 0.32, 0.13, 0.45)
    c.owner = text(c, 0, 0, 100, 16, 12, t.inkMuted)
    UI.journalFont(c.owner, "GameFontHighlight", 12, true)
    c.owner:SetJustifyH("CENTER")
    UI.oneLine(c.owner)
    c:SetScript("OnClick", function(self) if self.entry then selectOrder(self.entry.id) end end)
    c:HookScript("OnShow", function(self) if self.refit then self.refit(self) end end)
    c:SetScript("OnEnter", function(self)
        local o = self.entry
        if not o then return end
        self.title:SetTextColor(0.45, 0.10, 0.08)
        if self.at then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", f.list, "TOPLEFT", self.at[1], self.at[2] + 3)
        end
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(UI.plain(o.name))
        GameTooltip:AddLine(huntRules(o.group, o.split), 1, 0.82, 0.55, true)
        if o.souvenir and o.souvenir ~= "none" then
            GameTooltip:AddLine(L("Souvenir facultatif : %s."):format(souvenirs[o.souvenir] or souvenirs.none), 0.8, 0.8, 0.8, true)
        end
        if o.note and o.note ~= "" then GameTooltip:AddLine(UI.plain(o.note), 0.9, 0.9, 0.9, true) end
        GameTooltip:AddLine(L("Un clic ouvre le contrat."), 0, 1, 0, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(self)
        -- Over the portrait the pointer is still on the paper: it stays lifted.
        if GL.Safe(self.IsMouseOver, self) == true then return end
        self.title:SetTextColor(unpack(t.ink))
        if self.at then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", f.list, "TOPLEFT", self.at[1], self.at[2])
        end
        if GameTooltip then GameTooltip:Hide() end
    end)
    return c
end
-- A name on one line, smaller if need be; past 85 % of its size, on two lines (never cut).
local function fitName(label, name, biggest, smallest)
    GL.Safe(label.SetWordWrap, label, false)
    label:SetText(name)
    local size, least = biggest, smallest or math.floor(biggest * 0.85)
    local room = (label.fitWidth or label:GetWidth()) - 2
    UI.journalFont(label, "GameFontNormalLarge", size)
    while size > least and UI.measure(label) > room do
        size = size - 1
        UI.journalFont(label, "GameFontNormalLarge", size)
    end
    GL.Safe(label.SetWordWrap, label, UI.measure(label) > room)
end
-- A paper turned by degrees in a frame e larger on every side: each corner of the frame shows the
-- point of the drawing turned back by the angle (the texture's clear edge stretches around it), as
-- the enemies' posters do.
local function turn(texture, w, h, e, degrees, mirror)
    local a = math.rad(degrees)
    local c, s = math.cos(a), math.sin(a)
    local coords = {}
    for _, corner in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
        local rx, ry = corner[1] * (w / 2 + e), corner[2] * (h / 2 + e)
        local u = 0.5 + (c * rx + s * ry) / w
        coords[#coords + 1] = mirror and 1 - u or u
        coords[#coords + 1] = 0.5 + (-s * rx + c * ry) / h
    end
    texture:SetTexCoord(unpack(coords))
end
-- Where a point of a turned paper shows: (px, py) from the paper's middle, y down.
local function turned(px, py, degrees)
    local a = math.rad(degrees)
    local c, s = math.cos(a), math.sin(a)
    return c * px - s * py, s * px + c * py
end
-- The angle drawn into each paper (measured once on its silhouette, 28/11): the writing turns by
-- it as well as by the paper's own turn on the board, so that it follows the paper (owner, 28/11).
local DRAWN = {
    AfficheAerienGrande = 0.2, PrimeAerienGrande = 0.6, AfficheDemonisteGrande = -0.6, PrimeDemonisteGrande = -0.6,
    PrimeElfeSangGrande = 0.2, AfficheHumainGrande = -1.2, PrimeHumainGrande = -1.2, AfficheMortVivantGrande = -0.8,
    PrimeMortVivantGrande = -0.8, AfficheRoublardGrande = -0.2, PrimeRoublardGrande = -0.2, AfficheTaurenGrande = -0.6,
    PrimeTaurenGrande = -0.6, PapierOrcGrand = -0.2, PapierHumainLarge = -0.4, PapierTaurenLarge = -1.4,
    -- Measured on the right edge of the silhouette (01/12), the edge that best gives the values above.
    AfficheOrcGrande = -0.6, PrimeOrcGrande = -0.6, AfficheTrollGrande = -0.4, PrimeTrollGrande = -0.4,
}
-- Every piece of a poster is first laid out straight, written down here (its middle, its size),
-- then the whole poster turns at once (owner, 28/11: "tu crées l'affiche, et ensuite tu fais une
-- rotation avec elle"): each piece moves around the paper's middle and turns by the same angle. The
-- game cannot turn a frame, only its pictures and its words: the portrait moves with the paper and
-- stays upright as a frame; its picture and rim turn.
local function lay(c, region, x, y, w, h, upright)
    c.laid[#c.laid + 1] = { region = region, x = x + w / 2, y = y + h / 2, w = w, h = h, upright = upright }
end
local function spin(c, w, h, degrees)
    local a = math.rad(degrees)
    for _, piece in ipairs(c.laid) do
        -- Each line keeps its whole field: a field cut to the line's measured length was too short in
        -- game, measured before the book's font was there (owner, 29/11: "Souvenir : capt...").
        local region, x, pw = piece.region, piece.x, piece.w
        local dx, dy = turned(x - w / 2, piece.y - h / 2, degrees)
        if region.GetStringWidth then region.fitWidth = math.max(1, math.floor(pw + 0.5)) end
        region:ClearAllPoints()
        region:SetPoint("CENTER", c, "CENTER", math.floor(dx + 0.5), -math.floor(dy + 0.5))
        region:SetSize(math.max(1, math.floor(pw + 0.5)), math.max(1, math.floor(piece.h + 0.5)))
        if not piece.upright then GL.Safe(region.SetRotation, region, -a) end
    end
    -- The portrait: its picture and its frame turn on the portrait's own middle.
    for _, art in ipairs({ c.face.raceIcon, c.face.portraitRim, c.face.portraitBack }) do
        if art then GL.Safe(art.SetRotation, art, -a) end
    end
end
-- A poster's words measured again, in the font really shown.
local function refitCard(c)
    for _, label in ipairs({ c.kicker, c.ribbonWord, c.amount, c.owner, c.lines[1], c.lines[2], c.lines[3], c.lines[4] }) do
        UI.fitOneLine(label)
    end
    if c.titleArgs then fitName(c.title, unpack(c.titleArgs)) end
end
-- Lays one poster out: tall (the page's richest) or wide; first: the guild's richest of all.
local function layCard(c, o, spot, faction, first)
    local gold = total(o) > 0
    local texture, zone, ratio = paperOf(o, spot.tall, faction, gold)
    local w = spot.tall and math.floor(spot.h * ratio + 0.5) or spot.w
    local h = spot.tall and spot.h or math.floor(spot.w / ratio + 0.5)
    c:SetSize(w, h)
    local e = math.floor(math.max(w, h) * 0.05 + 0.5)
    c.paper:SetTexture(texture)
    c.paper:ClearAllPoints()
    c.paper:SetPoint("TOPLEFT", -e, e)
    c.paper:SetPoint("BOTTOMRIGHT", e, -e)
    turn(c.paper, w, h, e, spot.turn, spot.mirror)
    -- A notice without gold on a gold-only paper of the board: a paler, plainer paper.
    local plainBoard = not gold and texture:find("Primes\\Papier", 1, true)
    -- The enemies' tall papers are paler than the board's: warmed, the richest never looks the poorest
    -- (design critique, 28/11).
    local warm = spot.tall and not plainBoard
    c.paper:SetVertexColor(plainBoard and 0.93 or 1, plainBoard and 0.88 or warm and 0.93 or 1, plainBoard and 0.78 or warm and 0.80 or 1, 1)
    c.light:SetTexture(texture)
    c.light:SetAllPoints(c.paper)
    turn(c.light, w, h, e, spot.turn, spot.mirror)
    local name = texture:match("([^\\]+)$")
    local drawn = DRAWN[name] or 0
    local most = spot.tall and 2.5 or 1.5
    local angle = math.max(-most, math.min(most, spot.turn + (spot.mirror and -drawn or drawn)))
    c.laid = {}
    local x0, y0 = zone[1] * w, zone[2] * h
    local iw, ih = w * (1 - zone[1] - zone[3]), h * (1 - zone[2] - zone[4])
    local bottom = y0 + ih
    -- The nails: one or two, of the board's and the posters' own, by the bounty; on the paper,
    -- under its top edge, clear of the curled corners, and where the turned paper really is.
    local seed = hash(tostring(o.id))
    local two = spot.tall or seed % 3 ~= 0
    for i, pin in ipairs(c.pins) do
        local nail = NAILS[(seed + i * 3) % #NAILS + 1]
        local file = nail:sub(1, 1) == "*" and wanted() .. nail:sub(2) or BOARD .. nail
        local ratioPin = RATIO[nail] or GL.Art and GL.Art.WantedRatio and GL.Art.WantedRatio[nail:sub(2)] or 0.8
        local size = math.floor(math.max(17, w * 0.075) + 0.5)
        pin:SetTexture(file)
        local px = two and (i == 1 and -0.37 or 0.37) * w or (seed % 7 - 3) * 2
        local py = -h / 2 + math.max(9, h * (spot.tall and (first and gold and 0.1 or 0.05) or 0.07))
        lay(c, pin, w / 2 + px - size * ratioPin / 2, h / 2 + py - size / 2, size * ratioPin, size, true)
        if two or i == 1 then pin:Show() else pin:Hide() end
    end
    -- The guild's richest bounty wears its red cartouche on the paper's top edge.
    if first and gold then
        local rw = w * 0.78
        local rh = rw / RATIO.CartoucheRouge
        c.ribbon:SetTexCoord(2 / 512, 510 / 512, 2 / 128, 126 / 128)
        lay(c, c.ribbon, (w - rw) / 2, -rh * 0.35, rw, rh)
        UI.journalFont(c.ribbonWord, "GameFontNormalLarge", 14)
        c.ribbonWord:SetText(L("Plus forte prime"))
        lay(c, c.ribbonWord, (w - rw) / 2 + 17, -rh * 0.35 + (rh - 18) / 2, rw - 34, 18)
        c.ribbon:Show()
        c.ribbonWord:Show()
    else
        c.ribbon:Hide()
        c.ribbonWord:Hide()
    end
    local big = spot.tall
    c.kicker:SetText(L("RECHERCHÉ"))
    UI.journalFont(c.kicker, "GameFontNormalLarge", big and 14 or 12)
    local kw = math.min(iw * (big and 0.62 or 0.42), (GL.Safe(c.kicker.GetStringWidth, c.kicker) or 60) + 34)
    -- A wide paper keeps its height for its lines: a thinner mark there.
    local kh = kw / RATIO.MarqueRecherche * (big and 1.25 or 0.8)
    local ky = y0 + (big and ih * 0.02 or 0)
    lay(c, c.mark, x0 + (iw - kw) / 2, ky, kw, kh)
    lay(c, c.kicker, x0 + (iw - kw) / 2 + 6, ky, kw - 12, kh)
    local tY = ky + kh + 2
    local tH = big and ih * 0.13 or ih * 0.13
    c.title.fitWidth = iw
    c.title:SetSize(iw, tH)
    -- The tall one's name on one line down to 18 (its field holds one line of 26), then on two.
    c.titleArgs = { UI.plain(o.name), big and 26 or 18, big and 18 or nil }
    fitName(c.title, unpack(c.titleArgs))
    lay(c, c.title, x0, tY, iw, tH)
    local ownerH = big and 16 or 15
    if big then
        local side = iw * 0.40
        local fy = tY + tH + ih * 0.015
        lay(c, c.face, x0 + (iw - side) / 2, fy, side, side, true)
        local cy = fy + side + ih * 0.03
        local cw = iw * 1.08
        local ch = cw / RATIO.CartoucheOr
        lay(c, c.cartouche, x0 - iw * 0.04, cy, cw, ch)
        UI.journalFont(c.amount, "GameFontNormalLarge", 21)
        lay(c, c.amount, x0 - iw * 0.04 + cw * 0.1, cy, cw * 0.8, ch)
        local ly = cy + ch + ih * 0.03
        local step = math.min(ih * 0.07, (bottom - ownerH - 6 - ly) / 4)
        for i = 1, 4 do
            local y = ly + (i - 1) * step
            local isz = step * 0.7
            local iwid, iht = isz * math.min(1.3, ICON_RATIO[i]), isz * math.min(1.3, ICON_RATIO[i]) / ICON_RATIO[i]
            lay(c, c.icons[i], x0 + iw * 0.07 - iwid / 2, y + (step - iht) / 2, iwid, iht)
            UI.journalFont(c.lines[i], "GameFontHighlight", 13)
            lay(c, c.lines[i], x0 + iw * 0.15, y, iw * 0.88, step)
        end
        local oy = ly + 4 * step + 4
        lay(c, c.ownerRule, x0 + iw * 0.1, oy, iw * 0.8, 1)
        UI.journalFont(c.owner, "GameFontHighlight", 12, true)
        lay(c, c.owner, x0, oy + 2, iw, ownerH)
    else
        local side = ih * 0.44
        local fy = tY + tH + ih * 0.02
        local rx = x0 + iw * 0.03 + side + iw * 0.05
        local rw = x0 + iw - rx
        local ch = math.min(ih * 0.16, rw / RATIO.CartoucheOr)
        local cw = ch * RATIO.CartoucheOr
        local cy = fy - ih * 0.02
        lay(c, c.cartouche, rx + (rw - cw) / 2, cy, cw, ch)
        UI.journalFont(c.amount, "GameFontNormalLarge", 16)
        lay(c, c.amount, rx + (rw - cw) / 2 + cw * 0.09, cy, cw * 0.82, ch)
        -- The four lines and the signature end inside the printed frame (owner, 28/11: the
        -- signature ran over it).
        local ly = cy + ch + ih * 0.01
        local step = (bottom - ownerH - 2 - ly) / 4
        for i = 1, 4 do
            local y = ly + (i - 1) * step
            local isz = step * 0.72
            local iwid, iht = isz * math.min(1.3, ICON_RATIO[i]), isz * math.min(1.3, ICON_RATIO[i]) / ICON_RATIO[i]
            lay(c, c.icons[i], rx + 8 - iwid / 2, y + (step - iht) / 2, iwid, iht)
            UI.journalFont(c.lines[i], "GameFontHighlight", 12)
            lay(c, c.lines[i], rx + 20, y, rw - 20, step)
        end
        -- The portrait in the middle of the column it faces, the amount's top to the last line's foot
        -- (owner, 29/11: it hung under the name once "Fiche" was gone).
        local columnTop, columnFoot = cy, bottom - ownerH - 2
        local faceY = math.max(fy, columnTop + (columnFoot - columnTop - side) / 2)
        lay(c, c.face, x0 + iw * 0.03, faceY, side, side, true)
        UI.journalFont(c.owner, "GameFontHighlight", 12, true)
        lay(c, c.ownerRule, rx + rw * 0.1, bottom - ownerH - 1, rw * 0.8, 1)
        lay(c, c.owner, rx, bottom - ownerH, rw, ownerH)
    end
    local pot = total(o)
    -- A bounty in gold whose amount is still to type, in the new bounty's preview.
    c.amount:SetText(gold and L("Prime · %s"):format(money(pot)) or o.goldToCome and L("Prime · %s"):format("?") or L("Avis sans or"))
    GL.Safe(c.cartouche.SetDesaturated, c.cartouche, not gold)
    GL.PaintBookPortrait(c.face, contact(o.target) or { guid = o.target, fullName = o.name })
    for i, line in ipairs(cardLines(o)) do c.lines[i]:SetText(line) end
    local none = not o.souvenir or o.souvenir == "none"
    c.lines[4]:SetTextColor(unpack(none and t.inkMuted or t.ink))
    c.owner:SetText(L("par %s"):format(UI.plain(who(o.owner))))
    spin(c, w, h, angle)
    c.refit = refitCard
    refitCard(c)
    if C_Timer and C_Timer.After and not c.refitting then
        c.refitting = true
        C_Timer.After(0.3, function()
            c.refitting = nil
            refitCard(c)
        end)
    end
end
-- The board of a page: the richest tall on the left, the two others wide on the right, the second
-- over the third's top and the first's edge. Turns and nudges come from the bounties, so a page
-- looks the same every time it opens.
local SPOTS = {
    { tall = true, x = 44, y = 112, h = 360, turn = -1.8 },
    { x = 282, y = 90, w = 330, turn = 1.4 },
    { x = 268, y = 270, w = 338, turn = -1.1, mirror = true },
}
local function paintCards(list)
    local faction = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string") == "Horde" and "Horde" or "Alliance"
    for i = 1, CARDS do
        local c, o = f.cards[i], list[f.offset + i]
        c.entry = o
        if o then
            local spot = SPOTS[i]
            local seed = hash(tostring(o.id))
            local nudge = { tall = spot.tall, h = spot.h, w = spot.w, mirror = spot.mirror,
                turn = spot.turn + (seed % 5 - 2) * 0.25 }
            layCard(c, o, nudge, faction, f.offset == 0 and i == 1)
            c.at = { spot.x + (seed % 7 - 3), -(spot.y + (seed % 5 - 2)) }
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f.list, "TOPLEFT", c.at[1], c.at[2])
            -- The first paper of the page lies over the others, the second over the third.
            GL.Safe(c.SetFrameLevel, c, (GL.Safe(f.list.GetFrameLevel, f.list) or 1) + 2 + (CARDS - i) * 6)
            c:Show()
        else
            c:Hide()
        end
    end
end
-- The new bounty's preview: a piece of the board and the poster on it, as the guild will see it.
local function makePreview(form)
    local board=CreateFrame("Frame",nil,form)
    board:SetPoint("TOPLEFT",362,-78)
    board:SetSize(276,374)
    board.wood=board:CreateTexture(nil,"BACKGROUND")
    board.wood:SetAllPoints()
    board.wood:SetTexture(BOARD.."Bois")
    board.wood:SetTexCoord(.2,.6,.1,.9)
    board.edge=board:CreateTexture(nil,"BACKGROUND",nil,-1)
    board.edge:SetPoint("TOPLEFT",-1,1)
    board.edge:SetPoint("BOTTOMRIGHT",1,-1)
    board.edge:SetColorTexture(.31,.20,.10,1)
    board.wood:SetDrawLayer("BACKGROUND",1)
    board.title=text(board,0,8,276,20,14,{.98,.90,.70},L("Aperçu sur le tableau"))
    UI.journalFont(board.title,"GameFontNormalLarge",14)
    board.title:SetJustifyH("CENTER")
    UI.oneLine(board.title)
    board.hint=text(board,10,30,256,16,11,{.85,.76,.58},L("Ainsi la verront les membres de la guilde."))
    board.hint:SetJustifyH("CENTER")
    UI.oneLine(board.hint)
    board.card=makeCard(CreateFrame("Frame",nil,board))
    -- Only a look: a click on the preview does nothing.
    board.card:SetScript("OnClick",nil)
    board.card.face:SetScript("OnClick",nil)
    -- Where it will go: the richest of a page shows tall, on the left.
    board.place=text(board,14,300,248,60,11,{.80,.70,.52},L("Sur le tableau, la prime la plus riche de chaque page s’affiche en grand, à gauche."))
    GL.Safe(board.place.SetWordWrap,board.place,true)
    GL.Safe(board.place.SetJustifyV,board.place,"TOP")
    form.preview=board
    -- The gold and the victories show on the poster as they are typed.
    for _,field in ipairs({form.gold,form.quota}) do
        field:SetScript("OnTextChanged",function()
            if paintPreview then paintPreview() end
            if f.target then f.form.publish:SetEnabled(formReady()) end
        end)
    end
    -- The rules in words, under the poster, on the board itself (a text of the form would lie under the wood).
    form.rules:Hide()
    form.rules=text(board,14,226,248,62,12,{.95,.86,.66})
    GL.Safe(form.rules.SetWordWrap,form.rules,true)
    GL.Safe(form.rules.SetJustifyV,form.rules,"TOP")
end
paintPreview=function()
    local form=f and f.form
    local board=form and form.preview
    if not board or not f.draft then return end
    local me=mine()
    local gold=f.draft.kind=="gold" and copper(form.gold:GetText() or "") or 0
    local o={ id="preview", target=f.target and f.target.guid or "", name=f.target and (f.target.fullName or f.target.name) or L("Aucune cible choisie"),
        owner=me, pot=gold>0 and { [me or "me"]=gold } or {}, quota=tonumber(form.quota:GetText()) or 1, group=f.draft.group,
        goldToCome=f.draft.kind=="gold" and gold==0,
        split=f.draft.split, souvenir=f.draft.souvenir, expires=GL.Now()+7*86400, note=form.note:GetText() }
    local faction=GL.Clean(GL.Safe(UnitFactionGroup,"player"),"string")=="Horde" and "Horde" or "Alliance"
    local c=board.card
    layCard(c,o,{ w=330, turn=-1.2 },faction,false)
    c:SetScale(.82)
    c:ClearAllPoints()
    c:SetPoint("TOP",board,"TOP",0,-72)
    GL.Safe(c.SetFrameLevel,c,(GL.Safe(board.GetFrameLevel,board) or 1)+3)
    c:Show()
end
refresh=function()
    if not f or not f:IsShown() then return end
    UI.paintStains(f,(f.creating and "create" or f.tab or "")..":"..tostring(f.selected or ""))
    local creating=f.creating==true
    local choosing=creating and f.choosing
    local query=f.search:GetText():lower()
    local list,selected={},nil
    if choosing then
        list=filteredContacts(query)
    elseif not creating then
        local me,pinned=mine(),pins()
        local counts={all=0,done=0,expired=0,withdrawn=0}
        f.closureCounts=counts
        for _,o in pairs(currentOrders()) do
            local a=f.tab=="history" and account(o,me)
            if (a or isOpen(o)) and (f.role=="all" or f.role=="hunted" and a and a.hunted or f.role=="issued" and o.owner==me)
                and passFilter(o,f.filterKey,me,pinned,a) and (f.kind=="all" or kindOf(o)==f.kind)
                and (f.group=="all" or o.group==f.group) and o.name:lower():find(query,1,true) then
                local closed=a and closureOf(o)
                if a then
                    counts.all=counts.all+1
                    counts[closed]=(counts[closed] or 0)+1
                end
                if not a or f.closure=="all" or closed==f.closure then list[#list+1]=o end
            end
        end
        local contracts=f.tab=="active"
        table.sort(list,function(x,y)
            -- The bounties to hunt: the most gold first, then the latest (owner, 28/11).
            if contracts and total(x)~=total(y) then return total(x)>total(y) end
            local xt,yt=(x.winner and x.winner.time) or x.at,(y.winner and y.winner.time) or y.at
            if xt~=yt then return xt>yt end
            return x.id>y.id
        end)
        local per=contracts and CARDS or historySize
        for index,o in ipairs(list) do
            if o.id==f.selected then
                selected=o
                if f.reveal and (index<=f.offset or index>f.offset+per) then
                    f.offset=math.floor((index-1)/per)*per
                end
                break
            end
        end
        f.reveal=nil
        if f.viewing and f.selected and not selected then
            f.viewing=nil
            message(L("Le contrat que vous lisiez a changé : il n’est plus dans cette liste."))
        end
        selected=selected or list[1]
        if not selected or f.selected~=selected.id then f.editing=nil end
        f.selected=selected and selected.id
        if not selected then f.viewing=nil end
    end
    f.order=not creating and selected or nil
    local cards=not creating and f.tab=="active"
    local per=cards and CARDS or choosing and pageSize or historySize
    local onBoard=cards and not choosing
    -- The history's archives (ChatGPT's mockup, 29/11): tabs by closure, papers, a note at the foot.
    local archives=not creating and f.tab=="history" and not f.viewing
    visible(f.board,onBoard)
    visible(f.iron,onBoard)
    for _,o in ipairs(f.ornaments) do visible(o,onBoard) end
    visible(f.lead,not onBoard and not archives)
    visible(f.footnote,archives)
    for _,b in ipairs(f.closureTabs) do visible(b,archives) end
    if archives then
        local counts=f.closureCounts or {}
        for _,b in ipairs(f.closureTabs) do
            b:SetText(L("%s · %d"):format(b.word,counts[b.value] or 0))
            b.paint(f.closure==b.value)
        end
    end
    -- The kit's sunken field in the archives; the field's own skin elsewhere.
    for _,part in ipairs(f.search.skinParts or {}) do visible(part,not archives) end
    f.searchSkin.show(archives)
    f.glass:SetTexture(archives and HISTORY.."Loupe" or "Interface\\Common\\UI-Searchbox-Icon")
    f.glass:SetSize(archives and 16 or 14,archives and 16 or 14)
    visible(f.searchDark,onBoard)
    for _,a in ipairs(f.arrows) do visible(a,onBoard) end
    -- Dark controls on the wood, parchment ones on the paper pages.
    for _,b in ipairs({f.viewCycle,f.openFilters}) do
        b.paper=not onBoard
        if b.shadow then visible(b.shadow,not onBoard) end
    end
    -- The page's arrows, dark on the wood.
    f.prev.arrowTextureName="JournalReference"..(onBoard and "Dark" or "").."ArrowLeft"
    f.next.arrowTextureName="JournalReference"..(onBoard and "Dark" or "").."ArrowRight"
    f.prev.paper,f.next.paper=not onBoard,not onBoard
    UI.selectButton(f.prev,false)
    UI.selectButton(f.next,false)
    f.search:SetTextColor(unpack(onBoard and t.paper or t.ink))
    f.placeholder:SetTextColor(unpack(onBoard and t.muted or t.inkMuted))
    f.glass:SetVertexColor(unpack(onBoard and {.85,.74,.52,1} or archives and {1,1,1,1} or {.30,.19,.10,1}))
    f.heading:ClearAllPoints()
    f.search:ClearAllPoints()
    f.viewCycle:ClearAllPoints()
    f.openFilters:ClearAllPoints()
    f.prev:ClearAllPoints()
    f.next:ClearAllPoints()
    f.page:ClearAllPoints()
    if onBoard then
        f.heading:SetPoint("TOP",f.list,"TOP",0,-8)
        f.heading:SetWidth(420)
        f.heading:SetHeight(34)
        f.heading:SetJustifyH("CENTER")
        f.heading:SetTextColor(.98,.90,.70)
        UI.journalFont(f.heading,"GameFontNormalLarge",28)
        local half=math.floor(math.min(420,(GL.Safe(f.heading.GetStringWidth,f.heading) or 260))/2+0.5)
        f.ornaments[1]:ClearAllPoints()
        f.ornaments[1]:SetPoint("RIGHT",f.list,"TOP",-half-10,-26)
        f.ornaments[2]:ClearAllPoints()
        f.ornaments[2]:SetPoint("LEFT",f.list,"TOP",half+10,-26)
        -- Across the board, between its iron posts (owner, 28/11).
        f.search:SetPoint("TOPLEFT",44,-48)
        f.search:SetWidth(302)
        f.viewCycle:SetPoint("TOPLEFT",354,-48)
        f.viewCycle:SetWidth(140)
        f.openFilters:SetPoint("TOPLEFT",502,-48)
        f.openFilters:SetWidth(118)
        f.prev:SetPoint("TOPLEFT",230,-474)
        f.next:SetPoint("TOPLEFT",402,-474)
        f.page:SetPoint("TOPLEFT",262,-480)
        f.page:SetTextColor(.95,.86,.66)
        UI.journalFont(f.page,"GameFontHighlight",15)
    elseif archives then
        f.heading:SetPoint("TOP",f.list,"TOP",0,-12)
        f.heading:SetWidth(420)
        f.heading:SetHeight(32)
        f.heading:SetJustifyH("CENTER")
        f.heading:SetTextColor(unpack(t.ink))
        UI.journalFont(f.heading,"GameFontNormalLarge",26)
        f.search:SetPoint("TOPLEFT",26,-50)
        f.search:SetWidth(444)
        f.openFilters:SetPoint("TOPLEFT",478,-50)
        f.openFilters:SetWidth(160)
        f.prev:SetPoint("TOPLEFT",120,-464)
        f.next:SetPoint("TOPLEFT",496,-464)
        f.page:SetPoint("TOPLEFT",262,-470)
        f.page:SetTextColor(unpack(t.inkMuted))
        UI.journalFont(f.page,"GameFontHighlight",12)
    else
        f.heading:SetPoint("TOPLEFT",26,-18)
        f.heading:SetWidth(600)
        f.heading:SetHeight(30)
        f.heading:SetJustifyH("LEFT")
        f.heading:SetTextColor(unpack(t.ink))
        UI.journalFont(f.heading,"GameFontNormalLarge",21)
        f.search:SetPoint("TOPLEFT",26,-72)
        f.search:SetWidth(236)
        f.viewCycle:SetPoint("TOPLEFT",266,-72)
        f.viewCycle:SetWidth(200)
        f.openFilters:SetPoint("TOPLEFT",470,-72)
        f.openFilters:SetWidth(168)
        f.prev:SetPoint("TOPLEFT",214,-464)
        f.next:SetPoint("TOPLEFT",402,-464)
        f.page:SetPoint("TOPLEFT",262,-470)
        f.page:SetTextColor(unpack(t.inkMuted))
        UI.journalFont(f.page,"GameFontHighlight",12)
    end
    -- Contracts and archives turn by whole pages, including the last incomplete page.
    f.offset=choosing and math.max(0,math.min(f.offset,#list-pageSize))
        or math.max(0,math.min(f.offset,math.floor(math.max(0,#list-1)/per)*per))
    f.count=#list
    local listing=choosing or not creating and not f.viewing
    visible(f.list,listing)
    visible(f.form,creating and not choosing)
    UI.selectButton(f.activeTab,not creating and f.tab=="active")
    UI.selectButton(f.historyTab,not creating and f.tab=="history")
    UI.selectButton(f.new,creating)
    f.heading:SetText(choosing and L("Choisir la cible") or f.tab=="history" and L("Historique des primes") or L("Primes de la guilde"))
    f.lead:SetText(choosing and L("Les adversaires de votre carnet. Un clic choisit la cible.")
        or f.tab=="history" and L("Un clic ouvre le contrat, le portrait la fiche du joueur.")
        or L("Cliquez sur un contrat pour l’ouvrir, sur un portrait pour la fiche du joueur."))
    visible(f.viewCycle,not choosing and not archives)
    visible(f.openFilters,not choosing and not archives)
    visible(f.archiveFilters,archives)
    if not choosing then
        for _,entry in ipairs(filterLists[f.tab]) do
            if entry[1]==f.filterKey then f.viewCycle:SetText(L("%s · %d"):format(entry[2],#list)) end
        end
        UI.selectButton(f.viewCycle,f.filterKey~="all")
        local active=(f.role~="all" and 1 or 0)+(f.kind~="all" and 1 or 0)+(f.group~="all" and 1 or 0)
            +(archives and f.filterKey~="all" and 1 or 0)
        f.openFilters:SetText(active>0 and (L("Filtres").." · "..active) or L("Filtres"))
        f.archiveFilters:SetText(f.openFilters:GetText())
        UI.selectButton(f.openFilters,active>0)
    end
    if cards and listing then paintCards(list) else
        for _,c in ipairs(f.cards) do
            c.entry=nil
            c:Hide()
        end
    end
    local ledger=listing and not cards and not choosing and f.tab=="history"
    visible(f.ledgerBand,ledger)
    for _,h in ipairs(f.ledgerHeads) do visible(h,ledger) end
    for i,row in ipairs(f.rows) do
        local e=listing and not cards and i<=per and list[i+f.offset]
        row.entry=e or nil
        visible(row,e~=nil and e~=false)
        -- The register sits under its heads; the other lists start higher.
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT",26,-((ledger and 140 or 108)+(i-1)*(ledger and 74 or 56)))
        row:SetHeight(ledger and 70 or 54)
        row.ledger=ledger
        -- One sheet (ChatGPT's kit v2): a rule between two archives; the contract last opened lit
        -- by the kit's glow, its gold edge drawn in it, and the chevron.
        local mark=ledger and e and e.id==f.opened
        row.mark=mark
        visible(row.chevron,mark)
        visible(row.glow,mark)
        row.glow:SetAlpha(1)
        visible(row.rule,ledger)
        row.badgeBack:Hide()
        if ledger then row.selected:Hide() end
        UI.journalFont(row.title,"GameFontNormalLarge",ledger and 17 or 15)
        UI.journalFont(row.meta,"GameFontHighlight",ledger and 13 or 12)
        row.paper:Hide()
        visible(row.line,not ledger)
        row.statusIcon:Hide()
        row.payment:Hide()
        row.coin:Hide()
        row.badge:SetTexture(GL.Art and GL.Art.GuildLabel)
        row.badge:SetTexCoord(2/128,126/128,2/32,30/32)
        row.badge:SetVertexColor(1,1,1)
        row.badge:SetAlpha(1)
        row.badgeWord:SetTextColor(1,.94,.82)
        UI.journalFont(row.badgeWord,"GameFontNormalLarge",11)
        row.hover:SetColorTexture(.57,.39,.18,ledger and 0 or .16)
        row.raceIcon:ClearAllPoints()
        row.raceIcon:SetPoint("TOPLEFT",ledger and 12 or 2,ledger and -11 or -7)
        row.raceIcon:SetSize(ledger and 48 or 40,ledger and 48 or 40)
        row.face:SetSize(ledger and 50 or 42,ledger and 50 or 42)
        row.classIcon:ClearAllPoints()
        row.classIcon:SetPoint("TOPLEFT",ledger and 46 or 28,ledger and -45 or -33)
        row.face:ClearAllPoints()
        row.face:SetPoint("TOPLEFT",row.raceIcon,"TOPLEFT",-1,1)
        for _,piece in ipairs({row.title,row.meta}) do
            piece:ClearAllPoints()
            piece:SetPoint("TOPLEFT",ledger and 72 or 54,ledger and (piece==row.title and -11 or -37) or (piece==row.title and -7 or -29))
            piece:SetWidth(ledger and 244 or (piece==row.title and 300 or 320))
        end
        -- Right-aligned at the row's end in the register and in the list of targets (clear of the label).
        local wide=ledger or choosing
        row.amount:ClearAllPoints()
        -- The archives' amount ends where its coin starts, clear of the paper's curled corner.
        -- Clear of the stamp too: a long amount shrinks rather than touching it.
        row.amount:SetPoint("TOPLEFT",ledger and 466 or wide and 470 or 380,ledger and -22 or choosing and -19 or -14)
        row.amount:SetWidth(ledger and 96 or wide and 138 or 126)
        visible(row.when,false)
        visible(row.badge,ledger)
        visible(row.badgeWord,ledger)
        visible(row.face,ledger)
        if e then
            local a=not choosing and f.tab=="history" and account(e,mine())
            local gold=a and a.remaining>0
            visible(row.stars,gold and not ledger)
            visible(row.gold,gold and not ledger)
            local id=choosing and e.guid or e.target
            local r=choosing and e or contact(id) or {guid=id,fullName=e.name}
            GL.PaintBookPortrait(row,r)
            row.title:SetText(UI.plain(e.fullName or e.name))
            local _,class,_,level=targetInfo(r)
            if choosing then
                row.meta:SetText((level and (L("Niv. ")..level.." · ") or "")..UI.plain(class))
                -- What you lived with them, and whether the guild already hunts them: a target with a
                -- bounty open cannot be chosen again (it was refused only at "Publier").
                local pvp=r.pvp or {}
                local deaths,kills=pvp.deaths or 0,pvp.kills or 0
                row.amount:SetText((deaths==1 and L("%d mort") or L("%d morts")):format(deaths).." · "
                    ..(kills==1 and L("%d victoire") or L("%d victoires")):format(kills))
                row.amount:SetTextColor(unpack(t.inkMuted))
                UI.journalFont(row.amount,"GameFontHighlight",12)
                local open=B.OpenFor(id)~=nil
                row.open=open
                visible(row.badge,open)
                visible(row.badgeWord,open)
                if open then
                    row.badgeWord:SetText(L("Prime ouverte"))
                    row.badge:ClearAllPoints()
                    row.badge:SetPoint("LEFT",row,"TOPLEFT",318,-27)
                    row.badge:SetSize(112,22)
                    row.badge:SetVertexColor(.62,.16,.12)
                    row.badgeWord:ClearAllPoints()
                    row.badgeWord:SetPoint("CENTER",row.badge,"CENTER",0,0)
                    row.badgeWord:SetSize(102,20)
                end
                row:SetEnabled(not open)
                row:SetAlpha(open and .55 or 1)
            elseif a then
                -- Contract closure and money settlement are separate facts, on separate lines.
                local final=e.winner or e.priorWinner
                -- A bounty withdrawn or expired ended when it did, never on its deadline still to come.
                local ended=final and final.time or e.endedAt or (e.expires and e.expires<=GL.Now() and e.expires) or e.at
                row.when:SetText(ended and GL.Safe(date,"%d/%m/%y",ended) or "—")
                row.meta:SetText(a.role.." · "..row.when:GetText())
                local state=settledOf(e,a)
                local closed=e.supersededBy and "superseded" or e.state
                local words={expired=L("Expirée"),withdrawn=L("Annulée"),superseded=L("Prime remplacée"),claimed=L("À confirmer")}
                local label=words[closed] or (final and L("Terminée")) or states[closed] or ""
                local completed=final and not words[closed]
                local ink=completed and {.30,.37,.18} or {.40,.25,.12}
                local payment=closed=="claimed" and L("En attente du commanditaire") or e.winner and a.status~=label and a.status or ""
                row.badge:SetTexture(HISTORY.."TamponPlein")
                row.badge:SetTexCoord(0,1,0,1)
                row.badge:ClearAllPoints()
                row.badge:SetPoint("TOPLEFT",322,payment~="" and -10 or -20)
                row.badge:SetSize(136,30)
                row.badge:SetVertexColor(unpack(ink))
                row.badge:SetAlpha(1)
                row.badgeBack:ClearAllPoints()
                row.badgeBack:SetPoint("CENTER",row.badge,"CENTER",0,0)
                row.badgeBack:SetVertexColor(unpack(ink))
                row.badgeBack:Show()
                local symbol=completed and "MarqueCoche" or (closed=="expired" or closed=="claimed") and "MarqueSablier" or "MarqueCroix"
                row.statusIcon:SetTexture(HISTORY..symbol)
                row.statusIcon:SetVertexColor(unpack(ink))
                row.statusIcon:ClearAllPoints()
                row.statusIcon:SetPoint("LEFT",row.badge,"LEFT",11,0)
                row.statusIcon:Show()
                row.badgeWord:ClearAllPoints()
                row.badgeWord:SetPoint("LEFT",row.badge,"LEFT",30,0)
                row.badgeWord:SetSize(98,20)
                row.badgeWord:SetTextColor(unpack(ink))
                UI.journalFont(row.badgeWord,"GameFontNormalLarge",14)
                row.badgeWord:SetText(label)
                row.payment:SetText(payment)
                row.payment:SetTextColor(unpack(t.inkMuted))
                row.payment:ClearAllPoints()
                row.payment:SetPoint("TOP",row.badge,"BOTTOM",0,-1)
                row.payment:SetSize(136,16)
                visible(row.payment,payment~="")
                row.amount:SetText(total(e)>0 and money(total(e)) or L("Sans or"))
                row.amount:SetTextColor(unpack((state=="gone" or state=="done") and t.inkMuted or t.ink))
                UI.journalFont(row.amount,"GameFontHighlight",17)
                -- ponytail: one denomination marker; the plain amount retains every nonzero unit.
                local pot=total(e)
                row.coin:SetTexture(HISTORY..(pot>=10000 and "PieceOr" or pot>=100 and "PieceArgent" or "PieceCuivre"))
                visible(row.coin,pot>0)
            else
                local parts={L("%d/%d victoires"):format(B.Progress(e),e.quota or 1),groupNames[e.group] or groupNames.party,
                    L("échéance %s"):format(GL.Safe(date,"%d/%m",e.expires) or "—")}
                row.meta:SetText(table.concat(parts," · "))
                row.amount:SetText(total(e)>0 and money(total(e)) or L("Avis"))
            end
            -- In the register, the portrait opens the sheet; the button stays for the other lists.
            visible(row.sheet,not choosing and not ledger)
            if not ledger and not choosing then
                row.amount:SetTextColor(unpack(t.red))
                UI.journalFont(row.amount,"GameFontHighlight",17)
            end
            if not choosing then
                row:SetEnabled(true)
                row:SetAlpha(1)
            end
            if not ledger then visible(row.selected,choosing and f.target and f.target.guid==id) end
        end
    end
    f.prev:SetEnabled(f.offset>0)
    f.next:SetEnabled(f.offset+per<#list)
    visible(f.prev,listing and #list>per)
    visible(f.next,listing and #list>per)
    f.page:SetText(listing and #list>0 and L("%d–%d sur %d"):format(f.offset+1,math.min(f.offset+per,#list),#list) or "")
    local archived=archives and listing
    for i,fl in ipairs(f.fleurons) do visible(fl,archived and (i<=2 or f.page:GetText()~="")) end
    if archived then
        local half=math.min(210,UI.measure(f.heading)/2)
        f.fleurons[1]:ClearAllPoints()
        f.fleurons[1]:SetPoint("RIGHT",f.list,"TOP",-half-10,-29)
        f.fleurons[2]:ClearAllPoints()
        f.fleurons[2]:SetPoint("LEFT",f.list,"TOP",half+10,-29)
        local count=math.min(70,UI.measure(f.page)/2)
        f.fleurons[3]:ClearAllPoints()
        f.fleurons[3]:SetPoint("RIGHT",f.list,"TOPLEFT",332-count-8,-479)
        f.fleurons[4]:ClearAllPoints()
        f.fleurons[4]:SetPoint("LEFT",f.list,"TOPLEFT",332+count+8,-479)
    end
    f.empty:SetText(listing and #list==0 and (query~="" and L("Aucun résultat pour cette recherche.")
        or choosing and L("Aucun adversaire identifié. Ciblez un adversaire en jeu.")
        or f.tab=="active" and not GL.Safe(GetGuildInfo,"player") and L("Rejoignez une guilde pour utiliser les primes.")
        or L("Aucune prime dans cette sélection.")) or "")
    if f.filters:IsShown() then
        for _,group in ipairs(f.filterGroups) do
            local current=f[group.field]
            for _,choice in ipairs(group.choices) do UI.selectButton(choice,choice.value==current) end
            for _,entry in ipairs(group.entries) do
                if entry[1]==current then group.caption:SetText(group.title.." : "..entry[2]) end
            end
            for _,choice in ipairs(group.choices) do visible(choice,not group.history or f.tab=="history") end
            visible(group.caption,not group.history or f.tab=="history")
            visible(group.rule,not group.history or f.tab=="history")
        end
        -- No empty band where the history's own group is hidden: the panel ends under its last group.
        local tall=f.tab=="history" and 392 or 198
        f.filters:SetHeight(tall)
        -- Under "Filtres" wherever it stands: higher in the history, over its tabs.
        f.filters:ClearAllPoints()
        f.filters:SetPoint("TOPLEFT",355,archives and -80 or -102)
        f.filters.clear:ClearAllPoints()
        f.filters.clear:SetPoint("TOPLEFT",143,-(tall-32))
        f.filters.close:ClearAllPoints()
        f.filters.close:SetPoint("TOPLEFT",211,-(tall-32))
    end
    paintTally()
    if not creating then renderDetail(selected) else f.detail:Hide() end
end

-- The book: the narrow format of Relations and Guilde. Left, the two lists, "Nouvelle prime" and
-- the key figures. Right, the page: the list, a bounty, or the creation.
local function build()
    f=UI.bookWindow("GrudgeLedgerBounties", "Grudge Ledger", true)
    f.tab,f.filterKey,f.role,f.kind,f.group,f.offset="active","all","all","all","all",0
    f.closure="all"
    GL.SetupBookNavigation(f,"bounties")
    local function entry(title,y,fn,icon)
        local b=UI.button(f,title,38,-y,168,fn,true,nil,icon)
        b:SetHeight(30)
        return b
    end
    f.activeTab=entry(L("À chasser"),158,function() chooseTab("active") end,"a-chasser")
    f.historyTab=entry(L("Historique"),194,function() chooseTab("history") end,"historique")
    f.new=entry(L("Nouvelle prime"),244,function() startForm(nil) end,"nouvelle-prime")
    -- The key figures, drawn like those of the player sheet and of Relations.
    f.keyHeading=text(f,40,300,166,18,12,t.brass,L("Chiffres clés"))
    -- Above "Archives", the kit's gold rule with its diamond (ChatGPT's kit v2).
    f.keySeparator=f:CreateTexture(nil,"ARTWORK")
    f.keySeparator:SetTexture(HISTORY.."SeparateurArchives")
    f.keySeparator:SetPoint("TOPLEFT",50,-286)
    f.keySeparator:SetSize(146,9)
    f.keySeparator:Hide()
    UI.journalFont(f.keyHeading,"GameFontNormalLarge",12)
    f.tally={}
    for i=1,6 do
        local cell=CreateFrame("Button",nil,f)
        cell:SetPoint("TOPLEFT",40,-320-(i-1)*22)
        cell:SetSize(166,20)
        cell.mark=cell:CreateTexture(nil,"ARTWORK")
        cell.mark:SetSize(18,18)
        cell.mark:SetPoint("LEFT",1,0)
        cell.mark:Hide()
        cell.label=UI.label(cell,"",nil,0,-1,100)
        cell.label:SetHeight(18)
        GL.Safe(cell.label.SetJustifyV,cell.label,"MIDDLE")
        GL.Safe(cell.label.SetWordWrap,cell.label,false)
        UI.journalFont(cell.label,"GameFontHighlight",11)
        UI.oneLine(cell.label)
        cell.label:SetTextColor(unpack(t.brass))
        cell.value=UI.label(cell,"",nil,96,-1,70)
        cell.value:SetHeight(18)
        GL.Safe(cell.value.SetJustifyV,cell.value,"MIDDLE")
        GL.Safe(cell.value.SetWordWrap,cell.value,false)
        UI.journalFont(cell.value,"GameFontNormalLarge",12)
        cell.value:SetJustifyH("RIGHT")
        UI.oneLine(cell.value)
        local rule=cell:CreateTexture(nil,"BACKGROUND")
        rule:SetPoint("BOTTOMLEFT")
        rule:SetSize(166,1)
        rule:SetColorTexture(.55,.40,.20,.30)
        local hover=cell:CreateTexture(nil,"HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(.91,.77,.48,.10)
        cell:SetScript("OnClick",function(self)
            chooseTab(self.tab)
            f.filterKey=self.view
            f.closure=self.closure or "all"
            refresh()
        end)
        f.tally[i]=cell
    end
    local host=CreateFrame("Frame",nil,f)
    host:SetPoint("TOPLEFT",240,-152)
    host:SetSize(664,510)
    f.host=host
    -- The list page, with the Journal's three controls: search, the list with its count, "Filtres".
    local list=CreateFrame("Frame",nil,host)
    f.list=list
    list:SetAllPoints(host)
    f.heading=text(list,26,18,600,30,21,t.ink)
    UI.journalFont(f.heading,"GameFontNormalLarge",21)
    f.lead=text(list,26,48,612,20,13,t.inkMuted)
    f.search=input(list,26,72,236,64,true)
    f.search:SetTextInsets(28,6,3,3)
    f.glass=f.search:CreateTexture(nil,"OVERLAY")
    f.glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    f.glass:SetSize(14,14)
    f.glass:SetPoint("LEFT",8,-1)
    f.glass:SetVertexColor(.30,.19,.10,1)
    f.placeholder=text(f.search,28,6,200,19,12,t.inkMuted,L("Rechercher une cible…"))
    f.placeholder:SetAlpha(.75)
    f.viewCycle=button(list,"",266,72,200,function()
        local views=filterLists[f.tab]
        for i,v in ipairs(views) do
            if v[1]==f.filterKey then
                f.filterKey=views[i%#views+1][1]
                break
            end
        end
        f.offset,f.selected,f.editing=0,nil,nil
        refresh()
    end)
    f.filter=f.viewCycle
    f.openFilters=button(list,L("Filtres"),470,72,168,function()
        if f.filters:IsShown() then
            f.filters:Hide()
        else
            f.filters:Show()
            f.filters:Raise()
            refresh()
        end
    end)
    f.rows={}
    for i=1,pageSize do
        local row=CreateFrame("Button",nil,list)
        row:SetPoint("TOPLEFT",26,-(108+(i-1)*56))
        row:SetSize(612,54)
        row.paper=row:CreateTexture(nil,"BACKGROUND",nil,-1)
        row.paper:SetPoint("TOPLEFT",-8,2)
        row.paper:SetSize(628,78.5)
        row.selected=row:CreateTexture(nil,"BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(.57,.39,.18,.22)
        row.gold=row:CreateTexture(nil,"BORDER")
        row.gold:SetAllPoints()
        row.gold:SetColorTexture(.91,.61,.08,.18)
        row.stars=goldStars(row,370,8,13)
        local line=row:CreateTexture(nil,"BORDER")
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)
        line:SetColorTexture(.49,.32,.13,.32)
        row.line=line
        local hover=row:CreateTexture(nil,"HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(.57,.39,.18,.16)
        row:SetHighlightTexture(hover)
        row.hover=hover
        row.raceIcon=row:CreateTexture(nil,"ARTWORK")
        row.raceIcon:SetPoint("TOPLEFT",2,-7)
        row.raceIcon:SetSize(40,40)
        row.classIcon=row:CreateTexture(nil,"OVERLAY")
        row.classIcon:SetPoint("TOPLEFT",28,-33)
        row.classIcon:SetSize(15,15)
        row.title=text(row,54,7,300,22,15,t.ink)
        GL.Safe(row.title.SetWordWrap,row.title,false)
        UI.oneLine(row.title)
        row.meta=text(row,54,29,320,18,12,t.inkMuted)
        GL.Safe(row.meta.SetWordWrap,row.meta,false)
        UI.oneLine(row.meta)
        row.amount=text(row,380,14,126,24,17,t.red)
        row.amount:SetJustifyH("RIGHT")
        UI.oneLine(row.amount)
        -- Paper archives: date, contract stamp, then the actual payment state if it differs.
        row.when=text(row,4,26,62,18,11,t.inkMuted)
        UI.oneLine(row.when)
        row.badge=row:CreateTexture(nil,"ARTWORK")
        row.badge:SetTexture(GL.Art and GL.Art.GuildLabel)
        row.badge:SetTexCoord(2/128,126/128,2/32,30/32)
        row.badgeWord=text(row,0,0,140,20,11,{1,.94,.82})
        UI.journalFont(row.badgeWord,"GameFontNormalLarge",11)
        row.badgeWord:SetJustifyH("CENTER")
        GL.Safe(row.badgeWord.SetJustifyV,row.badgeWord,"MIDDLE")
        UI.oneLine(row.badgeWord)
        row.statusIcon=row:CreateTexture(nil,"OVERLAY")
        row.statusIcon:SetPoint("TOPLEFT",333,-27)
        row.statusIcon:SetSize(16,16)
        -- The stamp's faint fill, tinted with its ink (the kit: never at full opacity).
        row.badgeBack=row:CreateTexture(nil,"BORDER")
        row.badgeBack:SetTexture(HISTORY.."TamponFond")
        row.badgeBack:SetSize(128,22)
        row.badgeBack:SetAlpha(.10)
        row.badgeBack:Hide()
        row.payment=text(row,322,43,136,16,11,t.inkMuted)
        row.payment:SetJustifyH("CENTER")
        UI.oneLine(row.payment)
        row.coin=row:CreateTexture(nil,"ARTWORK")
        row.coin:SetPoint("TOPLEFT",566,-25)
        row.coin:SetSize(18,18)
        -- The way into the contract: on the one last opened, and under the pointer (mockup, 29/11).
        row.chevron=row:CreateTexture(nil,"ARTWORK")
        row.chevron:SetTexture(HISTORY.."ChevronLigne")
        row.chevron:SetPoint("TOPLEFT",594,-27)
        row.chevron:SetSize(8,16)
        row.chevron:SetVertexColor(.38,.24,.12)
        row.chevron:Hide()
        -- The kit's glow behind the row chosen; half of it under the pointer.
        row.glow=row:CreateTexture(nil,"BACKGROUND",nil,1)
        row.glow:SetTexture(HISTORY.."LigneChoisie")
        row.glow:SetAllPoints()
        row.glow:Hide()
        -- The rule under each archive, on the line between two of them.
        row.rule=row:CreateTexture(nil,"BORDER")
        row.rule:SetTexture(HISTORY.."FiletLigne")
        row.rule:SetPoint("TOPLEFT",0,-68)
        row.rule:SetSize(612,8)
        row.rule:Hide()
        row:HookScript("OnEnter",function(self)
            if not (self.ledger and self.entry) then return end
            self.chevron:Show()
            if not self.mark then
                self.glow:SetAlpha(.5)
                self.glow:Show()
            end
        end)
        row:HookScript("OnLeave",function(self)
            if not (self.ledger and self.entry) or self.mark then return end
            self.chevron:Hide()
            self.glow:Hide()
        end)
        row.face=CreateFrame("Button",nil,row)
        row.face:SetSize(42,42)
        row.face:SetScript("OnClick",function()
            local e=row.entry
            if e and e.target then showDossier(e.target,e.name) end
        end)
        row.sheet=button(row,L("Fiche"),516,13,96,function()
            local e=row.entry
            if e then showDossier(e.target,e.name) end
        end,true)
        row:SetScript("OnClick",function(self)
            if not self.entry then return end
            if f.creating then
                if self.open then return end
                setTarget(self.entry)
                f.choosing=nil
                syncOptions()
                message()
                refresh()
            else
                selectOrder(self.entry.id)
            end
        end)
        f.rows[i]=row
    end
    -- Column heads stay outside the sheets, so each archive keeps a quiet writing area.
    f.ledgerBand=list:CreateTexture(nil,"BORDER")
    f.ledgerBand:SetPoint("TOPLEFT",26,-116)
    f.ledgerBand:SetSize(612,20)
    f.ledgerBand:SetTexture(HISTORY.."BandeEntetes")
    f.ledgerHeads={}
    local heads={{L("Cible et rôle"),10,300},{L("État du contrat"),322,136},{L("Prime annoncée"),440,144}}
    for i,head in ipairs(heads) do
        local h=text(list,26+head[2],118,head[3],16,13,t.ink,head[1])
        UI.journalFont(h,"GameFontNormalLarge",13)
        if i==2 then h:SetJustifyH("CENTER") end
        if i==3 then h:SetJustifyH("RIGHT") end
        UI.oneLine(h)
        f.ledgerHeads[i]=h
    end
    f.empty=text(list,26,144,612,60,14,t.inkMuted)
    -- The tabs by closure (ChatGPT's mockup and kit v2): bevelled dividers, the chosen one lighter,
    -- underlined in red; the word and its count stay the game's text, in every language.
    local function drawn(b,w)
        b:SetSize(w,26)
        b.caption=text(b,6,1,w-12,24,13,t.ink)
        b.caption:SetJustifyH("CENTER")
        GL.Safe(b.caption.SetJustifyV,b.caption,"MIDDLE")
        UI.journalFont(b.caption,"GameFontNormalLarge",13)
        UI.oneLine(b.caption)
        function b:SetText(value) self.caption:SetText(value) end
        function b:GetText() return self.caption:GetText() end
        return b
    end
    f.closureTabs={}
    for i,v in ipairs({{"all",L("Tous")},{"done",L("Terminées")},{"expired",L("Expirées")},{"withdrawn",L("Annulées")}}) do
        local b=drawn(CreateFrame("Button",nil,list),150)
        b:SetPoint("TOPLEFT",26+(i-1)*154,-84)
        b.rest=slices(b,"OngletRepos",512,26)
        b.chosen=slices(b,"OngletChoisi",512,26,1)
        b.underline=b:CreateTexture(nil,"ARTWORK")
        b.underline:SetTexture(HISTORY.."OngletSouligne")
        b.underline:SetPoint("BOTTOM",0,2)
        b.underline:SetSize(122,4)
        b.value,b.word=v[1],v[2]
        function b.paint(on)
            b.on=on
            b.rest.show(not on)
            b.chosen.show(on)
            b.chosen.alpha(1)
            visible(b.underline,on)
            b.caption:SetTextColor(unpack(on and t.ink or t.inkMuted))
        end
        b:SetScript("OnClick",function()
            f.closure=v[1]
            f.offset,f.selected,f.editing=0,nil,nil
            refresh()
        end)
        b:SetScript("OnEnter",function(self)
            if self.on then return end
            self.chosen.alpha(.5)
            self.chosen.show(true)
        end)
        b:SetScript("OnLeave",function(self) if not self.on then self.chosen.show(false) end end)
        b.paint(i==1)
        f.closureTabs[i]=b
    end
    -- "Filtres" in the archives: the kit's field as its face, the funnel, the small triangle.
    f.archiveFilters=drawn(CreateFrame("Button",nil,list),160)
    f.archiveFilters:SetPoint("TOPLEFT",478,-50)
    f.archiveFilters.face=slices(f.archiveFilters,"ChampRecherche",1024,26)
    f.archiveFilters.face.show(true)
    f.archiveFilters.caption:ClearAllPoints()
    f.archiveFilters.caption:SetPoint("CENTER",4,0)
    f.archiveFilters.caption:SetSize(104,24)
    for _,piece in ipairs({{"Entonnoir",15,"LEFT",16},{"TriangleBas",10,"RIGHT",-14}}) do
        local icon=f.archiveFilters:CreateTexture(nil,"ARTWORK")
        icon:SetTexture(HISTORY..piece[1])
        icon:SetSize(piece[2],piece[2])
        icon:SetPoint(piece[3],piece[4],0)
    end
    f.archiveFilters:SetScript("OnClick",function()
        local open=f.openFilters:GetScript("OnClick")
        if open then open(f.openFilters,"LeftButton") end
    end)
    f.archiveFilters:SetScript("OnEnter",function(self) self.face.tint(.93,.90,.84) end)
    f.archiveFilters:SetScript("OnLeave",function(self) self.face.tint(1,1,1) end)
    f.archiveFilters:Hide()
    -- The kit's sunken field behind the search, in the archives.
    f.searchSkin=slices(f.search,"ChampRecherche",1024,28)
    -- What the amount is, and what a click opens, at the foot of the archives.
    f.footnote=text(list,26,436,612,28,11,t.inkMuted,
        L("Le montant indiqué est la prime annoncée.").." "..L("Un clic ouvre le contrat, le portrait la fiche du joueur."))
    UI.journalFont(f.footnote,"GameFontHighlight",11,true)
    f.footnote:SetJustifyH("CENTER")
    GL.Safe(f.footnote.SetWordWrap,f.footnote,true)
    -- The guild journal's fleurons, beside the title and the page count of the archives.
    f.fleurons={}
    for i,art in ipairs({{"FleuronTitreGauche",52,10},{"FleuronTitreDroit",52,10},{"FleuronPageGauche",74,9},{"FleuronPageDroit",74,9}}) do
        local fl=list:CreateTexture(nil,"ARTWORK")
        fl:SetTexture(HISTORY..art[1])
        fl:SetSize(art[2],art[3])
        fl:Hide()
        f.fleurons[i]=fl
    end
    -- The board (owner's kit, 28/11): dark wood over the whole page, the iron posts on it, the
    -- title between its two gold strokes. Shown with the bounties to hunt only.
    f.board=list:CreateTexture(nil,"BACKGROUND",nil,-2)
    f.board:SetTexture(BOARD.."Bois")
    f.board:SetPoint("TOPLEFT",-20,7)
    f.board:SetPoint("BOTTOMRIGHT",35,-12)
    f.iron=list:CreateTexture(nil,"BORDER",nil,1)
    f.iron:SetTexture(BOARD.."CadreFer")
    f.iron:SetAllPoints(f.board)
    -- The board's dark skin for the search, over its parchment one, and the gold arrows of the choices.
    f.searchDark=f.search:CreateTexture(nil,"BACKGROUND",nil,4)
    f.searchDark:SetAllPoints()
    f.searchDark:SetTexture(media.."JournalReferenceField")
    f.arrows={}
    for i,b in ipairs({f.viewCycle,f.openFilters}) do
        local a=b:CreateTexture(nil,"OVERLAY",nil,2)
        a:SetTexture((GL.Art and GL.Art.Wanted or "").."Chevron")
        a:SetSize(12,7)
        a:SetPoint("RIGHT",-11,-1)
        f.arrows[i]=a
    end
    f.ornaments={}
    for i=1,2 do
        local o=list:CreateTexture(nil,"ARTWORK")
        o:SetTexture(BOARD.."Ornements")
        -- Each half of the drawing on its side of the title, whatever the title's length.
        o:SetTexCoord(i==1 and 2/1024 or 0.58,i==1 and 0.42 or 1022/1024,2/32,30/32)
        o:SetSize(128,8)
        f.ornaments[i]=o
    end
    f.cards={}
    -- Each paper on a board of its own: they may overlap (owner, 28/11), each stays one target.
    for i=1,CARDS do f.cards[i]=makeCard(CreateFrame("Frame",nil,list)) end
    local function shift(n)
        f.offset=math.max(0,f.offset+n)
        refresh()
    end
    local function step() return f.creating and pageSize or f.tab=="active" and CARDS or historySize end
    f.prev=button(list,"‹",214,464,48,function() shift(-step()) end,true)
    f.next=button(list,"›",402,464,48,function() shift(step()) end,true)
    f.page=text(list,262,470,140,18,12,t.inkMuted)
    f.page:SetJustifyH("CENTER")
    -- The panel of filters, drawn like the Journal's: a caption per group, two columns, then Effacer
    -- and Fermer.
    f.filters=CreateFrame("Frame",nil,list)
    f.filters:SetPoint("TOPLEFT",355,-102)
    f.filters:SetSize(283,280)
    f.filters:EnableMouse(true)
    f.filters:SetFrameStrata("FULLSCREEN_DIALOG")
    GL.Safe(f.filters.SetFrameLevel,f.filters,(GL.Safe(list.GetFrameLevel,list) or 1)+20)
    local shade=f.filters:CreateTexture(nil,"BACKGROUND",nil,-8)
    shade:SetTexture(media.."JournalButtonShadow")
    shade:SetPoint("TOPLEFT",-6,4)
    shade:SetPoint("BOTTOMRIGHT",8,-10)
    shade:SetAlpha(.6)
    UI.surface(f.filters,{.49,.32,.13,1})
    local sheet=f.filters:CreateTexture(nil,"BACKGROUND",nil,1)
    sheet:SetPoint("TOPLEFT",1,-1)
    sheet:SetPoint("BOTTOMRIGHT",-1,1)
    sheet:SetTexture(media.."JournalPaper")
    sheet:SetVertexColor(1,.95,.86,1)
    f.filterGroups={}
    local function group(field,title,entries,y,history)
        local g={field=field,title=title,entries=entries,history=history,choices={}}
        g.caption=UI.label(f.filters,"",nil,10,-y,263)
        UI.journalFont(g.caption,"GameFontNormalLarge",12)
        g.caption:SetTextColor(unpack(t.ink))
        g.rule=f.filters:CreateTexture(nil,"ARTWORK")
        g.rule:SetPoint("TOPLEFT",10,-y-16)
        g.rule:SetSize(263,1)
        g.rule:SetColorTexture(.49,.32,.13,.35)
        for i,entry in ipairs(entries) do
            local value=entry[1]
            local c=UI.button(f.filters,entry[2],8+((i-1)%2)*135,-(y+20)-math.floor((i-1)/2)*28,133,function()
                f[field]=value
                f.offset,f.selected,f.editing=0,nil,nil
                refresh()
            end,true,true)
            c.value=value
            g.choices[i]=c
        end
        f.filterGroups[#f.filterGroups+1]=g
        return g
    end
    f.filterKinds=group("kind",L("Type"),{{"all",L("Tout")},{"gold",L("Prime en or")},{"free",L("Avis de recherche")}},8)
    f.filterHunts=group("group",L("Chasse"),{{"all",L("Toutes")},{"solo",L("Hors groupe")},{"party",L("Groupe autorisé")}},90)
    f.roles={}
    local roles=group("role",L("Mon rôle"),{{"all",L("Tous les rôles")},{"hunted",L("Chasseur")},{"issued",L("Commanditaire")}},172,true)
    f.roles.all,f.roles.hunted,f.roles.issued=roles.choices[1],roles.choices[2],roles.choices[3]
    f.filterPayments=group("filterKey",L("Règlement"),filterLists.history,254,true)
    f.filters.clear=UI.button(f.filters,L("Effacer"),143,-248,65,function()
        f.role,f.kind,f.group,f.filterKey,f.offset,f.selected=  "all","all","all","all",0,nil
        resetList()
        refresh()
    end,nil,true)
    f.filters.close=UI.button(f.filters,L("Fermer"),211,-248,65,function() f.filters:Hide() end,nil,true)
    f.filters:Hide()
    makeForm(host)
    makePreview(f.form)
    makeDetail(host)
    f.feedback=text(f,252,649,640,21,12,t.ink)
    f.search:SetScript("OnTextChanged",function(self)
        local typed=self:GetText()
        visible(f.placeholder,typed=="")
        if typed==(f.typed or "") then return end
        f.typed=typed
        f.offset=0
        f.viewing=nil
        -- Typing closes the panel of filters; "Effacer" empties the search and keeps it open.
        if self:GetText()~="" then f.filters:Hide() end
        refresh()
    end)
    f:HookScript("OnHide",function()
        f.filters:Hide()
        f.search:ClearFocus()
    end)
    f:RegisterEvent("PLAYER_GUILD_UPDATE")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:SetScript("OnEvent",function(_,event)
        -- The player you target heads the list of "Choisir la cible", and only there.
        if event=="PLAYER_TARGET_CHANGED" and not (f.choosing and f:IsShown()) then return end
        f.cachedOrders=nil
        f.dirty=true
    end)
    local elapsed=0
    f:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+(dt or 0)
        if not f.dirty and elapsed<1 then return end
        elapsed=0
        if f.dirty or (f.nextExpiry and GL.Now()>f.nextExpiry) then
            f.dirty,f.cachedOrders,f.nextExpiry=nil,nil,nil
            refresh()
        end
    end)
end

function GL.OpenBounties(guid,mode)
    if not f then build() end
    GL.ShowBookPage(f)
    f.cachedOrders=nil
    chooseTab("active")
    if mode=="due" or mode=="incoming" then
        chooseTab("history")
        f.filterKey=mode
        refresh()
        return f
    end
    if mode=="create" then
        local r=contact(guid)
        if guid and not r then
            local live=GL.Identity("target")
            if live and live.guid==guid then r=live end
        end
        startForm(r,r and r.guid)
    elseif guid then
        for _,o in pairs(currentOrders()) do
            if o.target==guid and isOpen(o) then
                selectOrder(o.id)
                return f
            end
        end
        chooseTab("history")
        local recent
        for _,o in pairs(currentOrders()) do
            if o.target==guid and (not recent or o.at>recent.at or o.at==recent.at and o.id>recent.id) then recent=o end
        end
        if recent then
            selectOrder(recent.id)
            return f
        end
        chooseTab("active")
        message(L("Aucune prime pour ce joueur."))
    end
    return f
end

-- Payments (0.58.2): whoever owes gold for a bounty and whoever is owed it are told when it
-- happens, with a banner and the sound of coins, and reminded at login in the chat. A paid share
-- is told too. Worked out again a few seconds after the guild's bounties change.
local owedSeen, owingSeen
-- The gold not yet sent to you at your last check, kept per character in GL.db.bountyPaymentWatch:
-- a payer who sends it while you are offline is told at the next login (0.58.4). The mail itself is
-- only counted as received at your mailbox. Read once, before the first check of the session
-- writes over it.
local offlineBase
local function watched(me)
    if type(GL.db.bountyPaymentWatch)~="table" then GL.db.bountyPaymentWatch={} end
    local w=GL.db.bountyPaymentWatch
    if type(w[me])~="table" then w[me]={} end
    return w[me]
end
-- The form for one or for several; the caller fills it (review 0.58.5: "many" holds two values).
local function plural(n,one,many) return n==1 and one or many end
-- Between your login and its reminder, the guild's catch-up arrives in batches: it is not news.
-- After a /reload the reminder is told in the chat only, without banner or coins.
local loginPending,waitingLogin,reloaded=false,false,false
local function ledger()
    local me=mine()
    local dues,incomes={},{}
    -- No guild space for a moment (roster not arrived): nothing is known, not "nothing is due".
    if not me or not B.GuildScope() or not B.IsMember(me) then return nil end
    -- (B.History returns the orders and their next expiry: only the first counts here.)
    local active=B.List()
    local closed=B.History()
    -- A won bounty can be in both lists: each one counts once.
    local counted={}
    for _,list in ipairs({active,closed}) do
        for id,o in pairs(list) do
            if (o.winner or o.priorWinner) and not o.supersededBy and not counted[id] then
                counted[id]=true
                for _,h in ipairs(members(o)) do
                    -- A hunter gone from the guild cannot be paid by mail: no reminder for it.
                    local due=h~=me and B.IsMember(h) and B.Due(o,me,h) or 0
                    if due>0 then
                        local entry=dues[id] or {o=o,amount=0,hunters={}}
                        dues[id]=entry
                        entry.amount=entry.amount+due
                        entry.hunters[#entry.hunters+1]=h
                    end
                    if h==me then
                        for payer in pairs(o.pot) do
                            local unsent,waiting=B.Payment(o,payer,me)
                            if payer~=me and waiting>0 then
                                local entry=incomes[id] or {o=o,amount=0,unsent=0,payers=0}
                                incomes[id]=entry
                                entry.amount=entry.amount+waiting
                                entry.unsent=entry.unsent+unsent
                                entry.payers=entry.payers+1
                            end
                        end
                    end
                end
            end
        end
    end
    return dues,incomes,counted
end
local function coins()
    local sounds=SOUNDKIT or {}
    local sound=sounds.LOOT_WINDOW_COIN_SOUND or sounds.IG_BACKPACK_COIN_SELECT
    if sound and GL.Settings and GL.Settings().sounds then GL.Safe(PlaySound,sound,"Master") end
end
local function total(entries)
    local sum,count=0,0
    for _,entry in pairs(entries) do
        sum=sum+entry.amount
        count=count+1
    end
    return sum,count
end
function GL.BountyPaymentsCheck(first)
    if not GL.db then return end
    if first then loginPending=true end
    local dues,incomes,known=ledger()
    -- No guild yet: the login reminder waits for the next check that can read it.
    if not dues then return end
    first=loginPending
    local me=mine()
    if offlineBase==nil then
        offlineBase={}
        for id,amount in pairs(watched(me)) do
            if type(id)=="string" and type(amount)=="number" then offlineBase[id]=amount end
        end
    end
    local owe,count=total(dues)
    GL.bountyDue={amount=owe,count=count,text=money(owe)}
    if GL.PaintBountyReminder then GL.PaintBountyReminder() end
    if first or not owedSeen or waitingLogin then
        -- At login: one line in the chat for each side, nothing when nothing is due.
        if first then
            loginPending,waitingLogin=false,false
            local loud=not reloaded
            local owing=total(incomes)
            -- Sent while you were away: the gold not yet sent dropped on a contract still known.
            local received,paidCount=0,0
            if offlineBase then
                for id,amount in pairs(offlineBase) do
                    local now=incomes[id] and incomes[id].unsent or 0
                    if known[id] and now<amount then
                        received=received+amount-now
                        paidCount=paidCount+1
                    end
                end
                offlineBase=false
            end
            if received>0 then
                local note=plural(paidCount,
                    L("Pendant votre absence, %s vous ont été envoyés pour une prime. Le courrier vous attend à la boîte aux lettres."),
                    L("Pendant votre absence, %s vous ont été envoyés pour %d primes. Les courriers vous attendent à la boîte aux lettres."))
                    :format(money(received),paidCount)
                GL.Print(note)
                if loud and GL.ShowStoryBanner then
                    GL.ShowStoryBanner("bounty:received","friend",L("Paiement envoyé"),L("Primes"),note,
                        L("Clic : la prime  •  clic droit : fermer"),function() GL.OpenBounties(nil,"incoming") end,"wanted",nil,nil,{amount=received})
                end
                if loud then coins() end
            end
            if owe>0 then
                local line=L("Primes à régler : vous devez %s. À une boîte aux lettres, le bouton « Régler la prime » prépare chaque courrier.")
                GL.Print(line:format(money(owe)))
                local note=plural(count,L("Vous devez %s pour une prime. Une boîte aux lettres prépare le courrier."),
                    L("Vous devez %s pour %d primes. Une boîte aux lettres prépare les courriers.")):format(money(owe),count)
                local function show()
                    if not GL.ShowStoryBanner then return end
                    GL.ShowStoryBanner("bounty:due","warning",L("Prime à régler"),L("Primes"),note,
                        L("Clic : la prime  •  clic droit : fermer"),function() GL.OpenBounties(nil,"due") end,"wanted",nil,nil,{amount=owe})
                end
                -- One banner at a time: the gold sent to you first, what you owe a few seconds later.
                if loud and received>0 and C_Timer and C_Timer.After then C_Timer.After(8,show) elseif loud then show() end
                if loud and received==0 then coins() end
            end
            if owing>0 then GL.Print(L("Primes à recevoir : %s vous sont dus."):format(money(owing))) end
        end
    else
        for id,entry in pairs(dues) do
            local before=owedSeen[id]
            if not before or entry.amount>before.amount then
                local hunter=UI.plain(who(entry.hunters[1]))
                local note=L("%s a remporté la prime. Vous lui devez %s : une boîte aux lettres prépare le courrier."):format(hunter,money(entry.amount))
                if #entry.hunters>1 then note=L("%d chasseurs ont remporté la prime. Vous leur devez %s : une boîte aux lettres prépare les courriers.")
                    :format(#entry.hunters,money(entry.amount)) end
                if GL.ShowStoryBanner then
                    GL.ShowStoryBanner(entry.o.target and ("guid:"..entry.o.target) or id,"warning",L("Prime à régler"),UI.plain(entry.o.name),note,
                        L("Clic : la prime  •  clic droit : fermer"),function() GL.OpenBounties(entry.o.target,"view") end,"wanted",
                        nil,nil,{amount=entry.amount})
                end
                coins()
            end
        end
        for id,entry in pairs(incomes) do
            if not owingSeen[id] then
                if GL.ShowStoryBanner then
                    GL.ShowStoryBanner(entry.o.target and ("guid:"..entry.o.target) or id,"friend",L("Prime remportée"),UI.plain(entry.o.name),
                        L("La guilde vous doit %s. Le courrier arrivera dans votre boîte aux lettres."):format(money(entry.amount)),
                        L("Clic : la prime  •  clic droit : fermer"),function() GL.OpenBounties(entry.o.target,"view") end,"wanted",
                        nil,nil,{amount=entry.amount})
                end
                coins()
            end
        end
        for id,entry in pairs(owingSeen) do
            -- Only a contract still known and still the same: a replaced one was not paid.
            local now=incomes[id]
            if known[id] and (not now or now.amount<entry.amount) then
                GL.Print(L("Paiement reçu pour la prime sur %s."):format(UI.plain(entry.o.name)))
                -- Told now: the login check does not tell it again.
                if offlineBase then offlineBase[id]=nil end
            elseif known[id] and now and offlineBase==false and now.unsent<(entry.unsent or 0) then
                -- Sent to you now (after the login check, which tells what was sent while you were away).
                local note=L("De l’or vous a été envoyé pour la prime sur %s. Le courrier vous attend à la boîte aux lettres.")
                    :format(UI.plain(entry.o.name))
                GL.Print(note)
                if GL.ShowStoryBanner then
                    GL.ShowStoryBanner(entry.o.target and ("guid:"..entry.o.target) or id,"friend",L("Paiement envoyé"),UI.plain(entry.o.name),note,
                        L("Clic : la prime  •  clic droit : fermer"),function() GL.OpenBounties(entry.o.target,"view") end,"wanted",
                        nil,nil,{amount=(entry.unsent or 0)-now.unsent})
                end
                coins()
            end
        end
    end
    owedSeen,owingSeen=dues,incomes
    -- The snapshot the next login compares with.
    local w=watched(me)
    for id in pairs(w) do w[id]=nil end
    for id,entry in pairs(incomes) do if entry.unsent>0 then w[id]=entry.unsent end end
    return dues,incomes
end
local checking=false
GL.On("BOUNTIES_CHANGED",function()
    if checking then return end
    if C_Timer and C_Timer.After then
        checking=true
        C_Timer.After(2,function()
            checking=false
            GL.BountyPaymentsCheck(false)
        end)
    else
        GL.BountyPaymentsCheck(false)
    end
end)
local reminder=CreateFrame("Frame")
reminder:RegisterEvent("PLAYER_LOGIN")
reminder:RegisterEvent("PLAYER_ENTERING_WORLD")
reminder:SetScript("OnEvent",function(_,event,_,reloading)
    if event=="PLAYER_ENTERING_WORLD" then
        if reloading==true then reloaded=true end
        return
    end
    -- A new session: the next check reads what was saved at the end of the last one.
    offlineBase=nil
    -- After the guild's catch-up, so that the reminder counts what arrived while you were away.
    if C_Timer and C_Timer.After then
        waitingLogin=true
        C_Timer.After(20,function()
            GL.BountyPaymentsCheck(true)
            -- Guild not readable yet: once more, later.
            if loginPending then C_Timer.After(40,function() if loginPending then GL.BountyPaymentsCheck(true) end end) end
        end)
    end
end)

-- A burst of sync events repaints the visible panel only once on the next frame.
GL.On("BOUNTIES_CHANGED",function() if f then f.dirty=true end end)
GL.On("DOSSIER_UPDATED",function() if f then f.dirty=true end end)
