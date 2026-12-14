-- Observe only this client's outgoing built-in emote requests, never other players' chat.
-- Blizzard's ChatFrameEditBox and ChatFrameMenuButton call C_ChatInfo.PerformEmote;
-- its documented arguments are (emoteName, targetName?, suppressMoveError?).
-- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua
-- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua
local GL = GrudgeLedger
local L = GL.L
-- The gestures the addon knows: the game's name, the book's name, what it counts for when the player has
-- chosen nothing, its icon in the game. Since 0.68.0 the player decides (owner, 04/12: a friend blows
-- ironic kisses at his enemies): a value, an icon, and which two gestures the buttons send. The same
-- rules hold for an emote typed in the chat, since the game turns both into the same call.
local ICONS = "Interface\\Icons\\"
local catalogue = {
    { "KISS", "Bisou", 1, "Interface\\AddOns\\GrudgeLedger\\Media\\GestureKiss" },
    { "WINK", "Clin d'œil", 1, ICONS .. "INV_Misc_Eye_01" },
    { "HUG", "Étreinte", 1, ICONS .. "Spell_Holy_DivineSpirit" },
    { "WAVE", "Signe de la main", 1, ICONS .. "Spell_Nature_FaerieFire" },
    { "THANK", "Remerciement", 1, ICONS .. "INV_Misc_Gift_01" },
    { "BOW", "Révérence", 1, ICONS .. "Spell_Holy_SealOfProtection" },
    { "SALUTE", "Salut", 1, ICONS .. "Spell_Holy_PrayerOfHealing" },
    { "CHEER", "Encouragement", 1, ICONS .. "INV_Drink_05" },
    { "APPLAUD", "Applaudissement", 1, ICONS .. "Spell_Holy_LayOnHands" },
    { "SMILE", "Sourire", 1, ICONS .. "Achievement_Halloween_Smiley_01" },
    { "LOVE", "Mot d’amour", 1, ICONS .. "INV_ValentinesCard01" },
    { "COMFORT", "Réconfort", 1, ICONS .. "INV_RoseBouquet01" },
    { "PAT", "Tape amicale", 1, ICONS .. "Ability_Hunter_BeastSoothe" },
    { "SOOTHE", "Geste apaisant", 1, ICONS .. "Spell_Nature_Sleep" },
    { "SPIT", "Crachat", -1, ICONS .. "Spell_Nature_CorrosiveBreath" },
    { "MOCK", "Moquerie", -1, ICONS .. "INV_Mask_01" },
    { "RUDE", "Geste grossier", -1, ICONS .. "Spell_Holy_Stoicism" },
    { "INSULT", "Insulte", -1, ICONS .. "Ability_Warrior_BattleShout" },
    { "TAUNT", "Provocation", -1, ICONS .. "Ability_Physical_Taunt" },
    { "SLAP", "Gifle", -1, ICONS .. "INV_Gauntlets_04" },
    { "GLARE", "Regard noir", -1, ICONS .. "Ability_Warrior_Revenge" },
    { "ANGRY", "Colère", -1, ICONS .. "Ability_Druid_ChallangingRoar" },
    { "FROWN", "Sourcils froncés", -1, ICONS .. "Spell_Shadow_MindSteal" },
    { "BOO", "Huée", -1, ICONS .. "INV_Misc_Food_24" },
    { "SNUB", "Dédain", -1, ICONS .. "Ability_Vanish" },
    -- Counted for nothing until the player says otherwise.
    { "LAUGH", "Rire", 0, ICONS .. "Spell_Shadow_Charm" },
    { "CHICKEN", "Poulet", 0, ICONS .. "Spell_Magic_PolymorphChicken" },
    { "MOON", "Fesses à l’air", 0, ICONS .. "INV_Misc_Food_15" },
    { "RASP", "Bras d’honneur", 0, ICONS .. "Spell_Holy_FistOfJustice" },
    { "THREATEN", "Menace", 0, ICONS .. "INV_Weapon_ShortBlade_05" },
    { "GLOAT", "Fanfaronnade", 0, ICONS .. "INV_Crown_01" },
    { "DANCE", "Danse", 0, ICONS .. "INV_Misc_Drum_04" },
}
local gestures = {}
GL.Gestures = {}
for i, entry in ipairs(catalogue) do
    gestures[entry[1]], GL.Gestures[i] = entry, entry[1]
end
-- "side": +1 for your own faction, −1 for the other.
local RULES = { [1] = true, [-1] = true, [0] = true, side = true }
local BUTTONS = { "KISS", "SPIT" }

-- Only what the player changed is kept; a value this version does not know reads as the original.
local function chosen(part, key)
    local kept = GL.db and GL.db.gestures
    kept = type(kept) == "table" and kept[part]
    if type(kept) == "table" then return kept[key] end
end
local function choose(part, key, value)
    if not GL.db then return end
    local kept = type(GL.db.gestures) == "table" and GL.db.gestures or {}
    GL.db.gestures = kept
    kept[part] = type(kept[part]) == "table" and kept[part] or {}
    kept[part][key] = value
end
function GL.GestureName(token)
    return gestures[token] and L(gestures[token][2])
end
function GL.GestureRule(token)
    if not gestures[token] then return 0 end
    local rule = chosen("rules", token)
    return RULES[rule] and rule or gestures[token][3]
end
-- What a rule means, in the player's words: the settings and the buttons' tooltips say the same.
function GL.GestureMeaning(token)
    local rule = GL.GestureRule(token)
    return rule == 1 and L("Geste amical : +1 sur le joueur ciblé.") or rule == -1 and L("Geste négatif : −1 sur le joueur ciblé.")
        or rule == "side" and L("+1 pour un joueur de votre faction, −1 pour un joueur de l’autre.")
        or L("Le geste part, votre avis ne change pas.")
end
-- The icon is borrowed from a gesture of the list, so no path is ever kept in the save.
function GL.GestureIconOwner(token)
    local owner = chosen("icons", token)
    return gestures[owner] and owner or token
end
-- original: the gesture's own icon, whatever the player gave it.
function GL.GestureIcon(token, original) return gestures[original and token or GL.GestureIconOwner(token)][4] end
function GL.GestureButton(index)
    local token = chosen("buttons", index)
    return gestures[token] and token or BUTTONS[index]
end
function GL.SetGestureRule(token, rule)
    if not gestures[token] or not RULES[rule] then return false end
    choose("rules", token, rule ~= gestures[token][3] and rule or nil)
    GL.Emit("SETTINGS")
    return true
end
function GL.SetGestureIcon(token, owner)
    if not gestures[token] or not gestures[owner] then return false end
    choose("icons", token, owner ~= token and owner or nil)
    GL.Emit("SETTINGS")
    return true
end
-- The two buttons never send the same gesture: they trade places instead.
function GL.SetGestureButton(index, token)
    if not BUTTONS[index] or not gestures[token] then return false end
    local other, current = 3 - index, GL.GestureButton(index)
    if GL.GestureButton(other) == token then choose("buttons", other, current) end
    choose("buttons", index, token)
    GL.Emit("SETTINGS")
    return true
end
function GL.ResetGestures()
    if not GL.db then return end
    GL.db.gestures = nil
    GL.Emit("SETTINGS")
end
-- The commands of this client's language, "/embrasser /bisou /kiss", three at most.
local commands = {}
function GL.GestureCommands(token)
    if commands[token] then return commands[token] end
    local found, seen = {}, {}
    local last = GL.Clean(MAXEMOTEINDEX, "number") or 0
    for i = 1, last do
        if _G["EMOTE" .. i .. "_TOKEN"] == token then
            for j = 1, 8 do
                local command = GL.Clean(_G["EMOTE" .. i .. "_CMD" .. j], "string")
                if command and not seen[command] and #found < 3 then
                    seen[command], found[#found + 1] = true, command
                end
            end
        end
    end
    if #found == 0 then found[1] = "/" .. token:lower() end
    commands[token] = table.concat(found, "  ")
    return commands[token]
end

local recentGestures, installed, sending = {}, nil, false

local function explicitTarget(target)
    -- Token arguments (as used by existing Forever addons) must still resolve to players.
    if target == "target" or target == "mouseover" or target == "focus"
        or target:match("^party%d+$") or target:match("^raid%d+$") or target:match("^nameplate%d+$") then
        return GL.Identity(target)
    end
    -- Never fall back to the selected player when a different recipient was specified.
    -- A bare first name is ambiguous on Forever; only an exact full name is accepted.
    local wanted = target:lower()
    local found, ambiguous
    local function consider(unit)
        unit = GL.Clean(unit, "string")
        local identity = unit and GL.Identity(unit)
        if identity and identity.surname and identity.fullName:lower() == wanted then
            if found and found.key ~= identity.key then ambiguous = true else found = identity end
        end
    end
    consider("target") consider("mouseover") consider("focus")
    for i = 1, 4 do consider("party" .. i) end
    for i = 1, 40 do consider("raid" .. i) end
    local plates = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlates)
    if type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local unit = GL.Clean(plate.namePlateUnitToken, "string")
                or (plate.UnitFrame and GL.Clean(plate.UnitFrame.unit, "string"))
            if unit then consider(unit) end
        end
    end
    if not ambiguous then return found end
end

local function recordGesture(token, identity)
    if not identity then return end
    local delta = GL.GestureRule(token)
    if delta == "side" then
        local mine = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
        delta = identity.faction and mine and identity.faction ~= mine and -1 or 1
    end
    if delta == 0 then return end
    local now = GL.Clean(GL.Safe(GetTimePreciseSec), "number")
        or GL.Clean(GL.Safe(GetTime), "number") or GL.Now()
    -- ponytail: retain only 30 seconds of outgoing opinions. Record references keep
    -- GUID promotion stable; sentiment windows also absorb legacy/modern dual hooks.
    for record, times in pairs(recentGestures) do
        for sentiment, at in pairs(times) do
            if now < at or now - at >= 30 then times[sentiment] = nil end
        end
        if not next(times) then recentGestures[record] = nil end
    end
    local record = GL.Get(identity)
    if record and recentGestures[record] and recentGestures[record][delta] then return end
    -- A secure post-hook exposes arguments, not the server's delivery/recipient response.
    -- This records the outgoing gesture intent, never a confirmed reaction by the other player.
    local reason = (delta > 0 and "Geste amical envoyé : /" or "Geste négatif envoyé : /") .. token:lower()
    record = GL.AdjustReputation(identity, delta, reason, "emote")
    if record then
        recentGestures[record] = recentGestures[record] or {}
        recentGestures[record][delta] = now
    end
end

local function outgoing(emoteName, targetName)
    if sending or not GL.db or not GL.Settings().socialTracking then return end
    emoteName = GL.Clean(emoteName, "string")
    if not emoteName then return end
    local token = emoteName:upper()
    if not gestures[token] then return end
    -- A secret target argument is not equivalent to an omitted one.
    local cleanedTarget = GL.Clean(targetName, "string")
    if cleanedTarget == nil and type(targetName) ~= "nil" then return end
    targetName = cleanedTarget
    if targetName then targetName = targetName:match("^%s*(.-)%s*$") end
    local identity
    if not targetName or targetName == "" then identity = GL.Identity("target")
    elseif targetName:lower() ~= "none" then identity = explicitTarget(targetName) end
    recordGesture(token, identity)
end

function GL.SendGesture(token)
    if not gestures[token] then return false end
    local identity = GL.Identity("target")
    if not identity then GL.Print(L("Sélectionnez un joueur pour lui envoyer ce geste.")) return false end
    if not GL.Settings().socialTracking and GL.GestureRule(token) ~= 0 then
        GL.Print(L("Active « %s » dans les réglages."):format(L("Noter mes gestes envers les joueurs")))
        return false
    end
    local modern = C_ChatInfo and type(C_ChatInfo.PerformEmote) == "function"
    local perform = modern and C_ChatInfo.PerformEmote or DoEmote
    if type(perform) ~= "function" then GL.Print(L("Les émotes ne sont pas disponibles sur ce client.")) return false end
    -- Match the native bare /kiss: "" uses the selected unit. The literal
    -- "target" is a character NAME to this API, not a unit token (Forever full names too).
    -- The native Forever chat parser treats a truthy return as RESTRICTED, despite
    -- generated API docs calling it "success". Legacy DoEmote has no such contract.
    -- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua
    sending = true -- Suppress our hooks until rejection is known; preserve the clicked identity.
    local ok, restricted = pcall(perform, token, "")
    sending = false
    local publicResult = GL.Clean(restricted)
    if not ok or (modern and (publicResult == nil and type(restricted) ~= "nil" or publicResult)) then
        GL.Print(L("Le jeu a refusé le geste. Aucun avis ajouté.")) return false
    end
    recordGesture(token, identity)
    return true
end

GL.On("READY", function()
    if installed then return end
    installed = true
    if type(hooksecurefunc) ~= "function" then
        GL.Debug(L("Les gestes sortants ne sont pas disponibles : hooksecurefunc absent."))
        return
    end
    if C_ChatInfo and type(C_ChatInfo.PerformEmote) == "function" then
        local ok, err = pcall(hooksecurefunc, C_ChatInfo, "PerformEmote", outgoing)
        if not ok then GL.Debug(L("Gestes sortants : %s"):format(tostring(err))) end
    end
    if type(DoEmote) == "function" then
        local ok, err = pcall(hooksecurefunc, "DoEmote", outgoing)
        if not ok then GL.Debug(L("Gestes hérités : %s"):format(tostring(err))) end
    end
end)
