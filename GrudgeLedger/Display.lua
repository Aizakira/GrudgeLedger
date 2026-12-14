-- Grudge Ledger: personal markers, memory tooltips and proximity alerts.
-- Nameplate lifecycle/tooltip approach adapted from Worth Remembering by Kyle
-- (GPL-3.0); https://github.com/kk-on-gh/WorthRemembering. No runtime dependency.
local GL = GrudgeLedger
local L = GL.L
local D = {}
GL.Display = D

local styles = {
    friend = { label = "Ami", priority = 1, color = { 0.25, 1, 0.45 }, icon = "Interface\\AddOns\\GrudgeLedger\\Media\\RelationFriend" },
    warning = { label = "Méfiance", priority = 2, color = { 1, 0.6, 0.1 }, icon = "Interface\\AddOns\\GrudgeLedger\\Media\\RelationWarning" },
    enemy = { label = "Ennemi", priority = 3, color = { 1, 0.25, 0.2 }, icon = "Interface\\AddOns\\GrudgeLedger\\Media\\RelationEnemy" },
    neutral = { label = "Neutre", priority = 0, color = { 0.8, 0.8, 0.8 }, icon = "Interface\\AddOns\\GrudgeLedger\\Media\\RelationNeutral" },
}
local visible, markers, lastAlert, pendingNames = {}, {}, {}, {}
local guildBursts = {}
local signals, latestSignal = {}, nil
local toast, previewToast, elapsed = nil, nil, 0
local alert
local guildKiller
local lastSound
local toastHover
local function alertSetting(relation) return relation == "friend" and "friendAlerts" or "enemyAlerts" end

local function activeBounty(identity)
    local order = identity and GL.Bounties and GL.Bounties.OpenFor(identity.guid)
    if order and order.state == "open" then return order end
end

local function isGroupmate(record, unit)
    if unit and (GL.Safe(UnitInParty, unit) == true or type(GL.Safe(UnitInRaid, unit)) == "number") then return true end
    if not record.guid then return false end
    local count = GL.Clean(GL.Safe(GetNumGroupMembers), "number") or 0
    local raid = GL.Safe(IsInRaid) == true
    -- Only a live roster proves membership; group-history tracking may be off.
    for i = 1, count > 0 and (raid and math.min(count, 40) or 4) or 0 do
        if GL.Safe(UnitGUID, (raid and "raid" or "party") .. i) == record.guid then return true end
    end
    return false
end

-- A player only the guild judged is not in your book: the live identity is rebuilt at each look, so
-- the presence is kept for the session, by GUID (audit 01/12: such a friend was a new encounter
-- twice a second, the alert flickered and its sound played every two seconds).
local opinionPresence = {}
local function newFriendEncounter(record, unit)
    if not unit or (not unit:match("^nameplate%d+$") and GL.Safe(UnitIsVisible, unit) ~= true) then return false end
    local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if not me then return false end
    local presence
    if record.key and GL.Get(record.key) == record then
        record.friendPresence = type(record.friendPresence) == "table" and record.friendPresence or {}
        presence = record.friendPresence
    else
        local id = record.guid or record.key
        if not id then return false end
        opinionPresence[id] = opinionPresence[id] or {}
        presence = opinionPresence[id]
    end
    local previous = GL.Clean(presence[me], "number")
    if previous and not (previous >= 0 and previous < math.huge) then previous = nil end
    local now = GL.Now()
    presence[me] = now
    -- Sliding absence, not time since the last popup. A 600-second gap is still
    -- the same encounter; UI reloads and other characters keep separate clocks.
    return not previous or now - previous > 600
end

local function partyWarning(record, unit)
    if not record or not GL.db or GL.Settings().partyWarnings ~= true then return end
    local _, instanceType = GL.Safe(IsInInstance)
    local count = GL.Clean(GL.Safe(GetNumGroupMembers), "number")
    if (instanceType ~= "none" and instanceType ~= "party") or GL.Safe(IsInRaid) ~= false
        or not count or count < 2 or count > 5 or count % 1 ~= 0 then return end
    if not unit or (not unit:match("^nameplate%d+$") and GL.Safe(UnitIsVisible, unit) ~= true) then return end
    local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if not me or record.guid == me or GL.Safe(UnitIsUnit, unit, "player") == true or isGroupmate(record, unit) then return end
    local relation, pvp = GL.Relation(record), record.pvp or {}
    if relation ~= "warning" and relation ~= "enemy" then return end
    local confirmed = (pvp.deaths or 0) + (pvp.aggressions or 0) > 0
    if not confirmed then return end
    local name = GL.Clean(record.fullName or record.name, "string")
    -- Only the name and a fixed summary leave the personal journal, never notes.
    if not name or name == "" or #name > 120 or name:find("[%z\1-\31\127|{}]") then return end
    local now = GL.Clean(GL.Now(), "number")
    if not now or now ~= now or now <= 0 or now == math.huge then return end
    record.partyPresence = type(record.partyPresence) == "table" and record.partyPresence or {}
    local presence = record.partyPresence[me]
    if type(presence) ~= "table" then presence = {} record.partyPresence[me] = presence end
    GL.db.partyWarningLastAttempt = type(GL.db.partyWarningLastAttempt) == "table" and GL.db.partyWarningLastAttempt or {}
    -- Rebase future timestamps after a clock rollback rather than releasing
    -- every cooldown. Each opponent/character stores only two timestamps.
    local function timestamp(value)
        value = GL.Clean(value, "number")
        if value and value >= 0 and value < math.huge then return math.min(value, now) end
    end
    local previous = timestamp(presence.seenAt)
    local attempt = timestamp(presence.attemptAt)
    local globalAttempt = timestamp(GL.db.partyWarningLastAttempt[me])
    presence.seenAt, presence.attemptAt = now, attempt
    GL.db.partyWarningLastAttempt[me] = globalAttempt
    if (previous and now - previous <= 600) or (attempt and now - attempt < 1800)
        or (globalAttempt and now - globalAttempt < 60) then return end
    -- ponytail: no message queue. A crowded encounter never drains a backlog;
    -- failed/unavailable sends can retry only after a genuine new encounter.
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if type(send) ~= "function" then return end
    presence.attemptAt, GL.db.partyWarningLastAttempt[me] = now, now
    local message = L("[Grudge Ledger] Attention, %s : agression PvP enregistrée dans mon journal."):format(name)
    local ok = pcall(send, message, "PARTY")
    if not ok then GL.Debug(L("Avertissement de groupe refusé par le jeu ; aucun nouvel essai pendant cette rencontre.")) end
end

local function guildLabel(record, relation)
    if not record.guild then return nil end
    if GL.RelationSource(record) == "guild" and relation ~= "neutral" then
        return (relation == "friend" and L("Amitié de guilde : %s") or L("Rancune de guilde : %s")):format(record.guild)
    end
    return L("Guilde : %s"):format(record.guild)
end

local function recordNote(record)
    local note = record.notes and record.notes[#record.notes]
    if note and note.text ~= "" then return note.text:gsub("|", "||") end
    local rule = GL.RelationSource(record) == "guild" and GL.GetGuildRule(record)
    if rule and rule.note and rule.note ~= "" then return rule.note:gsub("|", "||") end
end

local function inheritedGuildKey(record)
    local rule = GL.RelationSource(record) == "guild" and GL.GetGuildRule(record)
    return rule and rule.key or nil
end

local function alertTitle(record, relation)
    if GL.RelationSource(record) == "guild" then return guildLabel(record, relation) end
    if GL.RelationSource(record) == "guildmates" then
        local opinion = GL.GuildOpinion(record.guid)
        local count = opinion and opinion.count > 0 and (" · " .. L("%d avis"):format(opinion.count)) or ""
        return L("Avis de la guilde : %s"):format(L(styles[relation].label)) .. count
    end
    return L("%s à proximité"):format(L(styles[relation].label))
end

-- The note as written, kept for the faction's frame (its summary line and its tooltip).
local function noteOf(frame, text)
    frame.noteText = text
    frame.note:SetText(text)
end
local function setTitle(frame, text)
    frame.titleText = text
    frame.title:SetText(text)
end
local function fillToastText(frame, record)
    if frame.banner then
        setTitle(frame, frame.banner.title)
        frame.name:SetText(frame.banner.name)
        noteOf(frame, frame.banner.note)
        return
    end
    if frame.sighting then
        local sight = frame.sighting
        local age = math.max(0, GL.Now() - sight.at)
        setTitle(frame, sight.help and L("Appel à l’aide de %s"):format(sight.member or L("Membre de guilde"))
            or L("Repéré par la guilde · %s"):format(sight.bounty and L("Prime")
            or L(styles[frame.person and frame.person ~= "neutral" and styles[frame.person] and frame.person or frame.relation].label)))
        frame.name:SetText(record and (record.fullName or record.name) or sight.name ~= "" and sight.name or L("Joueur connu"))
        local who = L("Vu par %s · %s"):format(sight.member or L("Membre de guilde"), sight.zone ~= "" and sight.zone or L("lieu inconnu"))
        noteOf(frame, who .. "\n" .. (age < 5 and L("à l'instant") or L("il y a %d s"):format(age))
            .. (frame.sameZone and (" · " .. L("dans votre zone")) or ""))
        return
    end
    if frame.signal then
        local age = math.max(0, GL.Now() - frame.signalAt)
        local title = L("Signal indirect · %s")
        setTitle(frame, title:format(L(styles[frame.relation].label)))
        frame.name:SetText(record.fullName or record.name)
        noteOf(frame, age == 0 and L("%s · à l’instant\nDistance inconnue"):format(L(frame.signal))
            or L("%s · il y a %d s\nDistance inconnue"):format(L(frame.signal), age))
        return
    end
    setTitle(frame, frame.bounty and L("Cible de prime à proximité") or alertTitle(record, frame.relation))
    local name = record.fullName or record.name or L("Joueur connu")
    if record.guild and GL.RelationSource(record) ~= "guild" then name = name .. " <" .. record.guild .. ">" end
    frame.name:SetText(name)
    local hint = frame.bounty and L("Aucune consigne particulière.")
        or L("Déjà rencontré : %s"):format(record.lastZone or L("lieu inconnu"))
    local note = frame.bounty and frame.bounty.note
    -- A wanted player: what the guild offers and who asked, before the issuer's note.
    local price = ""
    if frame.bounty and GL.BountyTotal and GL.BountyMoney then
        local pot = GL.BountyTotal(frame.bounty)
        local issuer = GL.Bounties and GL.Bounties.MemberName and GL.Bounties.MemberName(frame.bounty.owner)
        price = (pot > 0 and L("Récompense : %s"):format(GL.BountyMoney(pot)) or L("Avis de recherche, sans or"))
            .. (issuer and (" · " .. L("demandé par %s"):format(issuer)) or "") .. "\n"
    end
    noteOf(frame, price .. (note and note ~= "" and note:gsub("|", "||") or recordNote(record) or hint))
end
-- ChatGPT's alert kit v4 (owner, 29/11): one banner of 560 x 120 for every alert. The frame says the
-- relation of the player (friend, suspicion, enemy, unknown) or the guild's missive; a badge says it
-- again by its shape, a small shield the faction, a seal the event, an ornament the bounty or the
-- message. Relation, event, bounty and faction stay four things apart: a friend with a bounty is
-- still a friend.
local ART = "Interface\\AddOns\\GrudgeLedger\\Media\\Alerte\\"
local W, H = 560, 120
-- The frames are drawn on 1024 x 256 with a margin: the kit's active rectangle is [8,20,1016,236].
local CROP = { 8 / 1024, 1016 / 1024, 20 / 256, 236 / 256 }
local LOOKS = { friend = "Ami", warning = "Mefiance", enemy = "Ennemi", neutral = "Neutre" }
-- The relation's badge is the sign over the name plates (owner, 29/11: one set of signs everywhere):
-- green heart, orange eye, red broken heart, grey disc. Their colour reads at a glance, and the kit's
-- handshake and triangle stay the seals of a good group and of a call for help.
local BADGES = { friend = styles.friend.icon, warning = styles.warning.icon, enemy = styles.enemy.icon, neutral = styles.neutral.icon }
local SEALS = { revenge = "SceauRevanche", settled = "SceauCompteRegle", group = "SceauBonGroupe", killer = "SceauTueur",
    bounty = "SceauPrime", help = "BadgeEnnemi", targeted = "BadgeEnnemi", casting = "BadgeEnnemi" }
-- What speaks of a threat whoever the player is to you (owner, 29/11 and 03/12): the enemy's frame and colour.
local DANGERS = { killer = true, targeted = true, casting = true }
local EMBLEMS = { gain = "EmblemePrimeGagnee", paid = "EmblemePaiement", due = "EmblemeARegler" }
local INSIGNIAS = { Alliance = "InsigneAlliance", Horde = "InsigneHorde" }
-- The kit's colours for the alert's type line, and for the text.
local TYPE_COLORS = { neutral = { 0.867, 0.757, 0.604 }, friend = { 0.722, 0.812, 0.565 }, warning = { 0.886, 0.714, 0.341 },
    enemy = { 0.933, 0.584, 0.447 } }
local function shown(region, on) if region then if on then region:Show() else region:Hide() end end end
local bannerKinds
local function kindOf(frame)
    if frame.banner then
        if frame.banner.kind then return frame.banner.kind end
        bannerKinds = bannerKinds or { [L("Revanche")] = "revenge", [L("Compte réglé")] = "settled", [L("Bon groupe")] = "group",
            [L("Tueur de guilde")] = "killer", [L("Tueur d’ami")] = "killer", [L("Prime remportée")] = "gain",
            [L("Paiement envoyé")] = "paid", [L("Prime à régler")] = "due" }
        return bannerKinds[frame.banner.title] or "story"
    end
    if frame.sighting then return frame.sighting.help and "help" or "sighting" end
    if frame.signal then return "signal" end
    if frame.bounty then return "bounty" end
    return "nearby"
end
local function money(copper)
    return GL.BountyMoney and GL.BountyMoney(copper) or (math.floor(copper / 10000) .. " " .. L("po"))
end
-- The player's own relation, not the alert's: a bounty makes the alert loud, not the friend an enemy.
local function personOf(frame, record)
    local person = frame.person or (record and GL.Relation(record)) or "neutral"
    return LOOKS[person] and person or "neutral"
end
-- The medallion's face: the game's own portrait when the player is in sight, the one kept in your
-- book, or the kit's unknown face; for gold, the kit's emblem. The frame's own mask cuts it round.
local function paintFace(frame, record, look, emblem)
    local face, guid = frame.portrait, record and GL.Clean(record.guid, "string")
    if frame.portraitMask then
        GL.Safe(frame.portraitMask.SetTexture, frame.portraitMask, ART .. "Masque" .. look, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
    GL.Safe(face.SetTexCoord, face, 0, 1, 0, 1)
    local model = frame.model
    local unit = not emblem and frame.unit or nil
    if unit and (not guid or GL.Safe(UnitGUID, unit) ~= guid) then unit = nil end
    -- The player in sight: their model, alive and moving (owner, 30/11). The still image stays for
    -- the others (seen by the guild, out of sight, an invented player). The alert is refreshed twice a
    -- second: the model is set once per player, or its animation would start over each time.
    -- A name plate's player is in sight by definition: the game does not answer UnitIsVisible for
    -- name plate tokens reliably (owner, 30/11: still faces on every name plate alert).
    local inSight = unit and (unit:match("^nameplate%d+$") or GL.Safe(UnitIsVisible, unit) == true)
    if inSight and model and model.SetUnit then
        if model.guid == guid and model:IsShown() then face:Hide() return end
        -- A model the client has not loaded yet would leave an empty medallion: the still face meanwhile,
        -- and the alert's next refresh tries again (0.64.2).
        if (not IsUnitModelReadyForUI or GL.Safe(IsUnitModelReadyForUI, unit) ~= false) and pcall(model.SetUnit, model, unit) then
            GL.Safe(model.SetPortraitZoom, model, 1)
            model.guid = guid
            model:Show()
            face:Hide()
            return
        end
    end
    if model then model:Hide() model.guid = nil end
    face:Show()
    if emblem then face:SetTexture(ART .. emblem) return end
    if unit and SetPortraitTexture and pcall(SetPortraitTexture, face, unit) then return end
    local native = guid and guid:match("^Player%-%d+%-%x+$")
        and ((type(GrudgeLedgerNativePortraits) == "table" and GrudgeLedgerNativePortraits[guid] == true)
        or (type(GrudgeLedgerPortraitIndex) == "table" and GrudgeLedgerPortraitIndex[guid] == "native"))
    face:SetTexture(native and ("Interface\\AddOns\\GrudgeLedgerPortraits\\" .. guid .. "-native") or (ART .. "PortraitInconnu"))
end
-- Three rows under the name (guild or source, context, summary): what the alert knows, in order; the
-- last line may take the rows left below it. The amount strip keeps the last row for itself.
local ROWS = { 57, 70.5, 83.5 }
local function layRows(frame, items, strip, spell)
    local rows = { frame.guild, frame.context, frame.summary }
    local free = (strip or spell) and 2 or 3
    local n = math.min(#items, free)
    -- Above the strip (from 81) two rows of 12 keep clear of it.
    local tops, step = strip and { 56.5, 68.5, ROWS[3] } or ROWS, strip and 12 or 13
    for i, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 135, -tops[i])
        row:SetJustifyH("LEFT")
        local span = i == n and (free - n + 1) or 1
        row:SetSize(309, step * span)
        GL.Safe(row.SetWordWrap, row, span > 1)
        GL.Safe(row.SetMaxLines, row, span)
        if i <= n then row:SetText(items[i]) row:Show() else row:SetText("") row:Hide() end
    end
    if strip then
        frame.summary:ClearAllPoints()
        frame.summary:SetPoint("TOPLEFT", 140, -ROWS[3] + 1)
        frame.summary:SetSize(300, 15)
        frame.summary:SetJustifyH("CENTER")
        GL.Safe(frame.summary.SetWordWrap, frame.summary, false)
        GL.Safe(frame.summary.SetMaxLines, frame.summary, 1)
        frame.summary:SetText(strip)
        frame.summary:SetTextColor(1, 0.941, 0.749)
        frame.summary:Show()
    else
        frame.summary:SetTextColor(0.933, 0.851, 0.651)
    end
    frame.context:SetTextColor(0.824, 0.769, 0.675)
    frame.guild:SetTextColor(0.804, 0.741, 0.627)
end
-- The pieces that are there, joined (a missing one is nil: no ipairs, which would stop at it).
local function joined(sep, ...)
    local kept = {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        if type(part) == "string" and part ~= "" then kept[#kept + 1] = part end
    end
    return #kept > 0 and table.concat(kept, sep) or nil
end
local function present(...)
    local kept = {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        if type(part) == "string" and part ~= "" then kept[#kept + 1] = part end
    end
    return kept
end
local function lines(text)
    local out = {}
    for piece in ((type(text) == "string" and text or "") .. "\n"):gmatch("(.-)\n") do
        if piece ~= "" then out[#out + 1] = piece end
    end
    return out
end
-- What a player alert says under the name: the guild, the note (never hidden by the figures), and
-- your deaths or the bounty.
local function playerItems(frame, record)
    local guild = GL.Clean(record.guild, "string")
    local bounty = frame.bounty
    local issuer = bounty and GL.Bounties and GL.Bounties.MemberName and GL.Bounties.MemberName(bounty.owner)
    local note = bounty and type(bounty.note) == "string" and bounty.note ~= "" and bounty.note:gsub("|", "||") or recordNote(record)
    local deaths = type(record.pvp) == "table" and GL.Clean(record.pvp.deaths, "number") or 0
    local pot = bounty and GL.BountyTotal and GL.BountyTotal(bounty) or 0
    local strip = bounty and pot > 0 and joined("   ", L("Prime active : %s"):format(money(pot)),
        deaths > 0 and L("Vos morts : %d"):format(deaths) or nil) or nil
    local summary = joined("   ", bounty and pot <= 0 and L("Avis de recherche, sans or") or nil,
        not strip and deaths > 0 and L("Vos morts : %d"):format(deaths) or nil)
    local seen = record.lastZone and L("Déjà rencontré : %s"):format(record.lastZone) or nil
    return present(guild and ("<" .. guild .. ">") or nil,
        joined(" · ", issuer and L("demandé par %s"):format(issuer) or nil, note),
        summary or (not strip and seen) or nil), strip
end
-- The two buttons on the right: the player's sheet, and the alert's own errand.
local ERRANDS = { bounty = "Contrat", gain = "Contrat", paid = "À recevoir", due = "À régler", group = "Ajouter en ami" }
local function dress(frame, record)
    record = record or (frame.key and GL.Get(frame.key)) or nil
    local kind = kindOf(frame)
    local gold = EMBLEMS[kind] ~= nil
    local missive = kind == "sighting" or kind == "help" or kind == "signal"
    local person = personOf(frame, record)
    -- A guild killer is a threat whoever they are to you (owner, 29/11): the enemy's frame, the
    -- badge still saying your own relation.
    local look = gold and "Neutre" or missive and "Missive" or DANGERS[kind] and "Ennemi" or LOOKS[person]
    frame.kind, frame.look, frame.personRelation, frame.dressed = kind, look, person, look
    for _, piece in ipairs({ frame.border, frame.bg, frame.leather, frame.stripe, frame.iconBacking, frame.icon, frame.divider,
        frame.hint, frame.note }) do shown(piece, false) end
    frame:SetSize(W, H)
    frame.art:SetTexture(ART .. "Cadre" .. look)
    GL.Safe(frame.art.SetTexCoord, frame.art, CROP[1], CROP[2], CROP[3], CROP[4])
    for _, piece in ipairs({ frame.art, frame.portrait, frame.portraitBack, frame.rule }) do shown(piece, true) end
    -- The badge of the relation, by its shape; the shield of the faction; the seal of the event.
    shown(frame.badge, not gold)
    frame.badge:SetTexture(BADGES[person])
    local faction = not gold and (GL.Clean(record and record.faction, "string") or (frame.banner and frame.banner.faction)) or nil
    shown(frame.insignia, INSIGNIAS[faction] ~= nil)
    if INSIGNIAS[faction] then frame.insignia:SetTexture(ART .. INSIGNIAS[faction]) end
    local seal = SEALS[kind] or (frame.sighting and frame.sighting.bounty and SEALS.bounty)
    shown(frame.seal, seal ~= nil)
    if seal then frame.seal:SetTexture(ART .. seal) end
    local pot = frame.bounty and GL.BountyTotal and GL.BountyTotal(frame.bounty) or 0
    local ornament = (gold or (frame.bounty and pot > 0)) and "OrnementPrime" or frame.bounty and "OrnementRecherche"
        or missive and "OrnementMissive" or nil
    shown(frame.ornament, ornament ~= nil)
    if ornament then frame.ornament:SetTexture(ART .. ornament) end
    -- The type line names the relation when it speaks of something else ("Cible de prime · Ami").
    local event = kind == "bounty" or kind == "revenge" or kind == "settled" or kind == "killer" or kind == "group"
    if event and person ~= "neutral" then
        frame.title:SetText((frame.titleText or "") .. " · " .. L(styles[person].label))
    end
    local tone = gold and "neutral" or (kind == "help" or DANGERS[kind]) and "enemy" or person
    frame.title:SetTextColor(unpack(TYPE_COLORS[tone]))
    frame.name:SetTextColor(0.933, 0.863, 0.702)
    if frame.banner then frame.name:SetText(frame.banner.name or "")
    elseif record and (record.fullName or record.name) then frame.name:SetText(record.fullName or record.name) end
    local items, strip
    if kind == "nearby" or kind == "bounty" then
        items, strip = playerItems(frame, record or {})
    else
        local guild = not gold and record and GL.Clean(record.guild, "string")
        items = { guild and guild ~= "" and ("<" .. guild .. ">") or nil }
        if not items[1] then items = {} end
        for _, piece in ipairs(lines(frame.noteText)) do items[#items + 1] = piece end
        local amount = frame.banner and GL.Clean(frame.banner.amount, "number")
        strip = gold and amount and amount > 0 and money(amount) or nil
    end
    -- The spell an enemy casts: the game may forbid the addon to read its name, never to show it.
    -- It is only handed over to a line of its own, which nothing measures nor reads back.
    local spell = frame.banner and frame.banner.spell
    local spelled = type(spell) ~= "nil" and pcall(frame.spell.SetFormattedText, frame.spell, L("Sort : %s"), spell)
    if not spelled then frame.spell:SetText("") end
    shown(frame.spell, spelled)
    layRows(frame, items, strip, spelled)
    shown(frame.strip, strip ~= nil)
    frame.fullNote = joined("\n", table.concat(items, "\n"), strip)
    -- The buttons: the sheet for a player, the errand of the alert; the close cross on every one.
    local errand = frame.banner and frame.banner.action and frame.banner.action.label or ERRANDS[kind] and L(ERRANDS[kind])
    frame.errand = errand
    if frame.sheet then shown(frame.sheet, not gold) end
    if frame.action then
        if errand then frame.action:SetText(errand) end
        shown(frame.action, errand ~= nil)
    end
    paintFace(frame, record, look, EMBLEMS[kind])
end
local function refreshToastText(frame, record)
    fillToastText(frame, record)
    dress(frame, record)
end
-- Under the pointer: the whole note and what the clicks do. On the portrait, its target brackets.
toastHover = function(frame, on, owner)
    if not GameTooltip or not GameTooltip.SetOwner then return end
    if not on then GameTooltip:Hide() return end
    GameTooltip:SetOwner(owner or frame, "ANCHOR_TOP")
    GameTooltip:SetText(frame.name:GetText() or "")
    if frame.fullNote and frame.fullNote ~= "" then GameTooltip:AddLine(frame.fullNote, 0.85, 0.78, 0.62, true) end
    local hint = owner and owner ~= frame and frame.hint:GetText() or frame.plainHint or frame.hint:GetText()
    GameTooltip:AddLine(hint or "", 0.65, 0.59, 0.48, true)
    GameTooltip:Show()
end

local function validateToast()
    if not toast or not toast:IsShown() then return end
    if GL.IsPvPInstance() then toast:Hide() return end
    if toast.banner then
        if GL.Now() >= toast.expires then toast:Hide() end
        return
    end
    if toast.sighting then
        if GL.Now() >= toast.expires or not GL.Settings().guildSightings then
            toast:Hide()
        else
            refreshToastText(toast, GL.Get(toast.key))
        end
        return
    end
    -- A player only the guild judged is not in your book: the alert keeps the identity it was made
    -- from (audit 01/12: it was hidden at the next refresh, half a second later).
    local record = GL.Get(toast.key) or toast.bountyIdentity or toast.opinionIdentity
    local bounty = toast.bounty and activeBounty(record)
    if not record or (toast.bounty and (not bounty or bounty.id ~= toast.bounty.id))
        or (not toast.bounty and (GL.Relation(record) ~= toast.relation or GL.RelationSource(record) ~= toast.source
        or inheritedGuildKey(record) ~= toast.guildKey))
        or GL.Now() >= toast.expires or not GL.Settings()[alertSetting(toast.relation)]
        or (toast.signal and not GL.Settings().indirectAlerts)
        or ((toast.signal or toast.relation == "friend") and isGroupmate(record)) then toast:Hide()
    else toast.bounty = bounty; refreshToastText(toast, record) end
end

local function canChange(region)
    if not GL.Safe(InCombatLockdown) then return true end
    if GL.Safe(region.IsProtected, region) == false then return true end
    return GL.Safe(region.CanChangeProtectedState, region) == true
end

-- The name's color is read as four numbers and compared as they are: a table for it at each look,
-- twice a second for each nameplate, was most of the garbage left in a fight (13/12).
local function colorOf(font)
    if not font then return nil end
    local r, g, b, a = GL.Safe(font.GetTextColor, font)
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b, type(a) == "number" and a or 1
    end
end

local function shows(color, r, g, b)
    return r and color and math.abs(r - color[1]) < 0.001
        and math.abs(g - color[2]) < 0.001 and math.abs(b - color[3]) < 0.001
end

local function restoreName(marker)
    -- Do not overwrite a newer color already set by Blizzard/another nameplate addon.
    if marker.font and marker.baseColor and shows(marker.appliedColor, colorOf(marker.font)) then
        local ok = false
        if canChange(marker.font) then ok = pcall(marker.font.SetTextColor, marker.font, unpack(marker.baseColor)) end
        if not ok then pendingNames[marker.font] = { base = marker.baseColor, applied = marker.appliedColor } end
    end
    marker.font, marker.baseColor, marker.appliedColor = nil, nil, nil
end

local function hideMarker(marker)
    if not marker then return end
    restoreName(marker)
    GL.Safe(marker.frame.Hide, marker.frame)
    marker.key, marker.owner = nil, nil
end

local function findName(plate)
    local tp = plate.TPFrame
    local font = tp and tp.visual and tp.visual.NameText
    if font and GL.Safe(tp.IsShown, tp) ~= false and GL.Safe(font.IsShown, font) ~= false
        and GL.Safe(font.IsVisible, font) ~= false then return font end
    local unitFrame = plate.UnitFrame
    font = unitFrame and (unitFrame.name or unitFrame.Name)
    if font and GL.Safe(font.IsShown, font) ~= false and GL.Safe(font.IsVisible, font) ~= false then return font end
end

local function ensureMarker(plate)
    if markers[plate] then return markers[plate] end
    local frame = CreateFrame("Frame", nil, plate)
    frame:EnableMouse(false)
    local level = GL.Safe(plate.GetFrameLevel, plate) or 0
    local tpLevel = plate.TPFrame and GL.Safe(plate.TPFrame.GetFrameLevel, plate.TPFrame) or 0
    frame:SetFrameLevel(math.max(level, tpLevel) + 20)
    -- The relation icons are round cut-out medallions: no backing square behind them (owner, 27/11:
    -- the dark square around the icon on a name plate looked like a bug).
    local icon = frame:CreateTexture(nil, "OVERLAY")
    icon:SetVertexColor(1, 1, 1)
    icon:SetAllPoints()
    local marker = { frame = frame, icon = icon }
    markers[plate] = marker
    return marker
end

local nearbyDead,followAlerts={},{}
local function encounterState(record,unit)
    if not record or not record.guid or not GL.Settings().enemyAlerts then return end
    local watched=record.followEncounter
    if not watched and GL.Relation(record)~="enemy" then return end
    local now=GL.Now()
    local dead=GL.Safe(UnitIsDeadOrGhost,unit)
    if dead==true then
        nearbyDead[record.guid]=now
    elseif dead==false then
        local seen=nearbyDead[record.guid]
        nearbyDead[record.guid]=nil
        if seen and now>=seen and now-seen<=120 then
            GL.Print(L("%s vient de ressusciter à proximité."):format(record.fullName))
            followAlerts[record.guid]=now
        elseif watched and (not followAlerts[record.guid] or now-followAlerts[record.guid]>=90) then
            GL.Print(L("%s à proximité"):format(record.fullName))
        end
        if watched then followAlerts[record.guid]=now end
    end
end

local function updateMarker(entry, reuseObservation)
    local plate = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlateForUnit, entry.unit)
    if entry.plate ~= plate then
        local previous = entry.plate and markers[entry.plate]
        if previous and previous.owner == entry then hideMarker(previous) end
        entry.plate = plate
    end
    if not plate then entry.identity = nil; return end
    local marker = markers[plate]
    local identity = GL.Identity(entry.unit, reuseObservation)
    entry.identity = identity
    -- Refresh membership as well as identity: guild rules can change while the
    -- same player stays visible, and leaving a guild must remove its marker.
    local record = identity and GL.RecordSeen(identity, true)
    -- Unknown to you but judged by guildmates: shown as they see the player, never added to your journal.
    if not record and identity and GL.GuildOpinion(identity.guid) then record = identity end
    encounterState(record,entry.unit)
    partyWarning(record, entry.unit)
    local relation = record and GL.Relation(record)
    local guildKey = record and inheritedGuildKey(record)
    local bounty = activeBounty(identity)
    local bountyID = bounty and bounty.id
    if alert and ((bountyID and entry.bountyID ~= bountyID) or (record and
        (relation == "friend" or entry.recordKey ~= record.key or entry.relation ~= relation or entry.guildKey ~= guildKey))) then
        alert(identity, entry.unit)
    end
    entry.bountyID = bountyID
    entry.recordKey, entry.relation, entry.guildKey = record and record.key, relation, guildKey
    local style = relation and styles[relation]
    if not style or GL.IsGroupOnly(record) or not GL.Settings().markers then
        if marker and (not marker.owner or marker.owner == entry) then hideMarker(marker) end
        return
    end
    if not canChange(plate) then GL.Trace("protected", identity, entry.unit) hideMarker(marker) return end
    marker = marker or ensureMarker(plate)
    if marker.key ~= record.key then restoreName(marker) end
    marker.key, marker.owner = record.key, entry
    local font = findName(plate)
    -- ThreatPlates ignores Blizzard's faded/hidden plate alpha and scale itself.
    -- Our overlay must do the same when its visible name is supplied by TP.
    local usesTP = plate.TPFrame ~= nil and GL.Safe(plate.TPFrame.IsShown, plate.TPFrame) ~= false
    if marker.usesTP ~= usesTP then
        GL.Safe(marker.frame.SetIgnoreParentAlpha, marker.frame, usesTP)
        GL.Safe(marker.frame.SetIgnoreParentScale, marker.frame, usesTP)
        marker.usesTP = usesTP
    end
    local level = GL.Safe(plate.GetFrameLevel, plate) or 0
    local tpLevel = usesTP and GL.Safe(plate.TPFrame.GetFrameLevel, plate.TPFrame) or 0
    level = math.max(level, tpLevel or 0) + 20
    if marker.level ~= level then marker.frame:SetFrameLevel(level) marker.level = level end
    local size = GL.Settings().iconSize or 20
    if marker.size ~= size then marker.frame:SetSize(size, size) marker.size = size end
    local anchor = font or plate
    if marker.anchor ~= anchor then
        marker.frame:ClearAllPoints()
        if font then marker.frame:SetPoint("RIGHT", font, "LEFT", -5, 0)
        else marker.frame:SetPoint("BOTTOM", plate, "TOP", 0, 5) end
        marker.anchor = anchor
    end
    if marker.texture ~= style.icon then marker.icon:SetTexture(style.icon) marker.texture = style.icon end
    marker.frame:Show()
    if relation ~= "neutral" and GL.Settings().nameColor and font and canChange(font) then
        if marker.font ~= font then restoreName(marker) end
        local r, g, b, a = colorOf(font)
        if r and not shows(marker.appliedColor, r, g, b) then marker.baseColor = { r, g, b, a } end
        marker.font = font
        marker.appliedColor = style.color
        if not shows(style.color, r, g, b) then
            GL.Safe(font.SetTextColor, font, style.color[1], style.color[2], style.color[3], 1)
        end
    else restoreName(marker) end
end

local function makeToast(preview)
    if preview and previewToast then previewToast.unit, previewToast.plainHint = nil, nil return previewToast end
    if not preview and toast then toast.unit, toast.plainHint = nil, nil return toast end
    local frame = CreateFrame("Button", preview and "GrudgeLedgerAlertPreview" or "GrudgeLedgerNearbyAlert", UIParent)
    frame:SetSize(W, H)
    if ChatFrame1 then
        -- Follow the chat layout, leaving room for tabs and small panels above it.
        frame:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 96)
    else
        -- ponytail: custom chat replacements without ChatFrame1 use a fixed corner.
        -- Add a custom anchor only if such a layout needs its own positioning.
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 320)
    end
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    GL.Safe(frame.SetClipsChildren, frame, true)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- Three floors (owner, 30/11: an animated portrait). The portrait's dark ground and still image on
    -- the alert itself; the player's 3D model in a frame above them (the game cannot cut a model round:
    -- it sits behind the art and the ring hides its corners); the art, the words and the buttons in a
    -- frame above the model. A frame always draws over its parent's own textures.
    local level = GL.Safe(frame.GetFrameLevel, frame) or 1
    frame.model = CreateFrame("PlayerModel", nil, frame)
    frame.model:SetPoint("TOPLEFT", 21, -18)
    frame.model:SetSize(84, 84)
    GL.Safe(frame.model.SetKeepModelOnHide, frame.model, true)
    GL.Safe(frame.model.SetFrameLevel, frame.model, level + 1)
    frame.model:Hide()
    frame.overlay = CreateFrame("Frame", nil, frame)
    frame.overlay:SetPoint("TOPLEFT", 0, 0)
    frame.overlay:SetSize(W, H)
    GL.Safe(frame.overlay.SetFrameLevel, frame.overlay, level + 2)
    frame.border = frame:CreateTexture(nil, "BACKGROUND")
    frame.border:SetAllPoints()
    frame.border:SetColorTexture(0.48, 0.35, 0.18, 1)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetPoint("TOPLEFT", 1, -1)
    frame.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.bg:SetColorTexture(0.055, 0.043, 0.042, 0.98)
    local leather = frame:CreateTexture(nil, "BORDER")
    frame.leather = leather
    leather:SetAllPoints()
    leather:SetTexture("Interface\\AddOns\\GrudgeLedger\\Media\\JournalDialog")
    frame.stripe = frame:CreateTexture(nil, "ARTWORK")
    frame.stripe:SetPoint("TOPLEFT", 1, -1)
    frame.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    frame.stripe:SetWidth(3)
    frame.iconBacking = frame:CreateTexture(nil, "ARTWORK")
    frame.iconBacking:SetPoint("TOPLEFT", 18, -34)
    frame.iconBacking:SetSize(42, 42)
    frame.iconBacking:SetColorTexture(0.48, 0.35, 0.18, 1)
    frame.icon = frame:CreateTexture(nil, "OVERLAY")
    frame.icon:SetSize(38, 38)
    frame.icon:SetPoint("TOPLEFT", 20, -36)
    local function textLine(font, x, y, width, height, lines, r, g, b)
        local text = frame.overlay:CreateFontString(nil, "OVERLAY", font)
        text:SetPoint("TOPLEFT", x, -y)
        text:SetSize(width, height)
        text:SetJustifyH("LEFT")
        text:SetTextColor(r, g, b)
        GL.Safe(text.SetJustifyV, text, "TOP")
        GL.Safe(text.SetWordWrap, text, lines > 1)
        GL.Safe(text.SetNonSpaceWrap, text, true)
        GL.Safe(text.SetMaxLines, text, lines)
        return text
    end
    -- Fixed text rectangles remain bounded on clients without SetMaxLines;
    -- the complete name and note remain available in the captured player's file.
    frame.title = textLine("GameFontNormal", 76, 9, 324, 18, 1, 0.91, 0.86, 0.74)
    frame.name = textLine("GameFontNormalLarge", 76, 33, 324, 21, 1, 0.91, 0.86, 0.74)
    frame.note = textLine("GameFontHighlightSmall", 76, 57, 324, 28, 2, 0.78, 0.72, 0.61)
    frame.divider = frame:CreateTexture(nil, "ARTWORK")
    frame.divider:SetPoint("TOPLEFT", 16, -88)
    frame.divider:SetSize(384, 1)
    frame.divider:SetColorTexture(0.48, 0.35, 0.18, 0.6)
    frame.hint = textLine("GameFontHighlightSmall", 16, 95, 384, 14, 1, 0.65, 0.59, 0.48)
    frame.hint:SetText(L("Clic : fiche  •  clic droit : fermer"))
    -- ChatGPT's kit v4 (29/11), placed on its manifest's rectangles (UI units from the top left):
    -- the portrait on a dark ground under the frame, cut by the frame's own mask.
    local function art(layer, sub, x, y, w, h, below)
        local t = (below and frame or frame.overlay):CreateTexture(nil, layer, nil, sub)
        t:SetPoint("TOPLEFT", x, -y)
        t:SetSize(w, h)
        t:Hide()
        return t
    end
    frame.portraitBack = art("BORDER", 1, 21, 18, 84, 84, true)
    frame.portraitBack:SetColorTexture(0.09, 0.063, 0.039, 1)
    frame.portrait = art("BORDER", 2, 21, 18, 84, 84, true)
    if frame.CreateMaskTexture and frame.portrait.AddMaskTexture then
        local ok, mask = pcall(frame.CreateMaskTexture, frame)
        if ok and mask then
            mask:SetPoint("TOPLEFT", 21, -18)
            mask:SetSize(84, 84)
            frame.portrait:AddMaskTexture(mask)
            GL.Safe(frame.portraitBack.AddMaskTexture, frame.portraitBack, mask)
            frame.portraitMask = mask
        end
    end
    frame.art = art("ARTWORK", 1, 0, 0, W, H)
    -- The thin rule between the words and the buttons, and the gold strip under an amount.
    frame.rule = art("ARTWORK", 2, 447, 26, 1, 72)
    frame.rule:SetColorTexture(0.42, 0.29, 0.15, 0.55)
    frame.strip = {}
    for i = 1, 3 do
        local piece = frame.overlay:CreateTexture(nil, "ARTWORK", nil, 3)
        piece:SetTexture(ART .. "BandeauMontant")
        piece:Hide()
        frame.strip[i] = piece
    end
    -- The kit's strip: caps of 64 px of 1024, cropped to rows 23..105 of 128.
    local cap, top, bottom = 32 / 512, 11.5 / 64, 52.5 / 64
    local capWidth = 21 * 32 / 41
    GL.Safe(frame.strip[1].SetTexCoord, frame.strip[1], 0, cap, top, bottom)
    GL.Safe(frame.strip[2].SetTexCoord, frame.strip[2], cap, 1 - cap, top, bottom)
    GL.Safe(frame.strip[3].SetTexCoord, frame.strip[3], 1 - cap, 1, top, bottom)
    frame.strip[1]:SetPoint("TOPLEFT", 131, -81)
    frame.strip[1]:SetSize(capWidth, 21)
    frame.strip[3]:SetPoint("TOPLEFT", 131 + 314 - capWidth, -81)
    frame.strip[3]:SetSize(capWidth, 21)
    frame.strip[2]:SetPoint("TOPLEFT", frame.strip[1], "TOPRIGHT", 0, 0)
    frame.strip[2]:SetPoint("BOTTOMRIGHT", frame.strip[3], "BOTTOMLEFT", 0, 0)
    function frame.strip:Show() for _, p in ipairs(self) do p:Show() end end
    function frame.strip:Hide() for _, p in ipairs(self) do p:Hide() end end
    function frame.strip:IsShown() return self[1]:IsShown() end
    frame.ornament = art("OVERLAY", 1, 92, 73, 40, 40)
    frame.insignia = art("OVERLAY", 2, 50, 93, 27, 27)
    frame.badge = art("OVERLAY", 3, 93, 4, 36, 36)
    frame.seal = art("OVERLAY", 3, 477, 17, 26, 26)
    frame.guild = textLine("GameFontHighlightSmall", 135, 57, 309, 13, 1, 0.804, 0.741, 0.627)
    frame.context = textLine("GameFontHighlightSmall", 135, 70.5, 309, 13, 1, 0.824, 0.769, 0.675)
    frame.summary = textLine("GameFontHighlight", 135, 83.5, 309, 13, 1, 0.933, 0.851, 0.651)
    -- Its own line, in the place of the summary: see dress.
    frame.spell = textLine("GameFontHighlight", 135, 83.5, 309, 13, 1, 1, 0.941, 0.749)
    frame.guild:Hide()
    frame.context:Hide()
    frame.summary:Hide()
    frame.spell:Hide()
    -- The type, the name and the lines in the book's fonts, the name fitted to its width.
    local theme = GL.UITheme
    if theme and theme.journalFont then
        theme.journalFont(frame.title, "GameFontNormal", 12)
        theme.journalFont(frame.name, "GameFontNormalLarge", 18)
        theme.journalFont(frame.guild, "GameFontHighlightSmall", 11)
        theme.journalFont(frame.context, "GameFontHighlightSmall", 11, true)
        theme.journalFont(frame.summary, "GameFontHighlight", 12)
        if theme.oneLine then theme.oneLine(frame.title) theme.oneLine(frame.name) end
    end
    frame.title:ClearAllPoints()
    frame.title:SetPoint("TOPLEFT", 135, -22)
    frame.title:SetSize(309, 13)
    frame.name:ClearAllPoints()
    frame.name:SetPoint("TOPLEFT", 135, -35)
    frame.name:SetSize(309, 21)
    frame.title.fitWidth, frame.name.fitWidth = 309, 309
    -- The buttons of the kit, in three slices (caps of 48 px of 512): the sheet above, the alert's
    -- errand below ("Rechercher" on a guild killer, "Contrat" on a bounty), the cross at the corner.
    local function kitButton(y, onClick)
        local b = CreateFrame("Button", nil, frame.overlay)
        b:SetPoint("TOPLEFT", 453, -y)
        b:SetSize(81, 24)
        b:RegisterForClicks("LeftButtonUp")
        b.slices = {}
        local edge = 48 / 512
        local capW = 24 * 48 / 64
        for i = 1, 3 do
            local s = b:CreateTexture(nil, "ARTWORK")
            s:SetTexture(ART .. "BoutonRepos")
            b.slices[i] = s
        end
        GL.Safe(b.slices[1].SetTexCoord, b.slices[1], 0, edge, 0, 1)
        GL.Safe(b.slices[2].SetTexCoord, b.slices[2], edge, 1 - edge, 0, 1)
        GL.Safe(b.slices[3].SetTexCoord, b.slices[3], 1 - edge, 1, 0, 1)
        b.slices[1]:SetPoint("TOPLEFT", 0, 0)
        b.slices[1]:SetSize(capW, 24)
        b.slices[3]:SetPoint("TOPRIGHT", 0, 0)
        b.slices[3]:SetSize(capW, 24)
        b.slices[2]:SetPoint("TOPLEFT", b.slices[1], "TOPRIGHT", 0, 0)
        b.slices[2]:SetPoint("BOTTOMRIGHT", b.slices[3], "BOTTOMLEFT", 0, 0)
        local caption = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        caption:SetPoint("CENTER", 0, 0)
        caption:SetSize(69, 16)
        caption:SetJustifyH("CENTER")
        caption:SetTextColor(0.933, 0.863, 0.702)
        GL.Safe(caption.SetWordWrap, caption, false)
        GL.Safe(caption.SetMaxLines, caption, 1)
        b.caption = caption
        GL.Safe(b.SetFontString, b, caption)
        if theme and theme.journalFont then
            theme.journalFont(caption, "GameFontNormalSmall", 11)
            caption.fitInset = 12
            if theme.oneLine then theme.oneLine(caption, b) end
        end
        local function paint(file) for _, s in ipairs(b.slices) do s:SetTexture(ART .. file) end end
        b:SetScript("OnEnter", function() paint("BoutonSurvol") end)
        b:SetScript("OnLeave", function() paint("BoutonRepos") end)
        b:SetScript("OnClick", onClick)
        b:Hide()
        return b
    end
    -- The sheet: opens the player's file, never targets, befriends or posts anything.
    frame.sheet = kitButton(46, function()
        local key, name = frame.key, frame.name:GetText()
        frame:Hide()
        local guid = type(key) == "string" and key:match("^guid:(.+)$")
        if key and GL.Get(key) and GL.ShowLedger then GL.ShowLedger(key)
        elseif guid and GL.OpenPlayerDossier then GL.OpenPlayerDossier(guid, nil, name)
        else GL.Print(L("Test : rien n’a été ouvert.")) end
    end)
    frame.sheet:SetText(L("Fiche"))
    frame.sheet.icon = frame.sheet:CreateTexture(nil, "OVERLAY")
    frame.sheet.icon:SetTexture(ART .. "IconeFiche")
    frame.sheet.icon:SetSize(16, 16)
    frame.sheet.icon:SetPoint("LEFT", 9, 0)
    frame.sheet.caption:ClearAllPoints()
    frame.sheet.caption:SetPoint("CENTER", 7, 0)
    frame.sheet.caption:SetSize(52, 16)
    frame.sheet.caption.fitInset = 30
    frame.action = kitButton(75, function()
        local kind, banner, bounty = frame.kind, frame.banner, frame.bounty
        frame:Hide()
        if banner and banner.action then banner.action.run()
        elseif kind == "bounty" and bounty and GL.OpenBounties then GL.OpenBounties(bounty.target)
        elseif banner and banner.onClick then banner.onClick()
        else GL.Print(L("Test : rien n’a été ouvert.")) end
    end)
    frame.close = CreateFrame("Button", nil, frame.overlay)
    frame.close:SetPoint("TOPLEFT", 528, -17)
    frame.close:SetSize(18, 18)
    local cross = frame.close:CreateTexture(nil, "ARTWORK")
    cross:SetAllPoints()
    cross:SetTexture(ART .. "CroixFermer")
    frame.close.cross = cross
    local glow = frame.close:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture(ART .. "CroixFermer")
    GL.Safe(glow.SetBlendMode, glow, "ADD")
    glow:SetAlpha(0.5)
    frame.close:SetScript("OnClick", function() frame:Hide() end)
    frame.accent = { 0.48, 0.35, 0.18 }
    frame:SetScript("OnEnter", function(self) toastHover(self, true) end)
    frame:SetScript("OnLeave", function(self) toastHover(self, false) end)
    frame:SetScript("OnClick", function(self, button)
        local key = self.key
        self:Hide()
        if button == "LeftButton" then
            if self.banner and self.banner.onClick then self.banner.onClick()
            elseif self.bounty and GL.OpenBounties then GL.OpenBounties(self.bounty.target)
            elseif self.sighting and key and GL.OpenPlayerDossier then
                -- A player the guild spotted may not be in your journal: open the sheet directly.
                GL.OpenPlayerDossier(key:match("^guid:(.+)$") or key, nil, self.sighting.name)
            elseif key and GL.ShowLedger then GL.ShowLedger(key) end
        end
    end)
    -- Clicking the alert targets the player (owner, 24/11): a secure button of its own does it, out
    -- of combat. In combat the game locks it, and a click opens the player's sheet as before.
    frame:HookScript("OnHide", function(self)
        self.model.guid = nil
        if GL.DisarmAlertTarget then GL.DisarmAlertTarget() end
    end)
    frame:Hide()
    if preview then previewToast = frame else toast = frame end
    return frame
end

-- The secure targeting button: invisible, laid over the alert's portrait and words (its hover shows
-- the kit's brackets on the portrait). It targets by exact name; a known enemy then gets our reticle.
local targeter
local CLICK_HINT = L("Clic : cibler  •  Maj-clic : fiche  •  clic droit : fermer")
-- The prey (owner, 24/11): a reticle of ours over the hunted player's name, seen by you alone, never
-- a raid mark (a skull would say "boss"). It follows the player from plate to plate, for three minutes
-- or until the player dies.
local prey, reticle = {}, nil
local function placeReticle()
    if not reticle then
        reticle = CreateFrame("Frame", nil, UIParent)
        reticle:SetSize(34, 34)
        reticle:SetFrameStrata("HIGH")
        local art = reticle:CreateTexture(nil, "OVERLAY")
        art:SetAllPoints()
        art:SetTexture("Interface\\AddOns\\GrudgeLedger\\Media\\PreyReticle")
        reticle:Hide()
    end
    if not prey.guid or GL.Now() > (prey.untilAt or 0) then prey.guid = nil reticle:Hide() return end
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and GL.Safe(C_NamePlate.GetNamePlates) or {}
    for _, plate in ipairs(type(plates) == "table" and plates or {}) do
        local unit = GL.Clean(plate.namePlateUnitToken, "string")
        if unit and GL.Safe(UnitGUID, unit) == prey.guid then
            if GL.Safe(UnitIsDeadOrGhost, unit) == true then prey.guid = nil reticle:Hide() return end
            reticle:ClearAllPoints()
            reticle:SetPoint("BOTTOM", plate, "TOP", 0, 4)
            reticle:Show()
            return
        end
    end
    reticle:Hide()
end
function D.MarkPrey(guid)
    prey.guid, prey.untilAt = GL.Clean(guid, "string"), GL.Now() + 180
    placeReticle()
    if C_Timer and C_Timer.After then C_Timer.After(181, placeReticle) end
end
D.PlaceReticle = placeReticle
local function targetButton(over)
    if targeter then return targeter end
    local ok, b = pcall(CreateFrame, "Button", "GrudgeLedgerAlertTarget", UIParent, "SecureActionButtonTemplate")
    if not ok or not b or type(b.SetAttribute) ~= "function" then return nil end
    targeter = b
    b:SetFrameStrata("DIALOG")
    GL.Safe(b.SetFrameLevel, b, (GL.Safe(over.GetFrameLevel, over) or 1) + 20)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("type1", "macro")
    -- Shift-click opens the sheet: no secure action then.
    b:SetAttribute("shift-type1", "")
    b:SetScript("OnEnter", function() if b.over then toastHover(b.over, true, b) end end)
    b:SetScript("OnLeave", function() if b.over then toastHover(b.over, false, b) end end)
    b:SetScript("PostClick", function(self, button)
        local f = self.over
        if not f then return end
        if button == "RightButton" then f:Hide() return end
        if GL.Safe(IsShiftKeyDown) then
            local open = f:GetScript("OnClick")
            if open then open(f, "LeftButton") end
            return
        end
        -- Targeted: a reticle over the prey's name shows where it is among the others.
        local guid = f.targetGUID
        if guid and f.relation ~= "friend" then D.MarkPrey(guid) end
        f:Hide()
    end)
    b:Hide()
    return b
end
function GL.DisarmAlertTarget()
    if targeter and not GL.Safe(InCombatLockdown) then
        targeter:Hide()
        targeter:ClearAllPoints()
        targeter.over = nil
    end
end
-- Called once an alert about a player is on screen.
local function armTarget(frame)
    -- What the last alert aimed at is never the target of this one.
    GL.DisarmAlertTarget()
    local name = type(frame.targetName) == "string" and frame.targetName or nil
    if not name or name == "" or name:find("[\r\n;|]") or GL.Safe(InCombatLockdown) then return end
    local b = targetButton(frame)
    if not b then return end
    b.over = frame
    b:ClearAllPoints()
    -- Laid by its place on the screen, never anchored to the alert (0.64.2): a frame that carries a
    -- secure one becomes protected with it, and the game then refuses to show or close the alert in
    -- combat, for the rest of the session.
    local scale = (GL.Safe(frame.GetEffectiveScale, frame) or 1) / (GL.Safe(UIParent.GetEffectiveScale, UIParent) or 1)
    local left, bottom = GL.Safe(frame.GetLeft, frame), GL.Safe(frame.GetBottom, frame)
    if type(left) ~= "number" or type(bottom) ~= "number" then return end
    b:SetScale(scale)
    -- Over the portrait and the words (owner, 29/11: a click on the banner selects the player in the
    -- world); the column of buttons and the cross, right of the rule, keep their own clicks.
    b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    b:SetSize(446, H)
    b:SetAttribute("macrotext1", "/targetexact " .. name)
    frame.plainHint = frame.hint:GetText()
    frame.hint:SetText(CLICK_HINT)
    b:Show()
end
-- The game locks secure buttons in combat: the alert goes back to its plain click just before.
local lockWatch = CreateFrame("Frame")
lockWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
lockWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
lockWatch:SetScript("OnEvent", function(_, event)
    if not targeter then return end
    if event == "PLAYER_REGEN_DISABLED" then
        local f = targeter.over
        if f and f.plainHint then f.hint:SetText(f.plainHint) end
        targeter:Hide()
        targeter:ClearAllPoints()
        targeter.over = nil
    elseif not (targeter.over and targeter.over:IsShown()) then
        targeter:Hide()
    end
end)

-- The two special alerts: their frame, stripe and title in their own colour (the art will come later).
local accents = { wanted = { 0.88, 0.66, 0.20 }, killer = { 0.85, 0.40, 0.10 } }
local function styleToast(frame, style, accent)
    local color = accents[accent] or style.color
    frame.icon:SetTexture(style.icon)
    frame.icon:SetVertexColor(1, 1, 1)
    frame.stripe:SetColorTexture(color[1], color[2], color[3], 1)
    frame.stripe:SetWidth(accent and 6 or 3)
    frame.title:SetTextColor(unpack(color))
    frame.accent = accents[accent] or { 0.48, 0.35, 0.18 }
    frame.border:SetColorTexture(frame.accent[1], frame.accent[2], frame.accent[3], 1)
    if frame.action then frame.action:Hide() end
end

local function alertSound(relation)
    local sounds = SOUNDKIT or {}
    if relation == "friend" then return sounds.IG_QUEST_LOG_OPEN end
    -- A wanted player sounds like coins; a heard signal like a map ping; a guild killer like the horn
    -- of a battleground that opens; a moment of your story like a quest moving on.
    if relation == "bounty" then return sounds.LOOT_WINDOW_COIN_SOUND or sounds.IG_BACKPACK_COIN_SELECT or sounds.RAID_WARNING end
    if relation == "signal" then return sounds.MAP_PING or sounds.IG_MAINMENU_OPTION_CHECKBOX_ON or sounds.IG_QUEST_LOG_OPEN end
    if relation == "killer" then
        return sounds.PVP_THROUGH_QUEUE or sounds.RAID_BOSS_EMOTE_WARNING or sounds.ALARM_CLOCK_WARNING_3 or sounds.RAID_WARNING
    end
    -- The game's own sounds for "a boss targets you" and for what a boss announces (owner, 03/12).
    if relation == "targeted" then return sounds.UI_RAID_BOSS_WHISPER_WARNING or sounds.RAID_BOSS_EMOTE_WARNING or sounds.RAID_WARNING end
    if relation == "casting" then return sounds.RAID_BOSS_EMOTE_WARNING or sounds.ALARM_CLOCK_WARNING_3 or sounds.RAID_WARNING end
    if relation == "story" then return sounds.UI_QUEST_ROLLING_FORWARD_01 or sounds.IG_QUEST_LIST_COMPLETE or sounds.IG_QUEST_LOG_OPEN end
    return sounds.RAID_WARNING
end

function D.PreviewAlert(relation)
    if relation ~= "friend" and relation ~= "enemy" then return false end
    if toast and toast:IsShown() then return false end
    local frame = makeToast(true)
    styleToast(frame, styles[relation])
    frame.title:SetText(L("Aperçu · %s"):format(L("%s à proximité"):format(L(styles[relation].label))))
    frame.name:SetText(relation == "friend" and "Célestine Longuebrise" or "Bastian Griseforge")
    frame.note:SetText(L("Exemple affiché depuis les réglages."))
    frame.hint:SetText(L("Cliquer pour fermer"))
    frame.key, frame.banner, frame.person = nil, nil, relation
    frame.sighting, frame.signal, frame.bounty, frame.bountyIdentity = nil, nil, nil, nil
    noteOf(frame, L("Exemple affiché depuis les réglages."))
    dress(frame, { notes = { { text = L("Exemple affiché depuis les réglages.") } } })
    frame.expires = GL.Now() + 6
    frame:Show()
    local sound = alertSound(relation)
    if sound and GL.Settings().sounds then GL.Safe(PlaySound, sound, "Master") end
    return true
end

alert = function(identity, unit)
    if not GL.db or not identity or GL.IsPvPInstance() then return end
    local bounty = activeBounty(identity)
    local record = GL.Get(identity)
    if not bounty and guildKiller(identity, record) then return end
    -- A received contract does not create a personal journal entry or enemy rating.
    if bounty and not record then record = identity end
    if not record and GL.GuildOpinion(identity.guid) then record = identity end
    if not record then GL.Trace("unknown", identity, unit) return end
    local relation = bounty and "enemy" or GL.Relation(record)
    if relation == "neutral" then GL.Trace("neutral", identity, unit) return end
    if relation == "friend" then
        local fresh = newFriendEncounter(record, unit)
        if isGroupmate(record, unit) then GL.Trace("grouped", identity, unit) return end
        if not fresh then GL.Trace("present", identity, unit) return end
    end
    if relation ~= "friend" then GL.Emit("THREAT_SEEN", identity, relation, bounty ~= nil) end
    local style = styles[relation]
    local settings = GL.Settings()
    if not style or not settings[alertSetting(relation)] then GL.Trace("disabled", identity, unit) return end
    local now = GL.Now()
    local source = bounty and "bounty" or GL.RelationSource(record)
    local guildKey = not bounty and inheritedGuildKey(record) or nil
    local pvp = record.pvp or {}
    local groupGuild = source == "guild" and (pvp.deaths or 0)
        + (pvp.aggressions or 0) == 0
    local key = record.key .. ":" .. relation .. ":" .. source .. ":" .. (guildKey or "") .. (groupGuild and ":group" or "")
    if relation ~= "friend" and lastAlert[key] and now - lastAlert[key] < (settings.alertCooldown or 180) then GL.Trace("cooldown", identity, unit) return end
    validateToast()
    -- "Targets you" is not replaced by "is nearby"; of the same player, it has been told.
    if toast and toast:IsShown() and toast.banner and toast.banner.danger then
        if toast.key == record.key and not bounty then lastAlert[key] = now end
        GL.Trace("priority", identity, unit)
        return
    end
    -- Guild crowds must not displace an equally serious personal/PvP warning.
    if toast and toast:IsShown() and not toast.signal and (styles[toast.relation].priority > style.priority
        or (groupGuild and relation ~= "friend" and not toast.guildBurst and styles[toast.relation].priority == style.priority)) then GL.Trace("priority", identity, unit) return end
    lastAlert[key] = now
    local burstKey, burst
    if groupGuild then
        burstKey = guildKey and guildKey .. ":" .. relation
        burst = burstKey and guildBursts[burstKey]
        -- Count distinct people observed during this six-second burst, not a
        -- total for the zone; the toast continues to open its first person's file.
        if burst and now - burst.started < 6 then
            GL.Trace("burst", identity, unit)
            if not burst.people[record.key] then
                burst.people[record.key], burst.count = true, burst.count + 1
                if toast and toast:IsShown() and toast.guildBurst == burst then
                    toast.hint:SetText(L("%d membres aperçus • clic : première fiche"):format(burst.count))
                end
            end
            return
        end
        if burstKey then
            burst = { started = now, count = 1, people = { [record.key] = true } }
            guildBursts[burstKey] = burst
        end
    end
    local frame = makeToast()
    if previewToast and previewToast:IsShown() then previewToast:Hide() end
    frame.key, frame.relation, frame.source, frame.expires = record.key, relation, source, now + 6
    -- The alert is a bounty's; the player keeps their own relation (a friend with a bounty).
    frame.person = GL.Relation(record)
    frame.signal, frame.signalAt, frame.sighting, frame.banner = nil, nil, nil, nil
    frame.bounty, frame.bountyIdentity = bounty, bounty and identity or nil
    frame.opinionIdentity = not bounty and record == identity and not GL.Get(record.key) and identity or nil
    frame.unit = unit
    frame.guildKey, frame.guildBurst = guildKey, burst
    frame.hint:SetText(L(bounty and "Clic : prime  •  clic droit : fermer" or "Clic : fiche  •  clic droit : fermer"))
    styleToast(frame, style, bounty and "wanted" or nil)
    refreshToastText(frame, record)
    frame.targetName, frame.targetGUID = record.fullName or identity.fullName, record.guid or identity.guid
    frame:Show()
    armTarget(frame)
    GL.Trace("shown", identity, unit)
    if settings.sounds then
        -- A wanted player sounds like coins: the bounty, not the usual warning.
        local sound = alertSound(bounty and "bounty" or relation)
        if sound and (not lastSound or now - lastSound.time >= 2 or style.priority > lastSound.priority) then
            GL.Safe(PlaySound, sound, "Master")
            lastSound = { time = now, priority = style.priority }
        end
    end
end

local signalSources = { say = "Parole entendue", yell = "Cri entendu", partyTarget = "Cible d’un équipier proche" }
local function indirectSignal(guid, source)
    local settings = GL.Settings()
    if not settings.indirectAlerts or not settings.enemyAlerts or GL.IsPvPInstance() then return end
    guid = GL.Clean(guid, "string")
    local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if not me or not guid or #guid > 128 or not guid:match("^Player%-%w") or guid == me then return end
    local record = GL.Get("guid:" .. guid)
    if not record or record.guid ~= guid then return end
    local relation = GL.Relation(record)
    if (relation ~= "enemy" and relation ~= "warning") or isGroupmate(record) then return end
    local now = GL.Now()
    local cooldown = math.max(15, settings.alertCooldown or 180)
    local seen = record.encounters and record.encounters.seen[me]
    if seen and now >= seen and now - seen < cooldown then return end
    local previous = signals[guid]
    if previous and now >= previous and now - previous < cooldown then
        signals[guid] = now
        return
    end
    validateToast()
    if (toast and toast:IsShown()) or (latestSignal and now >= latestSignal and now - latestSignal < 15) then return end
    -- ponytail: cap temporary hints at 64 contacts and one banner per 15 s.
    -- Only known threats reach this path; it never records sightings or PvP.
    local count, oldest = 0, nil
    for key, at in pairs(signals) do
        if now < at or now - at >= cooldown then signals[key] = nil
        else
            count = count + 1
            if not oldest or at < signals[oldest] then oldest = key end
        end
    end
    if count >= 64 then signals[oldest] = nil end
    signals[guid], latestSignal = now, now
    if previewToast and previewToast:IsShown() then previewToast:Hide() end
    local frame = makeToast()
    frame.key, frame.relation, frame.source = record.key, relation, GL.RelationSource(record)
    frame.person, frame.unit = relation, nil
    frame.guildKey, frame.guildBurst = inheritedGuildKey(record), nil
    frame.signal, frame.signalAt, frame.expires = signalSources[source], now, now + 6
    frame.sighting, frame.banner = nil, nil
    frame.bounty, frame.bountyIdentity = nil, nil
    frame.hint:SetText(L("Clic : fiche  •  clic droit : fermer"))
    styleToast(frame, styles[relation])
    frame.stripe:SetColorTexture(0.74, 0.57, 0.32, 1)
    frame.title:SetTextColor(0.94, 0.80, 0.57)
    refreshToastText(frame, record)
    frame.targetName, frame.targetGUID = record.fullName, record.guid
    frame:Show()
    armTarget(frame)
    GL.Trace("indirect", record, source)
    local sound = alertSound("signal")
    if sound and settings.sounds then GL.Safe(PlaySound, sound, "Master") end
end

-- Guild watch: a guildmate just saw a player. Alert when that player matters to you (your enemy,
-- suspicious, a bounty target, disliked by the guild), or when a guildmate's enemy is in your zone.
local watchAlerts = {}
-- A moment of your story, shown like an alert: revenge taken, a score settled, a good group.
-- A banner never replaces another banner still on screen (0.60.1): it waits its turn, five at most, and
-- shows when the first closes. Two payments at once are both read. A banner still replaces a plain
-- nearby alert at once (a revenge is told when it happens), and a banner on the same subject is
-- updated in place.
local waitingBanners = {}
-- extra (kit v4): { amount = copper } for a banner about gold, { person = relation } for a player
-- the journal does not hold.
local function banner(key, relation, title, name, note, hint, onClick, accent, action, faction, extra)
    if GL.IsPvPInstance() then return end
    local args = { key, relation, title, name, note, hint, onClick, accent, action, faction, extra }
    extra = type(extra) == "table" and extra or {}
    if toast and toast:IsShown() and toast.banner and not extra.danger and (toast.key ~= key or toast.banner.danger)
        and GL.Now() < (toast.expires or 0) then
        if #waitingBanners < 5 then waitingBanners[#waitingBanners + 1] = args end
        return toast
    end
    if previewToast and previewToast:IsShown() then previewToast:Hide() end
    local frame = makeToast()
    -- It may replace an alert whose click targeted a player: that click is this banner's now (0.64.2).
    GL.DisarmAlertTarget()
    frame.key, frame.relation, frame.source, frame.expires = key, relation, "banner", GL.Now() + 8
    frame.person, frame.unit = extra.person, extra.unit
    frame.guildKey, frame.guildBurst, frame.signal, frame.signalAt, frame.sighting = nil, nil, nil, nil, nil
    frame.bounty, frame.bountyIdentity = nil, nil
    frame.banner = { title = title, name = name, note = note, onClick = onClick, action = action, faction = faction,
        amount = extra.amount, kind = extra.kind, danger = extra.danger, spell = extra.spell, args = args }
    frame.targetName, frame.targetGUID = nil, nil
    frame.hint:SetText(hint or L("Clic : fiche  •  clic droit : fermer"))
    styleToast(frame, styles[relation], accent)
    refreshToastText(frame, extra.record)
    frame:Show()
    return frame
end
GL.On("REVENGE", function(record, before, after)
    if not GL.Settings().enemyAlerts or type(record) ~= "table" then return end
    local settled = after <= 0
    local note = settled and L("Sa dette de %d est effacée."):format(before)
        or L("Dette de %d ramenée à %d."):format(before, after)
    banner(record.key, settled and "friend" or "enemy", settled and L("Compte réglé") or L("Revanche"),
        record.fullName or record.name or L("Joueur connu"), note)
    local sound = alertSound("story")
    if sound and GL.Settings().sounds then GL.Safe(PlaySound, sound, "Master") end
end)
GL.ShowStoryBanner = banner
-- An enemy player targets you ("targeted"), or targets you and casts ("casting"): Threats.lua says when.
-- The cast updates the same player's alert in place. Another player's waits two seconds, so each can
-- be read; a story told less than four seconds ago comes back afterwards. False when it must wait.
function D.DangerAlert(kind, identity, unit, spell)
    if GL.IsPvPInstance() then return false end
    local now = GL.Now()
    local current = toast and toast:IsShown() and toast.banner
    if current and current.danger then
        if toast.key ~= identity.key and toast.expires - now > 4 then return false end
    elseif current and toast.expires - now > 4 and #waitingBanners < 5 then
        table.insert(waitingBanners, 1, current.args)
    end
    local record = GL.Get(identity)
    local who = identity.fullName or identity.name or L("Joueur connu")
    local deaths = record and type(record.pvp) == "table" and GL.Clean(record.pvp.deaths, "number") or 0
    -- Who it is at a glance: level and class; then, if they killed you before, how often.
    local about = joined("   ", joined(" · ", identity.level and identity.level > 0 and L("Niveau %d"):format(identity.level) or nil,
        identity.className), deaths > 0 and L("Vos morts : %d"):format(deaths) or nil)
    local frame = banner(identity.key, "enemy", kind == "casting" and L("Vous cible et lance un sort") or L("Vous prend pour cible"),
        who, about or "", L("Clic : fiche  •  clic droit : fermer"), function()
            if GL.OpenPlayerDossier then GL.OpenPlayerDossier(identity.guid, nil, who) end
        end, nil, GL.CallForHelp and { label = L("Appel à l’aide"), run = function() GL.CallForHelp(identity) end } or nil,
        identity.faction, { kind = kind, danger = true, spell = spell, unit = unit, person = GL.Relation(record or identity),
            record = { guid = identity.guid, guild = identity.guild or record and record.guild, faction = identity.faction,
                fullName = who } })
    frame.expires = now + 6
    frame.targetName, frame.targetGUID = who, identity.guid
    armTarget(frame)
    local sound = alertSound(kind)
    if sound and GL.Settings().sounds then GL.Safe(PlaySound, sound, "Master") end
    return true
end
-- A player who killed a member of the guild (guild vision, GuildMap.lua): a banner of its own and
-- a sound of its own, even when this player is not in your journal. Your own enemies keep your
-- own alert.
local function since(at)
    local delta = math.max(0, GL.Now() - at)
    if delta < 3600 then return L("il y a %d min"):format(math.max(1, math.floor(delta / 60))) end
    if delta < 86400 then return L("il y a %d h"):format(math.floor(delta / 3600)) end
    return L("il y a %d j"):format(math.floor(delta / 86400))
end
guildKiller = function(identity, record)
    local killer = GL.GuildMap and identity.guid and GL.GuildMap.Killer(identity.guid)
    -- A friend's killer (Friends.lua, 0.64.0): the same alert, its words say whose death it was.
    local friend = not killer and GL.Friends and identity.guid and GL.Friends.Killer(identity.guid)
    if friend then killer = friend end
    if not killer then return false end
    local settings = GL.Settings()
    if not settings.enemyAlerts then return false end
    if record and GL.Relation(record) == "enemy" and GL.RelationSource(record) ~= "guild" then return false end
    local now = GL.Now()
    local key = "guildkiller:" .. identity.guid
    if lastAlert[key] and now - lastAlert[key] < (settings.alertCooldown or 180) then return true end
    lastAlert[key] = now
    GL.Emit("THREAT_SEEN", identity, "enemy", false)
    local victim = friend and (friend.label or L("un ami"))
        or GL.Bounties and GL.Bounties.MemberName and GL.Bounties.MemberName(killer.actor) or L("un membre")
    local note = L("A tué %s %s."):format(victim, since(killer.time))
    if killer.deaths > 1 then
        note = note .. " " .. (friend and L("%d morts parmi vos amis.") or L("%d morts dans la guilde.")):format(killer.deaths)
    end
    local who = identity.fullName or identity.name or killer.name or L("Joueur connu")
    -- "Rechercher": a wanted notice without gold, posted from the alert itself.
    local action = GL.Bounties and GL.Bounties.Post and {
        label = L("Rechercher"),
        run = function()
            local id, err = GL.Bounties.Post(identity.guid, who, 0)
            if id then
                GL.Print(L("Avis de recherche publié : %s. Sans or, valable 7 jours."):format(who))
            elseif err == "duplicate" then
                GL.Print(L("Une prime ou un avis de recherche existe déjà sur ce joueur."))
            else
                GL.Print(L("L’avis de recherche n’a pas pu être publié."))
            end
        end,
    } or nil
    local title = friend and L("Tueur d’ami") or L("Tueur de guilde")
    local frame = banner(identity.key, "enemy", title, who, note, L("Clic : fiche  •  clic droit : fermer"), function()
        if GL.OpenPlayerDossier then GL.OpenPlayerDossier(identity.guid, nil, who) end
    end, "killer", action, GL.Clean(identity.faction, "string"))
    if not frame then return true end
    if frame.key == identity.key then
        frame.targetName, frame.targetGUID = who, identity.guid
        armTarget(frame)
    end
    -- The horn of a battleground that opens: not the sound of any other alert.
    local sound = alertSound("killer")
    if sound and settings.sounds then GL.Safe(PlaySound, sound, "Master") end
    return true
end
-- After a good group with a player who is not in your book: one click adds them as a friend.
GL.On("COMPANION_SUGGESTION", function(identity, seconds)
    if not GL.Settings().friendAlerts or type(identity) ~= "table" or GL.Get(identity) then return end
    local name = identity.fullName or (identity.name and (identity.name .. (identity.surname and (" " .. identity.surname) or "")))
    banner(identity.key, "friend", L("Bon groupe"), name or L("Joueur connu"),
        L("%d min en groupe avec vous."):format(math.floor((seconds or 0) / 60)),
        L("Clic : l’ajouter en ami  •  clic droit : fermer"), function()
            GL.AdjustReputation(identity, 1, "Groupe apprécié", "manual")
        end, nil, nil, GL.Clean(identity.faction, "string"))
end)

local function guildSighting(target, sight, sameZone)
    local settings = GL.Settings()
    if not settings.guildSightings or not settings.enemyAlerts or GL.IsPvPInstance() then return end
    if type(target) ~= "string" or type(sight) ~= "table" then return end
    -- A call for help is an explicit request: it reaches every member, wherever they are.
    if sight.help then
        if previewToast and previewToast:IsShown() then previewToast:Hide() end
        local frame = makeToast()
        frame.key, frame.relation, frame.source = "guid:" .. target, "enemy", "watch"
        -- A call for help is urgent; the player it names keeps your own relation, or none.
        local own = GL.Get(frame.key)
        frame.person = own and GL.Relation(own) or "neutral"
        frame.guildKey, frame.guildBurst, frame.signal, frame.signalAt, frame.banner = nil, nil, nil, nil, nil
        frame.bounty, frame.bountyIdentity = nil, nil
        frame.sighting, frame.sameZone, frame.expires = sight, sameZone == true, GL.Now() + 10
        frame.hint:SetText(L("Clic : fiche  •  clic droit : fermer"))
        styleToast(frame, styles.enemy)
        refreshToastText(frame, GL.Get(frame.key))
        local known = GL.Get(frame.key)
        frame.targetName, frame.targetGUID = known and known.fullName or sight.name, target
        frame:Show()
        armTarget(frame)
        local sound = alertSound("enemy")
        if sound and settings.sounds then GL.Safe(PlaySound, sound, "Master") end
        return
    end
    local identity = { guid = target, key = "guid:" .. target }
    local record = GL.Get(identity.key)
    local relation = GL.Relation(record or identity)
    local bounty = activeBounty(record or identity)
    local mine = relation == "enemy" or relation == "warning" or bounty ~= nil
    if not mine and not (sameZone and sight.relation == "enemy") then return end
    if record and isGroupmate(record) then return end
    local now = GL.Now()
    -- You see this player yourself right now: the usual alert already told you.
    local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    local seen = record and record.encounters and me and record.encounters.seen[me]
    if seen and now >= seen and now - seen < 30 then return end
    if watchAlerts[target] and now - watchAlerts[target] < 120 then return end
    validateToast()
    if toast and toast:IsShown() and not toast.sighting and not toast.signal then return end
    watchAlerts[target] = now
    if previewToast and previewToast:IsShown() then previewToast:Hide() end
    local frame = makeToast()
    frame.key, frame.relation, frame.source = identity.key, mine and relation ~= "neutral" and relation ~= "friend" and relation or "warning", "watch"
    if bounty then frame.relation = "enemy" end
    -- What the alert's colour and sound say is not the player's relation: yours stays theirs.
    frame.person = relation
    frame.guildKey, frame.guildBurst, frame.signal, frame.signalAt = nil, nil, nil, nil
    frame.bounty, frame.bountyIdentity = nil, nil
    frame.sighting, frame.sameZone, frame.expires, frame.banner = sight, sameZone == true, now + 8, nil
    frame.hint:SetText(L("Clic : fiche  •  clic droit : fermer"))
    styleToast(frame, styles[frame.relation])
    refreshToastText(frame, record)
    frame.targetName, frame.targetGUID = record and record.fullName or sight.name, target
    frame:Show()
    armTarget(frame)
    GL.Trace("watch", identity, "guild")
    local sound = alertSound(frame.relation)
    if sound and settings.sounds then GL.Safe(PlaySound, sound, "Master") end
end
GL.On("GUILD_SIGHTING", guildSighting)

-- Every alert as it shows in play, with its own sound, for tests (/gl test, owner 29/11). The players
-- are invented and nothing is written: not the journal, not the guild, not the bounties. The alerts
-- about a player use the preview's frame (the same frame, never checked against the journal); the
-- banners, the real one.
D.TestKinds = { "ennemi", "mefiance", "ami", "prime", "tueur", "reperage", "aide", "signal", "revanche", "compte",
    "groupe", "gagnee", "paiement", "regler", "cible", "sort" }
local ENEMY, FRIEND, MEMBER = "Bastian Griseforge", "Célestine Longuebrise", "Thalya"
local function sides()
    local mine = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string") == "Horde" and "Horde" or "Alliance"
    return mine, mine == "Horde" and "Alliance" or "Horde"
end
local function example(relation)
    local mine, other = sides()
    local record = { key = "test:" .. relation, fullName = relation == "friend" and FRIEND or ENEMY, guild = "Les Crocs du Couchant",
        reaction = relation, reactionSource = "manual", lastZone = GL.Clean(GL.Safe(GetRealZoneText), "string"),
        faction = relation == "friend" and mine or other, pvp = relation ~= "friend" and { deaths = 3 } or nil }
    if relation ~= "friend" then record.notes = { { text = L("Exemple : m’a attaqué pendant que je pêchais.") } } end
    return record
end
local function nearby(relation, extra, person)
    local frame = makeToast(true)
    frame.key, frame.relation, frame.source, frame.expires = nil, relation, "test", GL.Now() + 6
    frame.person = person or relation
    frame.guildKey, frame.guildBurst, frame.signal, frame.signalAt, frame.sighting, frame.banner = nil, nil, nil, nil, nil, nil
    frame.bounty, frame.bountyIdentity, frame.sameZone = nil, nil, nil
    for field, value in pairs(extra or {}) do frame[field] = value end
    frame.hint:SetText(L(frame.bounty and "Clic : prime  •  clic droit : fermer" or "Clic : fiche  •  clic droit : fermer"))
    styleToast(frame, styles[relation], frame.bounty and "wanted" or nil)
    if frame.signal then
        frame.stripe:SetColorTexture(0.74, 0.57, 0.32, 1)
        frame.title:SetTextColor(0.94, 0.80, 0.57)
    end
    refreshToastText(frame, example(person or relation))
    frame:Show()
    return frame
end
local function sight(help)
    local zone = GL.Clean(GL.Safe(GetRealZoneText), "string") or ""
    return { at = GL.Now(), member = MEMBER, zone = zone, name = ENEMY, relation = "enemy", help = help or nil }
end
local function gold(copper)
    return GL.BountyMoney and GL.BountyMoney(copper) or (math.floor(copper / 10000) .. " " .. L("po"))
end
local tests = {
    ennemi = function() nearby("enemy") return "enemy" end,
    mefiance = function() nearby("warning") return "warning" end,
    ami = function() nearby("friend") return "friend" end,
    -- The usual bounty (owner, 29/11): an enemy of the other side. A bounty never targets your own
    -- faction; a friend of the other side with a bounty would keep the friend's frame, but is rare.
    prime = function()
        local me = GL.Clean(GL.Safe(UnitGUID, "player"), "string") or "test"
        nearby("enemy", { bounty = { owner = me, pot = { [me] = 500000 }, note = L("Exemple : il campe le cimetière.") } })
        return "bounty"
    end,
    reperage = function() nearby("enemy", { sighting = sight(), sameZone = true, expires = GL.Now() + 8 }) return "enemy" end,
    aide = function() nearby("enemy", { sighting = sight(true), sameZone = true, expires = GL.Now() + 10 }) return "enemy" end,
    signal = function() nearby("enemy", { signal = "Cri entendu", signalAt = GL.Now() }) return "signal" end,
    tueur = function()
        local note = L("A tué %s %s."):format(MEMBER, since(GL.Now() - 420)) .. " " .. L("%d morts dans la guilde."):format(3)
        banner("test:killer", "enemy", L("Tueur de guilde"), ENEMY, note, L("Clic : fiche  •  clic droit : fermer"), nil, "killer",
            { label = L("Rechercher"), run = function() GL.Print(L("Test : aucun avis de recherche publié.")) end }, select(2, sides()))
        return "killer"
    end,
    -- A settled score keeps the relation (kit v4): the debt is gone, the enemy is still one.
    revanche = function()
        banner("test:revenge", "enemy", L("Revanche"), ENEMY, L("Dette de %d ramenée à %d."):format(3, 2), nil, nil, nil, nil, select(2, sides()),
            { person = "enemy" })
        return "story"
    end,
    -- A debt wiped out: "Compte réglé" (owner, 29/11: every notification has its test).
    compte = function()
        banner("test:settled", "friend", L("Compte réglé"), ENEMY, L("Sa dette de %d est effacée."):format(3), nil, nil, nil, nil,
            select(2, sides()), { person = "enemy" })
        return "story"
    end,
    -- Gold sent to you for a bounty: the mail waits at the mailbox.
    paiement = function()
        banner("test:sent", "friend", L("Paiement envoyé"), ENEMY,
            L("De l’or vous a été envoyé pour la prime sur %s. Le courrier vous attend à la boîte aux lettres."):format(ENEMY),
            L("Clic : la prime  •  clic droit : fermer"), nil, "wanted", nil, select(2, sides()), { amount = 750000 })
        return "bounty"
    end,
    groupe = function()
        banner("test:group", "friend", L("Bon groupe"), FRIEND, L("%d min en groupe avec vous."):format(42),
            L("Clic : l’ajouter en ami  •  clic droit : fermer"), nil, nil, nil, (sides()))
    end,
    gagnee = function()
        banner("test:won", "friend", L("Prime remportée"), ENEMY,
            L("La guilde vous doit %s. Le courrier arrivera dans votre boîte aux lettres."):format(gold(500000)),
            L("Clic : la prime  •  clic droit : fermer"), nil, "wanted", nil, select(2, sides()), { amount = 500000 })
        return "bounty"
    end,
    cible = function()
        banner("test:targeted", "enemy", L("Vous prend pour cible"), ENEMY, L("Niveau %d"):format(60) .. "   " .. L("Vos morts : %d"):format(3),
            nil, nil, nil, { label = L("Appel à l’aide"), run = function() GL.Print(L("Test : rien n’a été ouvert.")) end }, select(2, sides()),
            { kind = "targeted", danger = true, person = "neutral" })
        return "targeted"
    end,
    -- A real spell's name, as the game writes it (Fireball).
    sort = function()
        banner("test:casting", "enemy", L("Vous cible et lance un sort"), ENEMY, L("Niveau %d"):format(60) .. "   " .. L("Vos morts : %d"):format(3),
            nil, nil, nil, { label = L("Appel à l’aide"), run = function() GL.Print(L("Test : rien n’a été ouvert.")) end }, select(2, sides()),
            { kind = "casting", danger = true, person = "neutral",
                spell = GL.Safe(C_Spell and C_Spell.GetSpellName or GetSpellInfo, 133) or "Fireball" })
        return "casting"
    end,
    regler = function()
        banner("test:due", "warning", L("Prime à régler"), ENEMY,
            L("%s a remporté la prime. Vous lui devez %s : une boîte aux lettres prépare le courrier."):format(MEMBER, gold(500000)),
            L("Clic : la prime  •  clic droit : fermer"), nil, "wanted", nil, select(2, sides()), { amount = 500000 })
        return "bounty"
    end,
}
-- Shows one alert and plays its sound; false for a name it does not know.
function D.TestAlert(kind)
    local show = tests[kind]
    if not show then return false end
    -- The banners keep their turn as in play: a test banner never waits behind an older one.
    if toast and toast:IsShown() then toast:Hide() end
    if previewToast and previewToast:IsShown() then previewToast:Hide() end
    local sound = show()
    sound = sound and alertSound(sound)
    if sound and GL.Settings().sounds then GL.Safe(PlaySound, sound, "Master") end
    return true
end

local function observe(unit, notify, reuseObservation)
    unit = GL.Clean(unit, "string")
    if not unit or not GL.db or GL.IsPvPInstance() then return end
    if not unit:match("^nameplate%d+$") and (not notify or UnitIsVisible) and GL.Safe(UnitIsVisible, unit) ~= true then return end
    local identity = GL.Identity(unit, reuseObservation)
    if identity then
        GL.Trace("observed", identity, unit)
        if GL.SharedDossiers and notify then GL.SharedDossiers.Observe(identity) end
        local record = GL.RecordSeen(identity, true)
        encounterState(record,unit)
        partyWarning(record, unit)
        if notify or (record and GL.Relation(record) == "friend") then alert(identity, unit) end
    elseif notify then
        GL.Trace("unreadable", nil, unit)
    end
    return identity
end

local function removeUnit(unit)
    local entry = visible[unit]
    if entry then
        -- The API may already return nil by REMOVED, so use the stored frame.
        local marker = entry.plate and markers[entry.plate]
        if marker and marker.owner == entry then hideMarker(marker) end
        visible[unit] = nil
    end
end

local function addUnit(unit)
    unit = GL.Clean(unit, "string")
    if not unit or not GL.db then return end
    removeUnit(unit)
    local entry = { unit = unit }
    visible[unit] = entry
    local function update()
        if visible[unit] ~= entry then return end
        entry.plate = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlateForUnit, unit)
        observe(unit, true)
        updateMarker(entry)
    end
    update()
    if C_Timer and C_Timer.After then C_Timer.After(0.25, update) end
end

function D.Refresh(changedRecord, reason)
    if not GL.db or reason == "honor" then return end
    for font, saved in pairs(pendingNames) do
        if not shows(saved.applied, colorOf(font)) then pendingNames[font] = nil
        elseif canChange(font) then
            local ok = pcall(font.SetTextColor, font, unpack(saved.base))
            if ok then pendingNames[font] = nil end
        end
    end
    validateToast()
    if GL.IsPvPInstance() then
        for _, marker in pairs(markers) do hideMarker(marker) end
        return
    end
    for _, entry in pairs(visible) do
        updateMarker(entry, true)
        local record = entry.identity and GL.Get(entry.identity)
        if type(changedRecord) == "table" and record and record.key == changedRecord.key then
            alert(entry.identity, entry.unit)
        end
    end
    observe("target", false, true)
    observe("mouseover", false, true)
    local count = GL.Clean(GL.Safe(GetNumGroupMembers), "number") or 0
    local raid = GL.Safe(IsInRaid) == true
    for i = 1, count > 0 and (raid and math.min(count, 40) or 4) or 0 do
        observe((raid and "raid" or "party") .. i, false, true)
    end
    validateToast()
end

function D.Tooltip(tooltip)
    if not GL.db or tooltip ~= GameTooltip or GL.IsPvPInstance() then return end
    local _, unit = GL.Safe(tooltip.GetUnit, tooltip)
    unit = GL.Clean(unit, "string")
    local identity = unit and GL.Identity(unit)
    local direct = unit and (unit:match("^nameplate%d+$") or not UnitIsVisible or GL.Safe(UnitIsVisible, unit) == true)
    local record = identity and (direct and GL.RecordSeen(identity, true) or GL.Get(identity))
    partyWarning(record, unit)
    if record and GL.Relation(record) == "friend" then alert(identity, unit) end
    if not record or tooltip._grudgeLedgerKey == record.key or GL.IsGroupOnly(record) then return end
    tooltip._grudgeLedgerKey = record.key
    local relation = GL.Relation(record)
    local style = styles[relation]
    tooltip:AddLine(" ")
    tooltip:AddLine("Grudge Ledger — " .. L(style and style.label or "Neutre"),
        style and style.color[1] or 0.85, style and style.color[2] or 0.85,
        style and style.color[3] or 0.85)
    local tags = GL.TagText and GL.TagText(record)
    if tags then tooltip:AddLine(L("Étiquettes : %s"):format(tags), 0.95, 0.82, 0.58, true) end
    tooltip._grudgeLedgerExpanded = not GL.Settings().compactTooltips or GL.Safe(IsShiftKeyDown) == true
    if not tooltip._grudgeLedgerExpanded then
        tooltip:AddLine(L("Maj : notes et bilan PvP"), 0.8, 0.75, 0.64)
        return
    end
    local guild = guildLabel(record, relation)
    if guild then tooltip:AddLine(guild, 0.85, 0.85, 0.85, true) end
    local note = recordNote(record)
    if note then tooltip:AddLine(note, 0.9, 0.85, 0.7, true) end
    tooltip:AddLine(L("Camaraderie : %s"):format(tostring(record.reputation or 0)), 0.85, 0.85, 0.85)
    local pvp = record.pvp or {}
    if (pvp.aggressions or 0) > 0 then
        tooltip:AddLine(L("Agressions") .. " : " .. (pvp.aggressions or 0), 1, 0.6, 0.1, true)
    end
    if (pvp.kills or 0) + (pvp.deaths or 0) > 0 then
        tooltip:AddLine(L("PvP : %d victoire(s), %d mort(s)"):format(pvp.kills or 0, pvp.deaths or 0), 0.85, 0.85, 0.85, true)
    end
end

local function scanPlates()
    local plates = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlates)
    if type(plates) ~= "table" then return end
    for _, plate in ipairs(plates) do
        local unit = GL.Clean(plate.namePlateUnitToken, "string")
            or (plate.UnitFrame and GL.Clean(plate.UnitFrame.unit, "string"))
        if unit and not visible[unit] then addUnit(unit) end
    end
end

local awaitingResurrection
function D.OnEvent(_, event, unit, ...)
    if not GL.db then return end
    if event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
        -- In both native events field 12 is the speaker GUID. Never read chat text.
        indirectSignal(select(11, ...), event == "CHAT_MSG_SAY" and "say" or "yell")
    elseif event == "UNIT_TARGET" then
        unit = GL.Clean(unit, "string")
        if unit and unit:match("^party[1-4]$") and GL.Safe(UnitIsVisible, unit) == true then
            indirectSignal(GL.Safe(UnitGUID, unit .. "target"), "partyTarget")
        end
    elseif event == "MODIFIER_STATE_CHANGED" then
        unit = GL.Clean(unit, "string")
        if GL.Settings().compactTooltips and (unit == "LSHIFT" or unit == "RSHIFT") and GameTooltip and GameTooltip._grudgeLedgerKey
            and GameTooltip:IsShown() and GameTooltip._grudgeLedgerExpanded ~= (GL.Safe(IsShiftKeyDown) == true) then
            local _, token = GL.Safe(GameTooltip.GetUnit, GameTooltip)
            if token and GL.Safe(UnitExists, token) then
                if GameTooltip.RefreshData and (not GameTooltip.GetPrimaryTooltipInfo or GL.Safe(GameTooltip.GetPrimaryTooltipInfo, GameTooltip)) then GL.Safe(GameTooltip.RefreshData, GameTooltip)
                else GL.Safe(GameTooltip.SetUnit, GameTooltip, token) end
            end
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then addUnit(unit) placeReticle()
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        unit = GL.Clean(unit, "string")
        if unit then removeUnit(unit) end
        -- The plate leaves after this event: look again once it is gone.
        if C_Timer and C_Timer.After then C_Timer.After(0, placeReticle) end
    elseif event == "PLAYER_TARGET_CHANGED" then observe("target", true)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then observe("mouseover", true)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        for token in pairs(visible) do removeUnit(token) end
        guildBursts = {}
        nearbyDead,followAlerts={},{}
        signals, latestSignal = {}, nil
        if toast then toast:Hide() end
        if previewToast then previewToast:Hide() end
        scanPlates()
    elseif event == "PLAYER_DEAD" then
        awaitingResurrection = true
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if awaitingResurrection and GL.Safe(UnitIsDeadOrGhost, "player") == false then
            followAlerts={}
            awaitingResurrection, lastAlert, lastSound = nil, {}, nil
            for _, entry in pairs(visible) do entry.recordKey = nil end
            scanPlates()
            D.Refresh()
            observe("target", true)
        end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "GROUP_ROSTER_UPDATE" then D.Refresh()
    end
end

local eventFrame = CreateFrame("Frame", "GrudgeLedgerDisplayEvents")
local listening, lastPrune = false, nil
local function syncSignals()
    local enabled = GL.Settings().indirectAlerts and GL.Settings().enemyAlerts
    if listening == enabled then return end
    listening = enabled
    local method = enabled and eventFrame.RegisterEvent or eventFrame.UnregisterEvent
    for _, event in ipairs({ "UNIT_TARGET", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do GL.Safe(method, eventFrame, event) end
    if not enabled then signals, latestSignal = {}, nil end
end
eventFrame:SetScript("OnEvent", D.OnEvent)
eventFrame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.5 or not GL.db then return end
    elapsed = 0
    -- ponytail: O(visible nameplates) twice a second keeps optional colors compatible
    -- with ThreatPlates updates. Use its update hook if very large crowds prove costly.
    D.Refresh()
    if toast and toast:IsShown() and GL.Now() >= toast.expires then toast:Hide() end
    if #waitingBanners > 0 and not (toast and toast:IsShown()) then
        local next = table.remove(waitingBanners, 1)
        banner(unpack(next, 1, 11))
    end
    if previewToast and previewToast:IsShown() and GL.Now() >= previewToast.expires then previewToast:Hide() end
    -- Every five minutes, the cooldowns long past leave (audit 01/12: one entry per player met for
    -- the whole session). The longest cooldown is the settings' alert cooldown; a friend's absence
    -- counts after 600 seconds.
    local now = GL.Now()
    if not lastPrune or now - lastPrune >= 300 or now < lastPrune then
        lastPrune = now
        local keep = math.max(900, (GL.Settings().alertCooldown or 180) + 60)
        for key, at in pairs(lastAlert) do if now - at > keep or now < at then lastAlert[key] = nil end end
        for key, at in pairs(watchAlerts) do if now - at > 300 or now < at then watchAlerts[key] = nil end end
        for id, seen in pairs(opinionPresence) do
            local recent = false
            for _, at in pairs(seen) do if now - at <= 900 then recent = true end end
            if not recent then opinionPresence[id] = nil end
        end
    end
end)
for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT", "MODIFIER_STATE_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
    GL.Safe(eventFrame.RegisterEvent, eventFrame, event)
end
GL.On("READY", function()
    syncSignals()
    if GameTooltip and GameTooltip.HookScript then
        GL.Safe(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", function(tt) tt._grudgeLedgerKey = nil end)
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            GL.Safe(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, D.Tooltip)
        else GL.Safe(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", D.Tooltip) end
    end
    scanPlates()
end)
GL.On("CHANGED", D.Refresh)
GL.On("BOUNTIES_CHANGED", function()
    D.Refresh()
    observe("target", true)
    observe("mouseover", true)
end)
GL.On("SETTINGS", D.Refresh)
GL.On("SETTINGS", syncSignals)
