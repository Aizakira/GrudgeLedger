-- Menu API integration adapted from Worth Remembering by Kyle (GPL-3.0).
-- Direct relations and one-step reputation changes share the same player record.
local GL = GrudgeLedger
local L = GL.L
if not (Menu and Menu.ModifyMenu) then return end

local tags = {
    "MENU_UNIT_PLAYER", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS",
    "MENU_UNIT_PARTY", "MENU_UNIT_RAID", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_FRIEND",
    "MENU_UNIT_FRIEND_OFFLINE", "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",
    "MENU_UNIT_COMMUNITIES_WOW_MEMBER", "MENU_UNIT_GUILD", "MENU_UNIT_GUILD_OFFLINE",
    "MENU_UNIT_CHAT_ROSTER",
    -- Forever's friend list is Battle.net's: its menus are the ones a friend opens (0.64.2).
    "MENU_UNIT_BN_FRIEND", "MENU_UNIT_RECENT_ALLY", "MENU_UNIT_RECENT_ALLY_OFFLINE",
}

-- A Battle.net friend: the menu only knows the account, the game says which character is playing.
local function fromBattleNet(account)
    local info = C_BattleNet and GL.Safe(C_BattleNet.GetAccountInfoByID, account)
    local game = type(info) == "table" and GL.Clean(info.gameAccountInfo, "table")
    local name, guid = game and GL.Clean(game.characterName, "string"), game and GL.Clean(game.playerGuid, "string")
    -- Another game's character has no identifier of a player here.
    if not name or name == "" or not guid or not guid:match("^Player%-") then return nil end
    return name, guid
end

local function fromName(full, suffix, guid)
    full = GL.Clean(full, "string")
    suffix = GL.Clean(suffix, "string")
    guid = GL.Clean(guid, "string")
    if not full or full == "" then return nil end
    -- The chat's links write "First-Last", sometimes with the realm behind.
    local first, last = GL.SplitName(full)
    if last then full, suffix = first, last end
    local mine = GL.Clean(GL.Safe(UnitGUID, "player"), "string")
    if guid and mine and guid == mine then return nil end
    local identity = GL.IdentityFromName(full, suffix, guid)
    if identity and identity.guid then
        identity.className, identity.class, identity.raceName, identity.race = GL.Safe(GetPlayerInfoByGUID, identity.guid)
    end
    return identity
end

local function fromContext(data)
    data = GL.Clean(data, "table")
    if not data then return nil end
    local unit = GL.Clean(data.unit, "string")
    if unit and unit ~= "" then
        local identity = GL.Identity(unit)
        if identity then return identity end
        if GL.Safe(UnitExists, unit) then return end
    end
    local lineID = GL.Clean(data.lineID, "number")
    if lineID and C_ChatInfo then
        local sender = GL.Safe(C_ChatInfo.GetChatLineSenderName, lineID)
        local guid = GL.Safe(C_ChatInfo.GetChatLineSenderGUID, lineID)
        local identity = fromName(sender, nil, guid)
        if identity then return identity end
    end
    local account = GL.Clean(data.bnetIDAccount, "number")
    if account then
        local name, guid = fromBattleNet(account)
        return name and fromName(name, nil, guid) or nil
    end
    return fromName(data.name, GL.Clean(data.surname, "string") or GL.Clean(data.server, "string"), data.guid)
end

local function onMenu(_, root, data)
    if not GL.db then return end
    local identity = fromContext(data)
    if not identity then return end
    -- Freeze the identity: changing targets while this menu is open must never
    -- apply an opinion to the newly targeted player.
    local captured = {}
    for k, v in pairs(identity) do captured[k] = v end
    local known = GL.Get(identity)
    if not captured.guild and not GL.Clean(data.unit, "string") and known then captured.guild, captured.realm = known.guild, known.realm end
    root:CreateDivider()
    root = root:CreateButton("Grudge Ledger")
    for _, choice in ipairs({ { "Ami", "friend" }, { "Méfiance", "warning" }, { "Ennemi", "enemy" }, { "Automatique", "neutral" } }) do
        local relation = choice[2]
        local entry = root:CreateButton(L(choice[1]), function() GL.SetReaction(captured, relation) end)
        if entry.AddInitializer then
            entry:AddInitializer(function(b)
                if not b.AttachTexture or not b.fontString then return end
                local icon = b:AttachTexture()
                icon:SetTexture("Interface\\AddOns\\GrudgeLedger\\Media\\Relation" .. relation:gsub("^%l", string.upper))
                icon:SetSize(16, 16)
                icon:SetPoint("RIGHT", -3, 0)
                return b.fontString:GetUnboundedStringWidth() + 42, 22
            end)
        end
    end
    root:CreateButton(L("Avis positif (+1)"), function() GL.AdjustReputation(captured, 1, "Avis personnel", "manual") end)
    root:CreateButton(L("Avis négatif (-1)"), function() GL.AdjustReputation(captured, -1, "Avis personnel", "manual") end)
    root:CreateButton(L("Ajouter une note"), function() GL.EditNote(captured) end)
    if GL.TagChoices then
        local submenu = root:CreateButton(L("Étiquettes personnelles"))
        for _, choice in ipairs(GL.TagChoices) do
            local id, caption = choice[1], L(choice[2])
            local function checked() return GL.HasTag(GL.Get(captured), id) end
            local function toggle() GL.ToggleTag(captured, id) end
            if submenu.CreateCheckbox then submenu:CreateCheckbox(caption, checked, toggle)
            else submenu:CreateButton((checked() and "✓ " or "") .. caption, toggle) end
        end
    end
    root:CreateButton(L("Ouvrir la fiche"), function()
        local record = GL.Remember(captured, true)
        if record then GL.ShowLedger(record.key) end
    end)
    if captured.guild then
        root:CreateDivider()
        root = root:CreateButton(L("Guilde"))
        for _, choice in ipairs({ { "Guilde : amie", "friend" }, { "Guilde : méfiance", "warning" }, { "Guilde : ennemie", "enemy" }, { "Guilde : neutre", "neutral" } }) do
            local reaction = choice[2]
            root:CreateButton(L(choice[1]), function() GL.SetGuildReaction(captured, reaction) end)
        end
        root:CreateButton(L("Guilde : gérer / ajouter une note"), function()
            -- The guild's sheet (0.63.0): what the guild thinks of it, and your own opinion at its foot.
            GL.OpenGuildSheet(captured)
        end)
    end
end

for _, tag in ipairs(tags) do
    local ok, err = pcall(Menu.ModifyMenu, tag, onMenu)
    if not ok then GL.Debug(L("Menu %s : %s"):format(tag, tostring(err))) end
end
