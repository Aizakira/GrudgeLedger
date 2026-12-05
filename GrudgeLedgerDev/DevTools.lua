-- Grudge Ledger, outils de test (owner, 29/11): the commands asked for tests and measurements live in
-- this small addon of their own. It is installed on the developers' clients only and never ships in
-- the public package, which then answers these words with its usual list of commands.
local GL = GrudgeLedger
if not GL then return end
local L = GL.L
local commands = {}
GL.DevCommands = commands

-- The alerts' tests by other names: English, and the French with its accents.
local testAliases = { enemy = "ennemi", warning = "mefiance", watch = "mefiance", ["méfiance"] = "mefiance", friend = "ami",
    bounty = "prime", wanted = "prime", killer = "tueur", sighting = "reperage", ["repérage"] = "reperage", help = "aide",
    targeted = "cible", casting = "sort", cast = "sort", revenge = "revanche", group = "groupe", won = "gagnee", ["gagnée"] = "gagnee", due = "regler", ["régler"] = "regler",
    settled = "compte", paid = "paiement", payment = "paiement",
    all = "tout" }
local function lower(text) return ((text or ""):gsub("[A-Z]", string.lower)) end

-- Every alert as in play, with its sound (owner, 29/11); nothing is recorded.
function commands.test(reason)
    local kinds = GL.Display and GL.Display.TestKinds or {}
    local kind = lower(reason)
    kind = testAliases[kind] or kind
    local function run(name)
        if GL.IsPvPInstance() then GL.Print(L("En champ de bataille ou en arène, les alertes ne s’affichent pas.")) return end
        GL.Display.TestAlert(name)
        GL.Print(L("Alerte de test : %s. Rien n’est enregistré."):format(name))
    end
    if kind == "tout" then
        GL.Print(L("Toutes les alertes, une toutes les 9 s."))
        for i, name in ipairs(kinds) do
            if i == 1 or not (C_Timer and C_Timer.After) then run(name)
            else C_Timer.After((i - 1) * 9, function() run(name) end) end
        end
    elseif GL.Display and GL.Display.TestAlert and GL.Display.TestAlert(kind ~= "" and kind or "?") then
        if not GL.Settings().sounds then GL.Print(L("Les sons sont coupés dans les réglages : l’alerte s’affiche sans son.")) end
        GL.Print(L("Alerte de test : %s. Rien n’est enregistré."):format(kind))
    else
        GL.Print(L("Alertes de test : /gl test %s|tout"):format(table.concat(kinds, "|")))
    end
end

-- The guild's enemies seen from a faction, with invented enemies (owner, 27/11); the Guildes page with
-- invented guilds (0.63.0), every state before the guild has shared.
function commands.apercu(reason)
    local side = lower(reason)
    if side == "guildes" or side == "guilds" or side == "gilden" or side == "hermandades" or side == "guildas" then
        if GL.RelationsPages and GL.RelationsPages.PreviewGuilds then GL.RelationsPages.PreviewGuilds(true) end
        return
    end
    if GL.RelationsPages and GL.RelationsPages.PreviewEnemies then
        GL.RelationsPages.PreviewEnemies(side == "alliance" and "alliance" or "horde")
    end
end
commands["aperçu"], commands.preview = commands.apercu, commands.apercu

-- What the guild's members shared about the other guilds, in the chat (0.63.0, to measure).
function commands.avis() if GL.GuildStandings then GL.GuildStandings.Report() end end
-- What the game lets the addon do with maps, and what it lets read about the target.
function commands.carte() if GL.RelationsPages then GL.RelationsPages.MapProbe() end end
function commands.sonde() if GL.ReadingProbe then GL.ReadingProbe() end end

-- Does this client read a compressed image (RLE TGA, the same pixels in about two thirds of the
-- room)? The alert's enemy frame twice: above as shipped, below compressed. Same picture = yes;
-- nothing, green or a smear below = no (owner, 29/11: lighter images, no loss in 4K).
local imageTest
function commands.images()
    if not imageTest then
        imageTest = CreateFrame("Frame", "GrudgeLedgerDevImages", UIParent)
        imageTest:SetSize(600, 300)
        imageTest:SetPoint("CENTER")
        imageTest:SetFrameStrata("DIALOG")
        imageTest:EnableMouse(true)
        local back = imageTest:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.04, 0.03, 0.96)
        local crop = { 16 / 2048, 2032 / 2048, 40 / 512, 472 / 512 }
        for i, file in ipairs({ "Interface\\AddOns\\GrudgeLedger\\Media\\Alerte\\CadreEnnemi",
            "Interface\\AddOns\\GrudgeLedgerDev\\Media\\EssaiCompresse" }) do
            local t = imageTest:CreateTexture(nil, "ARTWORK")
            t:SetTexture(file)
            t:SetTexCoord(crop[1], crop[2], crop[3], crop[4])
            t:SetSize(560, 120)
            t:SetPoint("TOPLEFT", 20, -20 - (i - 1) * 140)
            local label = imageTest:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOPLEFT", t, "TOPRIGHT", -150, 14)
            label:SetText(i == 1 and "TGA" or "TGA RLE")
        end
        imageTest:SetScript("OnMouseUp", function(self) self:Hide() end)
    end
    imageTest:Show()
    GL.Print("Essai d'image compressée : les deux cadres doivent être identiques. Clic pour fermer.")
end

-- An animated portrait in the medallion (owner, 30/11)? The game cannot cut a 3D model round (masks
-- only cut images), so the model sits behind the frame and the ring hides its corners: measured on
-- the textures, 88 to 95 % of the corners outside the opening are covered, and a model's background
-- is clear. Your target three times: today's still portrait, the model behind the enemy frame, the
-- model behind the plain frame (the least covered ring). Follows the target; a click closes it.
local ART = "Interface\\AddOns\\GrudgeLedger\\Media\\Alerte\\"
local CROP = { 16 / 2048, 2032 / 2048, 40 / 512, 472 / 512 }
local portraitTest
local function medallionRow(parent, index, look, animated)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(560, 120)
    row:SetPoint("TOPLEFT", 20, -36 - (index - 1) * 128)
    local back = row:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", 21, -18)
    back:SetSize(84, 84)
    back:SetColorTexture(0.09, 0.063, 0.039, 1)
    local mask = row.CreateMaskTexture and row:CreateMaskTexture()
    if mask then
        mask:SetTexture(ART .. "Masque" .. look, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("TOPLEFT", 21, -18)
        mask:SetSize(84, 84)
        back:AddMaskTexture(mask)
    end
    if animated then
        -- The model is a frame: it draws over its parent's textures, so the frame's art goes in a
        -- frame above it.
        local model = CreateFrame("PlayerModel", nil, row)
        model:SetPoint("TOPLEFT", 21, -18)
        model:SetSize(84, 84)
        model:SetFrameLevel(row:GetFrameLevel() + 1)
        row.model = model
    else
        local face = row:CreateTexture(nil, "BORDER")
        face:SetPoint("TOPLEFT", 21, -18)
        face:SetSize(84, 84)
        if mask then face:AddMaskTexture(mask) end
        row.face = face
    end
    local top = CreateFrame("Frame", nil, row)
    top:SetAllPoints()
    top:SetFrameLevel(row:GetFrameLevel() + 2)
    local art = top:CreateTexture(nil, "ARTWORK")
    art:SetAllPoints()
    art:SetTexture(ART .. "Cadre" .. look)
    art:SetTexCoord(CROP[1], CROP[2], CROP[3], CROP[4])
    local label = top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", 140, 0)
    label:SetText(animated and ("Modèle 3D animé · cadre " .. look) or "Portrait fixe (aujourd'hui) · cadre " .. look)
    return row
end
local function paintPortraits()
    if not portraitTest then return end
    local has = UnitExists("target")
    for _, row in ipairs(portraitTest.rows) do
        if row.model then
            if has then
                row.model:SetUnit("target")
                if row.model.SetPortraitZoom then row.model:SetPortraitZoom(1) end
                row.model:Show()
            else row.model:Hide() end
        elseif row.face then
            if has and SetPortraitTexture then SetPortraitTexture(row.face, "target") else row.face:SetTexture(nil) end
        end
    end
    portraitTest.hint:SetText(has and ("Cible : " .. (UnitName("target") or "?") .. " · clic pour fermer")
        or "Ciblez un joueur (ou un PNJ) · clic pour fermer")
end
function commands.portrait()
    if not portraitTest then
        portraitTest = CreateFrame("Frame", "GrudgeLedgerDevPortraits", UIParent)
        portraitTest:SetSize(600, 36 + 3 * 128 + 8)
        portraitTest:SetPoint("CENTER")
        portraitTest:SetFrameStrata("DIALOG")
        portraitTest:EnableMouse(true)
        local back = portraitTest:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.04, 0.03, 0.96)
        portraitTest.hint = portraitTest:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        portraitTest.hint:SetPoint("TOPLEFT", 20, -12)
        portraitTest.rows = { medallionRow(portraitTest, 1, "Ennemi", false), medallionRow(portraitTest, 2, "Ennemi", true),
            medallionRow(portraitTest, 3, "Neutre", true) }
        portraitTest:RegisterEvent("PLAYER_TARGET_CHANGED")
        portraitTest:SetScript("OnEvent", paintPortraits)
        portraitTest:SetScript("OnMouseUp", function(self) self:Hide() end)
    end
    portraitTest:Show()
    paintPortraits()
    GL.Print("Essai de portrait animé : comparez les trois médaillons, avec plusieurs races et des coiffures hautes.")
end

-- Friends (0.64.0): what the whispers did, and who of your friends answered. To measure in game
-- with a friend who runs the addon: "/gl amisonde salut" greets every connected friend now.
function commands.amisonde(reason)
    local F = GL.Friends
    if not F then return end
    if lower(reason) == "salut" then F.GreetAll() end
    local s = F.Stats()
    GL.Print(("Amis : %d avec l'addon, %d en ligne. Envoyés : %d par Battle.net, %d par chuchotement ; en attente du jeu %d, absents %d, refusés %d, "
        .. "en file %d. Messages lus %d, d'inconnus ignorés %d."):format(s.with, s.online, s.battleNet, s.sent, s.waited, s.offline, s.failed,
        s.queued, s.heard, s.refused))
    local away = 0
    for i, friend in ipairs(F.List()) do
        if friend.connected and i <= 40 then
            GL.Print(("  %s (%s) : %s"):format(friend.name, friend.battleNet and "Battle.net" or "liste du jeu",
                friend.version and ("addon " .. friend.version .. ", répond par " .. (friend.route or "?")) or "addon pas entendu"))
        elseif not friend.connected then
            away = away + 1
        end
    end
    GL.Print(("  Hors ligne ou sur un autre jeu : %d."):format(away))
end

-- An enemy player targets you, then casts (0.66.0): what this client really says. "/gl vise" starts
-- counting, "/gl vise" again prints. To measure with a player of the other side (or any player for the
-- casts), out of combat then in combat. Counts and kinds only, never a name.
local aim
local function kind(value)
    if type(value) == "nil" then return "nil" end
    return (issecretvalue and issecretvalue(value) and "secret " or "lisible ") .. type(value)
end
local function ask(fn, ...)
    if type(fn) ~= "function" then return "absente" end
    local ok, value = pcall(fn, ...)
    return ok and kind(value) or "erreur"
end
local function count(list, key) list[key] = (list[key] or 0) + 1 end
function commands.vise()
    if not aim then
        aim = CreateFrame("Frame")
        aim.elapsed = 0
        aim:SetScript("OnEvent", function(_, event, unit)
            local readable = GL.Clean(unit, "string")
            local token = readable and readable:gsub("%d+", "N") or "unité " .. kind(unit)
            count(aim.events, event .. " " .. token)
            if readable and event ~= "UNIT_TARGET" and GL.Safe(UnitIsPlayer, readable) and not GL.Safe(UnitIsUnit, readable, "player") then
                local fight = InCombatLockdown() and "en combat" or "hors combat"
                count(aim.casts, ("sort (%s) : nom %s, sur moi %s, cible du sort %s"):format(fight, ask(UnitCastingInfo, readable),
                    ask(PlayerIsSpellTarget, readable), ask(UnitSpellTargetName, readable)))
                -- Is their new target known when the cast is told, or only later (0.66.1)?
                local function onMe() return GL.Safe(UnitIsUnit, readable .. "target", "player") == true and "me cible" or "ne me cible pas" end
                local before, guid = onMe(), GL.Clean(GL.Safe(UnitGUID, readable), "string")
                if guid and C_Timer then
                    C_Timer.After(0.4, function()
                        if GL.Clean(GL.Safe(UnitGUID, readable), "string") ~= guid then return end
                        count(aim.casts, ("au départ du sort %s, 0,4 s après %s"):format(before, onMe()))
                    end)
                end
            end
        end)
        aim:SetScript("OnUpdate", function(_, delta)
            aim.elapsed = aim.elapsed + delta
            if aim.elapsed < 0.25 then return end
            aim.elapsed = 0
            for i = 1, 40 do
                local unit = "nameplate" .. i
                if GL.Safe(UnitIsPlayer, unit) and GL.Safe(UnitCanAttack, unit, "player") then
                    local fight = InCombatLockdown() and "en combat" or "hors combat"
                    local mine = GL.Safe(UnitIsUnit, unit .. "target", "player") == true and " (me cible)" or ""
                    count(aim.targets, ("cible (%s) : %s%s"):format(fight, ask(UnitIsUnit, unit .. "target", "player"), mine))
                end
            end
        end)
        aim:Hide()
    end
    if not aim:IsShown() then
        aim.events, aim.casts, aim.targets = {}, {}, {}
        for _, event in ipairs({ "UNIT_TARGET", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do aim:RegisterEvent(event) end
        aim:Show()
        local far = GL.Safe(C_CVar and C_CVar.GetCVar or GetCVar, "nameplateMaxDistance")
        GL.Print(("Mesure lancée (barres de nom visibles jusqu'à : %s). /gl vise pour lire le résultat."):format(tostring(far)))
        return
    end
    aim:UnregisterAllEvents()
    aim:Hide()
    GL.Print("Mesure arrêtée :")
    for _, list in ipairs({ aim.events, aim.targets, aim.casts }) do
        for key, n in pairs(list) do GL.Print(("  %s : %d"):format(key, n)) end
    end
end

-- The guild's enemies' faces (0.66.2): what this client knows of killers you may never have met. The
-- rank of the poster and the game's words, never a name. The game may have to ask its server: the same
-- question again ten seconds later, by itself (04/12: the first answer alone said nothing).
-- Then the whole list in four figures (04/12): the Armory needs the first name and the surname, so a
-- killer told by the first name alone is never looked up, unless the game gives the whole name.
local function wholeName(name) return type(name) == "string" and select(2, GL.SplitName(name)) ~= nil end
local function tellFaces(list, when)
    GL.Print(("Ennemis de la guilde, 30 jours : %d (%s)"):format(#list, when))
    local n = { face = 0, armory = 0, short = 0, given = 0, waiting = 0 }
    for i = 1, #list do
        local target = list[i].target
        if not target then
            if i <= 8 then GL.Print(("  %d : nom seul, sans identifiant"):format(i)) end
        else
            local ok, _, class, _, race, sex, name = pcall(GetPlayerInfoByGUID, target)
            name = ok and GL.Clean(name, "string") or nil
            local record = GL.Get("guid:" .. target)
            local facts = GL.PlayerFacts(target)
            local known = record and record.fullName or list[i].name
            local profile = GL.ArmoryProfile and GL.ArmoryProfile(record or { guid = target, key = "guid:" .. target, name = list[i].name })
            local sheet = profile and (next(profile.gear or {}) or next(profile.stats or {})) and true or false
            local display = GL.MannequinDisplay(record or facts or {}, profile and profile.identity)
            if display then n.face = n.face + 1 end
            if sheet then n.armory = n.armory + 1
            elseif wholeName(known) then n.waiting = n.waiting + 1
            else
                n.short = n.short + 1
                if wholeName(name) then n.given = n.given + 1 end
            end
            if i <= 8 then
                GL.Print(("  %d : %s, jeu : %s %s %s, équipement ou stats : %s, visage : %s, nom : %s"):format(i,
                    record and "dans le carnet" or "jamais vu",
                    tostring(ok and GL.Clean(class)), tostring(ok and GL.Clean(race)), tostring(ok and GL.Clean(sex)),
                    sheet and "oui" or "non", display and "oui" or "non", wholeName(known) and "complet" or "prénom seul"))
            end
        end
    end
    GL.Print(("Bilan : %d visages, %d fiches d’équipement, %d en attente de l’Armurerie, %d au prénom seul (dont %d complétés par le jeu)."):format(
        n.face, n.armory, n.waiting, n.short, n.given))
end
function commands.visages()
    local R = GL.RelationsPages
    local list = R and R.GuildEnemies and R.GuildEnemies(30 * 86400) or {}
    tellFaces(list, "tout de suite")
    if C_Timer and #list > 0 then C_Timer.After(10, function() tellFaces(list, "10 s après") end) end
end
-- What an enemy wears (0.67.0): the game refuses to inspect them, but it dresses a model of them. Does it
-- tell which pieces the model wears? Read on an ally (04/12): yes, and it is the look, not the gear (a
-- hidden cloak comes back as "Cape cachée"). On an enemy: read by itself at the first one targeted, so
-- nobody types a command in front of them; /gl tenue tells the last result again.
local dressed, reading, enemyLines
local enemyTries, enemyDone = 0, false
local function readOutfit(unit, done)
    if not dressed then
        dressed = CreateFrame("DressUpModel", nil, UIParent)
        dressed:SetSize(220, 320)
        dressed:SetPoint("LEFT", 40, 0)
        dressed:EnableMouse(false)
    end
    local hostile = GL.Safe(UnitCanAttack, unit, "player") == true
    local lines = { ("Tenue de la cible (%s, %s) :"):format(hostile and "ennemie" or "non ennemie",
        InCombatLockdown() and "en combat" or "hors combat") }
    local function finish(text, found)
        lines[#lines + 1] = text
        reading = nil
        dressed:Hide()
        done(lines, found or 0)
    end
    reading = true
    dressed:Show()
    GL.Safe(dressed.ClearModel, dressed)
    local ok, loaded = pcall(dressed.SetUnit, dressed, unit)
    if not ok or loaded == false then finish("  modèle refusé par le jeu") return end
    C_Timer.After(2, function()
        local read, list = pcall(dressed.GetItemTransmogInfoList, dressed)
        if not read or type(list) ~= "table" then finish("  pièces : refusées par le jeu") return end
        local found, hidden = 0, 0
        for slot = 1, 19 do
            local info = list[slot]
            local raw = type(info) == "table" and info.appearanceID
            local id = GL.Clean(raw, "number") or 0
            if type(raw) == "number" and GL.Clean(raw) == nil then hidden = hidden + 1 end
            if id > 0 then
                found = found + 1
                local item = C_TransmogCollection and GL.Safe(C_TransmogCollection.GetSourceItemID, id)
                local name = item and GL.Safe(C_Item and C_Item.GetItemNameByID, item)
                lines[#lines + 1] = ("  emplacement %d : apparence %d, objet %s %s"):format(slot, id, tostring(item), tostring(name or ""))
            end
        end
        finish(("  pièces lues : %d, cachées par le jeu : %d"):format(found, hidden), found)
    end)
end
local function tell(lines) for _, line in ipairs(lines) do GL.Print(line) end end
function commands.tenue()
    if GL.Safe(UnitIsPlayer, "target") == true and not reading then
        readOutfit("target", tell)
    elseif enemyLines then
        GL.Print("Dernier ennemi mesuré :")
        tell(enemyLines)
    else
        GL.Print("Aucun ennemi mesuré encore : ciblez-en un en vue, la mesure se fait seule.")
    end
end
-- Three enemies at most per session when the first ones give nothing; a model on screen for two seconds.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_TARGET_CHANGED")
watcher:SetScript("OnEvent", function()
    if enemyDone or reading or GL.Safe(UnitIsPlayer, "target") ~= true or GL.Safe(UnitCanAttack, "target", "player") ~= true then return end
    enemyTries = enemyTries + 1
    readOutfit("target", function(lines, found)
        enemyLines = lines
        GL.Print(("Ennemi mesuré, %d pièces lues. /gl tenue sans cible pour relire."):format(found))
        enemyDone = found > 0 or enemyTries >= 3
    end)
end)
-- The sheets that come with the addon (0.68.0): loaded, how heavy, and how many of the players of this book
-- they cover. Numbers only.
function commands.armurerie()
    local count, made, loading = GL.PublicSheetsInfo()
    local region = GL.ArmoryRegion()
    local folder = "GrudgeLedgerData_" .. (region or "?"):upper()
    if not count then
        local _, reason = GL.Safe(C_AddOns and C_AddOns.IsAddOnLoadable, folder)
        GL.Print(("Armurerie : %s n’est pas chargé (%s)."):format(folder, tostring(reason or "sans raison donnée")))
        return
    end
    GL.Safe(UpdateAddOnMemoryUsage)
    local memory = GL.Clean(GL.Safe(GetAddOnMemoryUsage, folder), "number")
    GL.Print(("Armurerie : %d fiches du %s, %s Ko, chargées en %s ms."):format(count, GL.Safe(date, "%d/%m/%Y", made) or "?",
        memory and ("%.0f"):format(memory) or "?", loading and ("%.0f"):format(loading) or "?"))
    local mine, players, found, fighters, known = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string"), 0, 0, 0, 0
    -- Why an enemy has none: absent from the sheets (and among them, below level 40, where only fighters are read),
    -- or present under another class than the one this book knows.
    local absent, young, otherClass = 0, 0, 0
    local clock = debugprofilestop
    local start = GL.Safe(clock)
    for _, record in pairs(GL.db.players) do
        if record.guid and record.faction and record.faction ~= mine then
            local sheet = GL.PublicSheet(record)
            local fought = record.pvp and ((record.pvp.deaths or 0) > 0 or (record.pvp.kills or 0) > 0)
            players, found = players + 1, found + (sheet and 1 or 0)
            if fought then fighters, known = fighters + 1, known + (sheet and 1 or 0) end
            if not sheet and GL.PublicSheet({ guid = record.guid }) then
                otherClass = otherClass + 1
            elseif not sheet then
                absent = absent + 1
                if (tonumber(record.level) or 0) < 40 then young = young + 1 end
            end
        end
    end
    local spent = start and GL.Safe(clock)
    GL.Print(("Ennemis de ce carnet : %d, dont %d avec une fiche ; ceux que vous avez combattus : %d, dont %d avec une fiche (%s ms pour tous)."):format(
        players, found, fighters, known, spent and ("%.1f"):format(spent - start) or "?"))
    if absent + otherClass > 0 then
        GL.Print(("Sans fiche : %d absents des fiches livrées (dont %d sous le niveau 40 ou de niveau inconnu), %d d’une autre classe que dans ce carnet."):format(
            absent, young, otherClass))
    end
end
-- The players seen by this client, for the survey of the public sheets (Census.lua).
function commands.recensement()
    local players, names, guilds = GL.CensusInfo()
    if not players then GL.Print("Recensement : région inconnue.") return end
    GL.Print(("Recensement : %d joueurs vus avec leur numéro, %d noms donnés par /qui, %d guildes nommées."):format(players, names, guilds))
end
-- Listed under the public commands, on this client only.
GL.DevHelp = L("Outils de test : /gl test, /gl apercu horde|alliance|guildes, /gl avis, /gl carte, /gl sonde, /gl images, /gl portrait, /gl amisonde [salut], /gl vise, /gl visages, /gl tenue, /gl armurerie, /gl recensement, /glprobe")
