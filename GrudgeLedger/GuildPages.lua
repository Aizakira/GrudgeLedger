-- The Guilde book's "Guildes" page and a guild's sheet (0.63.0; plan of 28/11, owner's kit
-- kit-guildes-registre-v1). Both read the guild's opinion of the other guilds, worked out from the
-- lines its members share (GuildStandings.lua, GuildVerdicts.lua): nothing here comes from your own
-- book alone, except the block marked as yours at the foot of a sheet.
-- The list: cards on the kit's parchment, the gold outline and the pointer under the mouse, a
-- state on its tinted label, the labels that give the guild its character, three figures. A click
-- opens the guild's sheet: why the guild stands where it stands, in plain words.
local GL = GrudgeLedger
local UI, Panels, L = GL.UITheme, GL.DossierPanels, GL.L
local R, V = GL.RelationsPages, GL.GuildStandings
local W = 664
local DAY = 86400
local IVORY, INK, SOFT = { 1, 0.94, 0.82 }, UI.theme.ink, UI.theme.inkMuted
local RULE = { 0.40, 0.26, 0.12, 0.40 }
local CARDS, CARD_W, CARD_H = 6, 327, 112

local function form(n, one, many)
    return (n == 1 and L(one) or L(many)):format(n)
end
local function ago(at)
    local delta = math.max(0, GL.Now() - (tonumber(at) or 0))
    if delta < 3600 then return L("il y a %d min"):format(math.max(1, math.floor(delta / 60))) end
    if delta < DAY then return L("il y a %d h"):format(math.floor(delta / 3600)) end
    return L("il y a %d j"):format(math.floor(delta / DAY))
end
local function width(label)
    return GL.Safe(label.GetStringWidth, label) or 0
end
-- A zero steps back: "0 · 2 · 0" reads as its 2 (design critique, 28/11).
local function dim(label, faint)
    if faint then label:SetTextColor(SOFT[1], SOFT[2], SOFT[3], 0.5) else label:SetTextColor(INK[1], INK[2], INK[3], 1) end
end
-- A state on the kit's label, tinted with the state's colour (the kit draws one, in grey here).
local function badge(parent, size)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(60, size + 6)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    b.art:SetTexture(GL.Art.GuildLabel)
    b.art:SetTexCoord(2 / 128, 126 / 128, 2 / 32, 30 / 32)
    b.word = Panels.Text(b, 0, -3, 60, size, true, IVORY)
    b.word:SetJustifyH("CENTER")
    GL.Safe(b.word.SetWordWrap, b.word, false)
    return b
end
local function paintBadge(b, state)
    local s = V.States[state] or V.States.quiet
    -- Wide enough for its word in every language: a field too narrow shows nothing in the game.
    b.word:SetWidth(300)
    b.word:SetText(L(s.label))
    local w = math.max(50, math.floor(width(b.word) + 20))
    b:SetWidth(w)
    b.word:SetWidth(w)
    b.art:SetVertexColor(s.color[1], s.color[2], s.color[3], 1)
    b.word:SetTextColor(unpack(s.ink or IVORY))
    b.state = state
    return w
end
-- The labels of a guild, the most telling first: as many as fit in the room, never cut.
local function tagLine(label, verdict, room, most)
    local names = {}
    for i = 1, math.min(most, #verdict.tags) do names[i] = L(V.Tags[verdict.tags[i]]) end
    while #names > 0 do
        local text = table.concat(names, " · ")
        Panels.Fit(label, text, room, 11, 9, false)
        if width(label) <= room then return text end
        names[#names] = nil
    end
    label:SetText("")
    return ""
end
-- The three figures of a card: what the guild did to us, or what ties us to it.
local function figures(g)
    if V.States[g.verdict.state].friendly or (g.deaths + g.kills + g.aggressions == 0 and g.pour + g.contre > 0) then
        return { { g.pour, "voix pour", "voix pour" }, { g.contre, "voix contre", "voix contre" },
            { g.groups, "groupe", "groupes" } }
    end
    return { { g.touched, "membre touché", "membres touchés" }, { g.deaths, "mort", "morts" }, { g.kills, "victoire", "victoires" } }
end
local function crestOf(g)
    return { key = g.key, name = g.name, realm = g.realm, faction = g.faction }
end
local function tooltip(owner, g, sharing)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText((UI.plain(g.name)), 1, 1, 1)
    GameTooltip:AddLine(V.Reason(g, g.verdict), 1, 0.82, 0.55, true)
    if g.last and g.last > 0 then GameTooltip:AddLine(L("Dernier combat : %s"):format(ago(g.last)), 0.8, 0.8, 0.8, true) end
    GameTooltip:AddLine(form(sharing, "D’après %d joueur", "D’après %d joueurs"), 0.8, 0.8, 0.8, true)
    local friendly, hostile = V.States[g.verdict.state].friendly, V.States[g.verdict.state].hostile
    if (g.mine == "pour" and hostile) or (g.mine == "contre" and friendly) then
        GameTooltip:AddLine(L("Votre avis personnel diffère de celui de la guilde."), 1, 0.6, 0.5, true)
    end
    GameTooltip:Show()
end

local VIEWS = { { "all", "Toutes les relations" }, { "threats", "Menaces" }, { "victims", "Victimes" }, { "against", "Mal vues" },
    { "friends", "Amies" } }
local SIDES = { { "both", "Les deux factions" }, { "Alliance", "Alliance" }, { "Horde", "Horde" } }
local ORDER = { war = 1, hostile = 2, disliked = 3, split = 4, allied = 5, liked = 6, quiet = 7 }
local KEEP = {
    all = function() return true end,
    threats = function(g) return g.threat > 0 end,
    victims = function(g) return g.hold ~= nil and g.hold > 0.5 and g.kills > 0 end,
    against = function(g) return g.contre > 0 end,
    friends = function(g) return g.pour > 0 end,
}
local SORT = {
    all = function(a, b)
        local x, y = ORDER[a.verdict.state], ORDER[b.verdict.state]
        if x ~= y then return x < y end
        if a.threat ~= b.threat then return a.threat > b.threat end
        if a.pour ~= b.pour then return a.pour > b.pour end
        return a.key < b.key
    end,
    threats = function(a, b)
        if a.threat ~= b.threat then return a.threat > b.threat end
        return a.key < b.key
    end,
    victims = function(a, b)
        if a.dealt ~= b.dealt then return a.dealt > b.dealt end
        return a.key < b.key
    end,
    against = function(a, b)
        if a.contre ~= b.contre then return a.contre > b.contre end
        return a.key < b.key
    end,
    friends = function(a, b)
        if a.pour ~= b.pour then return a.pour > b.pour end
        return a.key < b.key
    end,
}
-- The guilds of the page: the view, the faction, the search.
function R.GuildCards(view, side, query)
    local list, sharing, unknown = V.Guilds()
    local kept = {}
    query = type(query) == "string" and query ~= "" and query:lower() or nil
    for _, g in ipairs(list) do
        if KEEP[view](g) and (side == "both" or g.faction == side) and (not query or g.name:lower():find(query, 1, true)) then
            kept[#kept + 1] = g
        end
    end
    table.sort(kept, SORT[view])
    return kept, sharing, unknown, #list
end
-- A choice dressed for the page: the book's parchment button, the small triangle in ink.
local function dress(button, text)
    button.arrow:SetTexture(GL.Art.Wanted .. "Triangle")
    button.arrow:SetSize(9, math.floor(9 / GL.Art.WantedRatio.Triangle + 0.5))
    button.arrow:SetVertexColor(0.24, 0.14, 0.07, 1)
    button:SetText(text)
    local size = 13
    UI.journalFont(button.caption, "GameFontHighlightSmall", size)
    while size > 9 and width(button.caption) > button:GetWidth() - 36 do
        size = size - 1
        UI.journalFont(button.caption, "GameFontHighlightSmall", size)
    end
end

function R.BuildGuilds(host)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints()
    page.view, page.side, page.number = 1, 1, 1
    page.title = Panels.Text(page, 0, -18, 400, 21, true)
    page.lead = Panels.Text(page, 0, -47, W, 13, false, SOFT)
    -- The search, like the rivalries', on a parchment field, with the game's own magnifier.
    page.search = CreateFrame("EditBox", nil, page)
    page.search:SetPoint("TOPLEFT", 0, -74)
    page.search:SetSize(250, 24)
    page.search:SetAutoFocus(false)
    page.search:SetMaxLetters(40)
    UI.styleInput(page.search, false, true)
    page.search:SetTextInsets(28, 6, 3, 3)
    -- The kit's field over the book's own: its brown edge and its cut corners.
    page.field = page.search:CreateTexture(nil, "BACKGROUND", nil, 2)
    page.field:SetPoint("TOPLEFT", -2, 2)
    page.field:SetPoint("BOTTOMRIGHT", 2, -2)
    page.field:SetTexture(GL.Art.GuildField)
    page.field:SetTexCoord(2 / 256, 254 / 256, 2 / 32, 30 / 32)
    page.glass = page.search:CreateTexture(nil, "OVERLAY")
    page.glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    page.glass:SetSize(14, 14)
    page.glass:SetPoint("LEFT", 8, -1)
    page.glass:SetVertexColor(0.30, 0.19, 0.10, 1)
    page.searchHint = UI.label(page.search, L("Rechercher une guilde…"), nil, 28, -5, 210)
    -- Readable on the parchment (design critique, 28/11: the book's pale hint was 1.5 to 1 here).
    page.searchHint:SetTextColor(SOFT[1], SOFT[2], SOFT[3], 0.7)
    local function apply()
        page.query = page.search:GetText():match("^%s*(.-)%s*$")
        page.number = 1
        R.Refresh()
    end
    page.search:SetScript("OnEnterPressed", function(self)
        apply()
        self:ClearFocus()
    end)
    page.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    page.search:SetScript("OnTextChanged", function(self)
        if self:GetText():find("%S") then page.searchHint:Hide() else page.searchHint:Show() end
        apply()
    end)
    page.viewButton = R.Chooser(page, VIEWS, function() return page.view end, function(i)
        page.view, page.number = i, 1
        R.Refresh()
    end, true)
    page.viewButton:ClearAllPoints()
    page.viewButton:SetPoint("TOPLEFT", 262, -73)
    page.sideButton = R.Chooser(page, SIDES, function() return page.side end, function(i)
        page.side, page.number = i, 1
        R.Refresh()
    end, true)
    page.sideButton:ClearAllPoints()
    page.sideButton:SetPoint("TOPLEFT", 440, -73)
    page.cards = {}
    for i = 1, CARDS do
        local card = CreateFrame("Button", nil, page)
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", ((i - 1) % 2) * (CARD_W + 10), -108 - math.floor((i - 1) / 2) * (CARD_H + 8))
        card.paper = card:CreateTexture(nil, "BACKGROUND")
        card.paper:SetAllPoints()
        card.paper:SetTexture(GL.Art.GuildCard)
        card.paper:SetTexCoord(2 / 512, 510 / 512, 2 / 256, 254 / 256)
        -- Under the mouse: the kit's gold outline, cut like the card, and its pointer on the left edge.
        card.gold = card:CreateTexture(nil, "HIGHLIGHT")
        card.gold:SetAllPoints()
        card.gold:SetTexture(GL.Art.GuildCardGold)
        card.gold:SetTexCoord(2 / 512, 510 / 512, 2 / 256, 254 / 256)
        GL.Safe(card.gold.SetBlendMode, card.gold, "BLEND")
        card.pointer = card:CreateTexture(nil, "HIGHLIGHT")
        card.pointer:SetTexture(GL.Art.GuildPointer)
        card.pointer:SetTexCoord(2 / 32, 30 / 32, 2 / 64, 62 / 64)
        card.pointer:SetSize(10, 18)
        card.pointer:SetPoint("RIGHT", card, "LEFT", 6, 0)
        GL.Safe(card.pointer.SetBlendMode, card.pointer, "BLEND")
        card.crest = R.CrestFrame(card, 84)
        card.crest:SetPoint("TOPLEFT", 12, -14)
        card.name = Panels.Text(card, 104, -8, 213, 18, true)
        card.name:SetHeight(28)
        GL.Safe(card.name.SetJustifyV, card.name, "TOP")
        card.badge = badge(card, 12)
        card.badge:SetPoint("TOPLEFT", 104, -37)
        card.tags = Panels.Text(card, 104, -41, 150, 11, false, SOFT)
        card.cells = {}
        for c = 1, 3 do
            local x = 104 + (c - 1) * 71
            local cell = { value = Panels.Text(card, x, -61, 71, 16, true), label = Panels.Text(card, x + 1, -80, 69, 11, false, SOFT) }
            cell.value:SetJustifyH("CENTER")
            cell.label:SetJustifyH("CENTER")
            cell.label:SetHeight(26)
            GL.Safe(cell.label.SetWordWrap, cell.label, true)
            GL.Safe(cell.label.SetJustifyV, cell.label, "TOP")
            GL.Safe(cell.value.SetWordWrap, cell.value, false)
            if c > 1 then
                cell.rule = card:CreateTexture(nil, "ARTWORK")
                cell.rule:SetColorTexture(unpack(RULE))
                cell.rule:SetSize(1, 34)
                cell.rule:SetPoint("TOPLEFT", x, -63)
            end
            card.cells[c] = cell
        end
        card:SetScript("OnClick", function(self)
            if self.guild then R.OpenGuildSheet(self.guild.name, self.guild.realm, self.guild.faction) end
        end)
        card:SetScript("OnEnter", function(self)
            if self.guild then tooltip(self, self.guild, page.sharing or 1) end
        end)
        card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        page.cards[i] = card
    end
    page.empty = Panels.Text(page, 0, -130, W, 13, false, SOFT)
    page.empty:SetHeight(60)
    GL.Safe(page.empty.SetWordWrap, page.empty, true)
    GL.Safe(page.empty.SetJustifyV, page.empty, "TOP")
    page.foot = Panels.Text(page, 0, -474, 440, 12, false, SOFT)
    GL.Safe(page.foot.SetWordWrap, page.foot, false)
    page.previous = UI.button(page, "‹", 464, -468, 40, function()
        page.number = page.number - 1
        R.Refresh()
    end, nil, true)
    page.count = Panels.Text(page, 506, -474, 116, 12, false, SOFT)
    page.count:SetJustifyH("CENTER")
    page.next = UI.button(page, "›", 624, -468, 40, function()
        page.number = page.number + 1
        R.Refresh()
    end, nil, true)
    return page
end
function R.PaintGuilds(page)
    page.title:SetText(L("Guildes"))
    page.lead:SetText(L("L’avis de la guilde sur les autres, calculé depuis les carnets de ses membres. Personne ne le décide."))
    dress(page.viewButton, L(VIEWS[page.view][2]))
    dress(page.sideButton, L(SIDES[page.side][2]))
    local list, sharing, unknown, all = R.GuildCards(VIEWS[page.view][1], SIDES[page.side][1], page.query)
    page.sharing = sharing
    local pages = math.max(1, math.ceil(#list / CARDS))
    page.number = math.max(1, math.min(page.number or 1, pages))
    local first = (page.number - 1) * CARDS
    for i, card in ipairs(page.cards) do
        local g = list[first + i]
        card.guild = g
        if g then
            R.PaintCrest(card.crest, crestOf(g))
            Panels.Fit(card.name, (UI.plain(g.name)), 213, 18, 12, true)
            local w = paintBadge(card.badge, g.verdict.state)
            card.tags:ClearAllPoints()
            card.tags:SetPoint("TOPLEFT", 104 + w + 8, -41)
            card.tags:SetWidth(213 - w - 8)
            card.tagText = tagLine(card.tags, g.verdict, 213 - w - 8, 2)
            for c, figure in ipairs(figures(g)) do
                card.cells[c].value:SetText(tostring(figure[1]))
                dim(card.cells[c].value, figure[1] == 0)
                card.cells[c].label:SetText(figure[1] == 1 and L(figure[2]) or L(figure[3]))
            end
            card:Show()
        else
            card:Hide()
        end
    end
    local foot = { form(sharing, "D’après %d joueur", "D’après %d joueurs") }
    if unknown.deaths > 0 then foot[#foot + 1] = form(unknown.deaths, "%d mort sans guilde connue", "%d morts sans guilde connue") end
    if V.preview then table.insert(foot, 1, L("Exemple")) end
    page.foot:SetText(all > 0 and table.concat(foot, " · ") or "")
    if all == 0 then
        page.empty:SetText(L("Aucun membre n’a encore rien partagé sur les autres guildes. Les combats et les avis de chacun rempliront cette page."))
    elseif #list == 0 then
        page.empty:SetText(L("Aucune guilde ne correspond."))
    else
        page.empty:SetText("")
    end
    page.previous:SetEnabled(page.number > 1)
    page.next:SetEnabled(page.number < pages)
    page.count:SetText(#list > CARDS and L("Page %d sur %d"):format(page.number, pages) or "")
    if #list > CARDS then
        page.previous:Show()
        page.next:Show()
    else
        page.previous:Hide()
        page.next:Hide()
    end
end

-- A guild's sheet (owner, 28/11: "comme une page de joueur, mais en mode page de guilde"). Its name
-- is read, never typed. From top to bottom: who they are and where the guild stands with them,
-- why in plain words, the month's figures, what the members think (counts, never names), what is
-- known of them, who of ours they hurt (the facts are named), and your own opinion, marked as yours.
local STANCES = { { "friend", "Amie" }, { "warning", "Méfiance" }, { "enemy", "Ennemie" }, { "neutral", "Neutre" } }
local function rows(page, x, y, labels, w)
    local list = {}
    for i = 1, labels do
        local row = { label = Panels.Text(page, x, y - (i - 1) * 20, w, 12, false, SOFT),
            value = Panels.Text(page, x, y - (i - 1) * 20, w, 12, true) }
        row.value:SetJustifyH("RIGHT")
        GL.Safe(row.label.SetWordWrap, row.label, false)
        GL.Safe(row.value.SetWordWrap, row.value, false)
        row.rule = page:CreateTexture(nil, "ARTWORK")
        row.rule:SetColorTexture(RULE[1], RULE[2], RULE[3], 0.22)
        row.rule:SetSize(w, 1)
        row.rule:SetPoint("TOPLEFT", x, y - (i - 1) * 20 - 17)
        list[i] = row
    end
    return list
end
local function fill(list, values)
    for i, row in ipairs(list) do
        local pair = values[i]
        row.label:SetText(pair and pair[1] or "")
        row.value:SetText(pair and tostring(pair[2]) or "")
        dim(row.value, pair ~= nil and pair[2] == 0)
        if pair then row.rule:Show() else row.rule:Hide() end
    end
end
local function mapName(id)
    local info = id and C_Map and GL.Safe(C_Map.GetMapInfo, id)
    return type(info) == "table" and type(info.name) == "string" and info.name or nil
end
-- The one of them who killed the most of ours: the name a member's book or the guild's fights give.
local function hunterName(g)
    if g.hunterName then return g.hunterName end
    local record = g.hunter and GL.Get and GL.Get("guid:" .. g.hunter)
    if type(record) == "table" and (record.fullName or record.name) then return record.fullName or record.name end
    for _, enemy in ipairs(g.hunter and R.GuildEnemies and R.GuildEnemies(0) or {}) do
        if enemy.target == g.hunter and enemy.name then return enemy.name end
    end
end
local function victims(g)
    local list = {}
    for actor, v in pairs(g.victims or {}) do
        local name = v.mine and L("Vous") or v.name or (GL.Bounties and GL.Bounties.MemberName and GL.Bounties.MemberName(actor))
        list[#list + 1] = { name = type(name) == "string" and name ~= "" and (UI.plain(name)):match("^[^-]+") or nil,
            deaths = v.deaths or 0, order = tostring(actor) }
    end
    table.sort(list, function(a, b)
        if a.deaths ~= b.deaths then return a.deaths > b.deaths end
        return a.order < b.order
    end)
    local names, others = {}, 0
    for _, v in ipairs(list) do
        if v.name and #names < 8 then names[#names + 1] = v.deaths > 0 and ("%s (%d)"):format(v.name, v.deaths) or v.name else others = others + 1 end
    end
    local text = table.concat(names, ", ")
    if others > 0 then text = text .. (text ~= "" and " " or "") .. L("+%d"):format(others) end
    return text
end
function R.OpenGuildSheet(name, realm, faction)
    local key, clean, server = GL.GuildIdentity(name, realm)
    if not key then return nil end
    R.sheetGuild = { key = key, name = clean, realm = server, faction = faction }
    return R.Open("guildsheet")
end
function R.BuildGuildSheet(host)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints()
    page.back = UI.button(page, "‹", 0, 0, 32, function() R.Open("guilds") end, nil, true)
    page.backWord = Panels.Text(page, 38, -7, 200, 12, false, SOFT)
    page.crest = R.CrestFrame(page, 96)
    page.crest:SetPoint("TOPLEFT", 0, -36)
    page.name = Panels.Text(page, 112, -36, W - 112, 22, true)
    GL.Safe(page.name.SetWordWrap, page.name, false)
    page.meta = Panels.Text(page, 112, -64, W - 112, 12, false, SOFT)
    page.badge = badge(page, 13)
    page.badge:SetPoint("TOPLEFT", 112, -84)
    page.tags = Panels.Text(page, 112, -88, 300, 12, false, SOFT)
    page.reason = Panels.Text(page, 112, -111, W - 112, 13, false, INK)
    page.reason:SetHeight(34)
    GL.Safe(page.reason.SetWordWrap, page.reason, true)
    GL.Safe(page.reason.SetJustifyV, page.reason, "TOP")
    local function heading(x, y, w)
        local rule = page:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(unpack(RULE))
        rule:SetSize(w, 1)
        rule:SetPoint("TOPLEFT", x, y - 18)
        return Panels.Text(page, x, y, w, 13, true)
    end
    page.monthHeading = heading(0, -152, W)
    page.cells = {}
    for c = 1, 5 do
        local x = (c - 1) * 133
        local cell = { value = Panels.Text(page, x, -176, 132, 20, true), label = Panels.Text(page, x, -200, 132, 11, false, SOFT) }
        cell.value:SetJustifyH("CENTER")
        cell.label:SetJustifyH("CENTER")
        page.cells[c] = cell
    end
    page.voicesHeading = heading(0, -232, 318)
    page.voices = rows(page, 0, -256, 5, 318)
    page.knownHeading = heading(346, -232, 318)
    page.known = rows(page, 346, -256, 6, 318)
    -- Their hunter's line opens that player's sheet.
    page.hunter = CreateFrame("Button", nil, page)
    page.hunter:SetPoint("TOPLEFT", 346, -274)
    page.hunter:SetSize(318, 20)
    local hover = page.hunter:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.49, 0.32, 0.13, 0.14)
    page.hunter:SetScript("OnClick", function(self)
        if self.guid and GL.OpenPlayerDossier then
            GL.OpenPlayerDossier(self.guid, function() R.Open("guildsheet") end, self.name)
        end
    end)
    page.hurtHeading = heading(0, -382, W)
    page.hurt = Panels.Text(page, 0, -406, W, 12, false, INK)
    page.hurt:SetHeight(18)
    GL.Safe(page.hurt.SetWordWrap, page.hurt, false)
    page.ownHeading = heading(0, -432, W)
    -- On the heading's line, at its right: your own book with this guild (owner, 28/11: under the
    -- buttons it lay on the paper's torn edge).
    page.ownLead = Panels.Text(page, 70, -434, W - 70, 12, false, SOFT)
    page.ownLead:SetJustifyH("RIGHT")
    GL.Safe(page.ownLead.SetWordWrap, page.ownLead, false)
    page.stances = {}
    for i, stance in ipairs(STANCES) do
        page.stances[i] = UI.button(page, L(stance[2]), (i - 1) * 98, -454, 94, function()
            local guild = R.sheetGuild
            if guild and not V.preview then GL.SetGuildReaction(guild.name, stance[1], nil, guild.realm) end
        end, true, true)
        page.stances[i]:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L("Votre avis compte pour une voix dans celui de la guilde."), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        page.stances[i]:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    page.note = CreateFrame("EditBox", nil, page)
    page.note:SetPoint("TOPLEFT", 398, -455)
    page.note:SetSize(228, 24)
    page.note:SetAutoFocus(false)
    -- As long as the book allows a guild's note (2 000 bytes): an older, longer note is never cut here.
    page.note:SetMaxLetters(2000)
    GL.Safe(page.note.SetMaxBytes, page.note, 2000)
    UI.styleInput(page.note, false, true)
    page.note:SetTextInsets(8, 6, 3, 3)
    page.noteHint = UI.label(page.note, L("Votre note sur cette guilde…"), nil, 8, -5, 212)
    page.noteHint:SetTextColor(SOFT[1], SOFT[2], SOFT[3], 0.7)
    local function keepNote()
        local guild = R.sheetGuild
        if not guild or V.preview then return end
        local rule = GL.GetGuildRule(guild.name, guild.realm)
        local text = page.note:GetText() or ""
        if text == (rule and rule.note or "") then return end
        GL.SetGuildReaction(guild.name, rule and rule.reaction or "neutral", text, guild.realm)
    end
    page.note:SetScript("OnEnterPressed", function(self)
        keepNote()
        self:ClearFocus()
    end)
    page.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    page.note:SetScript("OnEditFocusLost", keepNote)
    page.note:SetScript("OnTextChanged", function(self)
        if self:GetText() ~= "" then page.noteHint:Hide() else page.noteHint:Show() end
    end)
    return page
end
function R.PaintGuildSheet(page)
    local guild = R.sheetGuild
    if not guild then
        -- No guild chosen (the page asked for by its name): the list.
        if page:IsShown() then R.Open("guilds") end
        return
    end
    local list, sharing = V.Guilds()
    local g
    for _, entry in ipairs(list) do
        if entry.key == guild.key then g = entry end
    end
    -- A guild no member spoke of: an empty sheet, where your own opinion can still be given.
    local known = g ~= nil
    g = g or { key = guild.key, name = guild.name, realm = guild.realm, faction = guild.faction, deaths = 0, kills = 0, aggressions = 0,
        week = 0, provoked = 0, packed = 0, groups = 0, last = 0, since = 0, friends = 0, grudges = 0, pour = 0, contre = 0, members = 0,
        touched = 0, suffered = 0, dealt = 0, threat = 0, victims = {}, verdict = { state = "quiet", tags = {} } }
    page.backWord:SetText(L("Guildes"))
    R.PaintCrest(page.crest, crestOf(g))
    Panels.Fit(page.name, (UI.plain(g.name)), W - 112, 22, 13, true)
    local meta = {}
    if g.faction then meta[#meta + 1] = L(g.faction) end
    meta[#meta + 1] = (UI.plain(g.realm or ""))
    meta[#meta + 1] = form(sharing, "D’après %d joueur", "D’après %d joueurs")
    if V.preview then meta[#meta + 1] = L("Exemple") end
    page.meta:SetText(table.concat(meta, " · "))
    local w = paintBadge(page.badge, g.verdict.state)
    page.tags:ClearAllPoints()
    page.tags:SetPoint("TOPLEFT", 112 + w + 10, -88)
    page.tags:SetWidth(W - 112 - w - 10)
    page.tagText = tagLine(page.tags, g.verdict, W - 112 - w - 10, 5)
    page.reason:SetText(known and V.Reason(g, g.verdict) or L("Aucun membre n’a encore rien partagé sur cette guilde."))
    page.monthHeading:SetText(L("Ces 30 derniers jours"))
    local month = { { g.touched, "membre touché", "membres touchés" }, { g.deaths, "mort", "morts" }, { g.kills, "victoire", "victoires" },
        { g.aggressions, "agression", "agressions" }, { g.groups, "groupe partagé", "groupes partagés" } }
    for c, figure in ipairs(month) do
        page.cells[c].value:SetText(tostring(figure[1]))
        dim(page.cells[c].value, figure[1] == 0)
        Panels.Fit(page.cells[c].label, figure[1] == 1 and L(figure[2]) or L(figure[3]), 130, 11, 9, false)
    end
    page.voicesHeading:SetText(L("Ce qu’en pensent les membres"))
    fill(page.voices, { { L("Voix pour"), g.pour }, { L("Voix contre"), g.contre }, { L("Sans avis"), math.max(0, sharing - g.pour - g.contre) },
        { L("Amis parmi eux"), g.friends }, { L("Rancunes déclarées"), g.grudges } })
    page.knownHeading:SetText(L("Ce que l’on sait d’eux"))
    local hunter = g.hunter and hunterName(g)
    local facts = { { L("Leur terrain"), mapName(g.map) and (UI.plain(mapName(g.map))) or L("inconnu") } }
    facts[2] = { L("Leur chasseur"), g.hunter and ((hunter and (UI.plain(hunter)) or L("inconnu")) .. " · "
        .. form(g.hunterDeaths or 0, "%d mort", "%d morts")) or L("aucun") }
    facts[3] = { L("Morts face à plusieurs d’entre eux"), g.packed }
    facts[4] = { L("Morts dans un combat ouvert par nous"), g.provoked }
    facts[5] = { L("Premier fait connu"), g.since > 0 and ago(g.since) or L("inconnu") }
    facts[6] = { L("Dernier combat"), g.last > 0 and ago(g.last) or L("aucun") }
    fill(page.known, facts)
    page.hunter.guid, page.hunter.name = g.hunter, hunter
    -- A line that opens a sheet is written like the book's links.
    if g.hunter then page.known[2].value:SetTextColor(unpack(UI.theme.red)) end
    if g.hunter then page.hunter:Show() else page.hunter:Hide() end
    page.hurtHeading:SetText(L("Les nôtres touchés"))
    local hurt = victims(g)
    Panels.Fit(page.hurt, hurt ~= "" and hurt or L("Personne."), W, 12, 10, false)
    page.ownHeading:SetText(L("À vous"))
    local rule = not V.preview and GL.GetGuildRule(guild.name, guild.realm) or nil
    for i, stance in ipairs(STANCES) do
        UI.selectButton(page.stances[i], (rule and rule.reaction or "neutral") == stance[1])
    end
    if not (page.note.HasFocus and page.note:HasFocus()) then page.note:SetText(rule and rule.note or "") end
    local own
    for _, row in ipairs(not V.preview and GL.GuildStatistics() or {}) do
        if row.key == guild.key then own = row end
    end
    local mine = own and (L("Votre carnet, depuis toujours :") .. " " .. L("%d morts · %d agressions"):format(own.deaths or 0,
        own.aggressions or 0) .. " · " .. L("Vaincue %d fois"):format(own.kills or 0))
    -- Smaller rather than cut, beside the heading (the German line is the longest).
    Panels.Fit(page.ownLead, V.preview and L("Exemple : rien n’est enregistré.") or mine or "", W - 70, 12, 9, false)
end
-- "/gl apercu guildes": the pages with invented guilds, until the book is closed.
function R.PreviewGuilds(on)
    V.preview, V.previewed = on and true or nil, nil
    R.OpenGuild("guilds")
    local f = R.guildWindow
    if f and not f.guildPreviewHooked then
        f.guildPreviewHooked = true
        f:HookScript("OnHide", function() V.preview, V.previewed = nil, nil end)
    end
    R.Refresh()
end
