-- Grudge Ledger: combat inference and group memories.
local GL = GrudgeLedger
local L = GL.L
local T = {}
GL.Tracker = T

local frame = CreateFrame("Frame")
local plates, recentCredits = {}, {}
local petOwners, petSlots, nextPetSlot = {}, {}, 1
local fight, lastFight
local pendingDeath, resolvedDeath, lastDeathAt, lastRecapStamp
-- When each unit's health was last looked at (UNIT_HEALTH, four times a second at most). Keyed by
-- unit token: at most the tokens of the game, never players.
local healthSeen = {}
local duel, deathHandled, registered = false, false, false
local duelPendingUntil
local serial, honorBaseline, session = 0, nil, nil
local worldActive = true
local idleOpponents, idleAt, openingFeed
-- Forever gives addons no combat log (0.64.2). What the client does say: your own casts, the blows you
-- receive and those your target receives, without their amounts. incomingAt: your last blow received;
-- leadStrike: a blow of yours that came before the fight was declared.
local incomingAt, leadWound, leadStrike, autoAttack
-- When you last came back to life: a death soon after it is a corpse camped (owner, 25/11).
local revivedAt
local damageEvents = {
    SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true,
    SPELL_BUILDING_DAMAGE = true, DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, ENVIRONMENTAL_DAMAGE = true,
}
local priorActions = {
    SPELL_AURA_APPLIED = true, SPELL_AURA_APPLIED_DOSE = true, SPELL_AURA_REFRESH = true,
    SPELL_CAST_START = true, SPELL_CAST_SUCCESS = true, SPELL_INTERRUPT = true, SPELL_DISPEL = true,
    SPELL_STOLEN = true, SWING_MISSED = true, RANGE_MISSED = true, SPELL_MISSED = true,
    SPELL_PERIODIC_MISSED = true, SPELL_DRAIN = true, SPELL_LEECH = true, SPELL_ABSORBED = true,
}

-- Evidence stays in its original form so older records and later language changes agree.
function GL.LocalizeEvidence(event)
    local text = event.evidence
    if type(text) ~= "string" then return nil end
    if event.kind == "trade" then
        return GL.LocalizeTradeReceipt and GL.LocalizeTradeReceipt(text) or text
    elseif event.kind == "kill" or event.kind == "aggression" or event.kind == "death" then
        local kind = text:match("^Journal de combat : dégâts reçus de ce joueur hostile %(([A-Z_]+)%)%.$")
        if kind and damageEvents[kind] then
            return L("Journal de combat : dégâts reçus de ce joueur hostile (%s)."):format(kind)
        end
        return L(text)
    elseif event.kind == "reputation" then
        if event.source == "emote" then
            local positive = text:match("^Geste amical envoyé : /([a-z]+)$")
            local negative = text:match("^Geste négatif envoyé : /([a-z]+)$")
            if positive then return L("Geste amical envoyé : /%s"):format(positive) end
            if negative then return L("Geste négatif envoyé : /%s"):format(negative) end
        elseif text == "Avis personnel" then return L("Avis personnel") end
    end
    return text
end

local function bool(fn, ...)
    return GL.Clean(GL.Safe(fn, ...), "boolean")
end

local function hasFlag(value, bit)
    local flags = GL.Clean(value, "number")
    return flags and flags >= 0 and flags <= 4294967295 and flags % 1 == 0
        and flags % (bit * 2) >= bit
end

local function hostileFlags(value) return hasFlag(value, COMBATLOG_OBJECT_REACTION_HOSTILE or 64) end

local function playerGUID()
    return GL.Clean(GL.Safe(UnitGUID, "player"), "string")
end

local function enabled()
    -- No documented duel-state getter exists. Preserve suppression throughout a
    -- long fight, but an ignored request must expire once ordinary combat ends.
    -- ponytail: an unconfirmed duel idle beyond this deadline is indistinguishable
    -- from an ignored request; confirmed boundary events remain latched until finish.
    if duel and duelPendingUntil and GL.Now() > duelPendingUntil
        and bool(UnitAffectingCombat, "player") == false then duel, duelPendingUntil = false, nil end
    return GL.db and GL.Settings().pvpTracking and not duel and not GL.IsPvPInstance()
end

local function combatSession()
    if fight then return fight end
    if lastFight and GL.Now() - lastFight.endedAt <= 3 then return lastFight end
end

local function units()
    local out = { "target", "focus", "mouseover" }
    for unit in pairs(plates) do out[#out + 1] = unit end
    return out
end

local function nextID(kind)
    serial = serial + 1
    return session .. ":" .. kind .. ":" .. serial
end

-- The first hit can precede PLAYER_REGEN_DISABLED. Keep it without changing
-- combat attribution or creating a journal entry for an unrelated bystander.
local leadLog, pendingCast
local function newFight()
    local now = GL.Now()
    local f = leadLog and now >= leadLog.at and now - leadLog.at <= 2 and leadLog or {}
    leadLog = nil
    f.id, f.enemies, f.beganAt = nextID("fight"), {}, now
    if leadWound and now >= leadWound and now - leadWound <= 1 then f.woundAt = leadWound end
    if leadStrike and now >= leadStrike.at and now - leadStrike.at <= 4 then
        f.struck, f.strike = { [leadStrike.identity.guid] = true }, leadStrike
    end
    leadWound, leadStrike = nil, nil
    return f
end

local function publicText(value)
    value = GL.Clean(value, "string")
    if value and value ~= "" and #value <= 256 then return value end
end

local function combatLine(kind, at, src, dst, from, to, spell, environment, amount, fatal, overkill)
    amount = GL.Clean(amount, "number")
    if amount and not (amount >= 0 and amount <= 2147483647) then amount = nil end
    if amount and overkill and overkill > 0 and overkill <= amount then amount = amount - overkill end
    return {kind=kind, at=at, src=src, dst=dst, from=publicText(from), to=publicText(to),
        spell=publicText(spell), environment=publicText(environment), amount=amount, fatal=fatal or nil}
end

local function captureLine(args, kind, me, src, dst, from, to)
    if deathHandled or not worldActive or not (damageEvents[kind] or kind == "SPELL_INSTAKILL" or kind == "SPELL_CAST_SUCCESS") then return end
    local pet = GL.Clean(GL.Safe(UnitGUID, "pet"), "string")
    local now = GL.Now()
    local function owner(guid)
        if not guid then return end
        if guid == pet then return me end
        local known = petOwners[guid]
        if known and now >= known.at and now - known.at < 120 then
            if known.mine then return me end
            if known.owner then return known.owner.guid end
        end
        return guid
    end
    local rawSrc, rawDst = src, dst
    src, dst = owner(src), owner(dst)
    local opponents = fight and fight.combatants
    if src ~= me and dst ~= me and not (opponents and (opponents[src] or opponents[dst])) then return end
    if kind == "SPELL_CAST_SUCCESS" and not dst then return end
    local f = fight
    if not f then
        if not leadLog or now < leadLog.at or now - leadLog.at > 2 then leadLog = {} end
        leadLog.at = now
        f = leadLog
    end
    local env = kind == "ENVIRONMENTAL_DAMAGE"
    local amountAt = kind == "SWING_DAMAGE" and 12 or env and 13 or 15
    local amount = damageEvents[kind] and GL.Clean(args[amountAt], "number") or nil
    local excess = amount and GL.Clean(args[amountAt+1], "number")
    local fatal = kind == "SPELL_INSTAKILL" or (excess and excess > 0 and excess <= amount)
    local line = combatLine(kind, now, src, dst, from, to, not env and args[13], env and args[12], amount, fatal, excess)
    line.srcPet, line.dstPet = src ~= rawSrc or nil, dst ~= rawDst or nil
    -- ponytail: retain the last 64 public actions per encounter. Longer fights
    -- expose this limit in the journal; the transient buffer never grows.
    f.log = f.log or {}
    f.logCount = (f.logCount or 0) + 1
    f.log[(f.logCount-1) % 64 + 1] = line
end

local function sameFaction(identity)
    local mine = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    return not mine or not identity.faction or identity.faction == mine
end
-- You struck a player before anything of theirs reached you: what they do next is a reply, not an
-- attack (0.64.2). A monster on you does not excuse you; a player already after you does.
local function strikesFirst(identity)
    local f, now = combatSession(), GL.Now()
    local enemy = f and f.enemies[identity.key]
    if f and f.struck and f.struck[identity.guid] then return false end
    if enemy and enemy.targetingMeAt and now - enemy.targetingMeAt <= 10 then return false end
    return not (incomingAt and now >= incomingAt and now - incomingAt <= 10) or (f and f.pveAt and now - f.pveAt <= 3) or false
end
local observeOpponent, openFight
local function struck(identity, first, idle)
    local strike = { identity = identity, at = GL.Now(), idle = idle }
    if not fight then
        if first then leadStrike = strike end
        return
    end
    -- A player of YOUR fight, even if they never look at you: the killing blow of a groupmate is yours too.
    observeOpponent(fight, identity.guid, nil, true)
    if first then
        fight.struck = fight.struck or {}
        fight.struck[identity.guid] = true
        openFight(fight, identity, "player", idle)
    end
end
local function harmful(spell)
    return bool(C_Spell and C_Spell.IsSpellHarmful, spell) == true
end

-- On clients without a public damage stream, a successful local cast can still
-- identify a spell. Its requested target and cast GUID must agree across events.
local function observePlayerCast(event, unit, second, third, fourth)
    if GL.Clean(unit, "string") ~= "player" or deathHandled or not worldActive or not enabled() then return end
    if event == "UNIT_SPELLCAST_SENT" then
        pendingCast = nil
        local target, cast, spell = publicText(second), publicText(third), GL.Clean(fourth, "number")
        if not cast or not spell then return end
        for _, token in ipairs({"target", "focus", "mouseover"}) do
            local id = GL.Identity(token, true)
            -- The client may hide the name, or write it with a dash: a harmful spell goes to your target.
            local named = target and id and id.surname and GL.NameKey(id.fullName) == GL.NameKey(target)
            local aimed = not target and token == "target" and harmful(spell)
            if id and id.guid and (named or aimed) and bool(UnitCanAttack, "player", token) then
                pendingCast = {id=id.guid, name=id.fullName, cast=cast, spell=spell, at=GL.Now(), identity=id,
                    first=strikesFirst(id), idle=bool(UnitAffectingCombat, token) == false}
                return
            end
        end
    elseif pendingCast and publicText(second) == pendingCast.cast then
        local sent = pendingCast
        pendingCast = nil
        local age, me = GL.Now() - sent.at, playerGUID()
        if me and age >= 0 and age <= 15 and GL.Clean(third, "number") == sent.spell then
            local name = GL.Safe(C_Spell and C_Spell.GetSpellName or GetSpellInfo, sent.spell)
            captureLine({[13]=name}, "SPELL_CAST_SUCCESS", me, me, sent.id, nil, sent.name)
            if not sameFaction(sent.identity) then struck(sent.identity, sent.first and strikesFirst(sent.identity), sent.idle) end
        end
    end
end

local function combatReport(f, guid, recap)
    local through = f and f.logCount or 0
    local previous = f and f.logCuts and f.logCuts[guid] or 0
    if through <= previous and not recap then return end
    local report = {recap=recap}
    if through > previous then
        report.live, report.clipped = {}, through - previous > 64 or nil
        for i = math.max(previous + 1, through - 63), through do
            report.live[#report.live+1] = f.log[(i-1) % 64 + 1]
        end
    end
    return report
end

-- A player of your own faction is not a PvP opponent: a mind-controlled ally (Lucifron's adds, a
-- priest's Mind Control) carries the hostile flag in the combat log (audit 24/11). Free-for-all
-- zones (the Gurubashi arena) are the exception: there, your own side fights you.
local sideOfRace = { Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde" }
local function sameSide(guid)
    if type(GetPlayerInfoByGUID) ~= "function" then return false end
    local ok, _, _, _, race = pcall(GetPlayerInfoByGUID, guid)
    local side = ok and sideOfRace[GL.Clean(race, "string") or ""]
    local mine = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    if not side or side ~= mine then return false end
    local zone = GL.Clean(GL.Safe(C_PvP and C_PvP.GetZonePVPInfo or GetZonePVPInfo), "string")
    return zone ~= "arena" and zone ~= "combat"
end
local function identityForGUID(guid, name, encounter)
    if not guid or #guid > 128 or not guid:match("^Player%-%w") or guid == playerGUID() then return nil end
    if sameSide(guid) then return nil end
    local token = GL.Clean(GL.Safe(UnitTokenFromGUID, guid), "string")
    local visible = token and GL.Identity(token)
    if visible and visible.guid == guid then return visible end
    for _, unit in ipairs(units()) do
        local identity = GL.Identity(unit)
        if identity and identity.guid == guid then return identity end
    end
    local f = encounter or combatSession()
    for _, enemy in pairs(f and f.enemies or {}) do
        if enemy.identity.guid == guid then return enemy.identity end
    end
    -- Recap names can be Given-Realm, not Forever's Given Family.
    if not name then
        local first, second = GL.Safe(UnitNameFromGUID, guid)
        name, second = GL.Clean(first, "string"), GL.Clean(second, "string")
        -- Like UnitName, the second value is the family name on Forever, or a realm.
        if name and second and second ~= "" and GL.NameKey(name .. "-" .. second) ~= GL.NameKey(name) then name = name .. " " .. second end
    end
    if name and not name:find(" ", 1, true) then name = name:match("^[^%-]+") end
    local identity = GL.IdentityFromName(name, nil, guid)
    if identity and identity.guild then return identity end
    return GL.Get("guid:" .. guid) or identity
end

-- Pet GUIDs carry no owner ID. Use an explicit summon or the native UnitOwner
-- tooltip line. Matching by a pet name would confuse two hunters with the same pet.
local function rememberPet(guid, owner, mine)
    if not petOwners[guid] then
        local oldest = petSlots[nextPetSlot]
        if oldest then petOwners[oldest] = nil end
        petSlots[nextPetSlot] = guid
        nextPetSlot = nextPetSlot % 64 + 1
    end
    petOwners[guid] = { owner = owner, mine = mine, at = GL.Now() }
end

local function petOwner(guid, unit, encounter)
    if not guid or not (guid:match("^Pet%-") or guid:match("^Creature%-")) then return end
    local cached = petOwners[guid]
    local age = cached and GL.Now() - cached.at
    -- ponytail: bound ownership lookups to 64 recent units; failed reads are
    -- retried after one second as nameplates and tooltip data arrive asynchronously.
    if age and age >= 0 and age < ((cached.owner or cached.mine) and 120 or 1) then return cached.owner end
    local info = C_TooltipInfo
    unit = unit or GL.Clean(GL.Safe(UnitTokenFromGUID, guid), "string")
    local tip = info and (unit and GL.Safe(info.GetUnit, unit) or GL.Safe(info.GetHyperlink, "unit:" .. guid))
    local lines = type(tip) == "table" and GL.Clean(tip.guid, "string") == guid and GL.Clean(tip.lines, "table")
    local ownerType = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.UnitOwner
    local owner
    for _, line in ipairs(lines or {}) do
        line = GL.Clean(line, "table")
        if line and ownerType and GL.Clean(line.type, "number") == ownerType then
            owner = identityForGUID(GL.Clean(line.guid, "string"), nil, encounter)
            if owner then break end
        end
    end
    rememberPet(guid, owner)
    return owner
end

local function petSource(guid, flags)
    return guid and (guid:match("^Pet%-") or petOwners[guid]
        or (guid:match("^Creature%-") and hasFlag(flags, COMBATLOG_OBJECT_CONTROL_PLAYER or 256)))
end

local function attacker(guid, name, flags, encounter)
    local direct = identityForGUID(guid, name, encounter)
    if direct then return direct end
    if petSource(guid, flags) then return petOwner(guid, nil, encounter), true end
end

-- Only count identified players engaged with us. A pet uses its owner's GUID.
-- A recap after death cannot supply the player's health when combat began.
observeOpponent = function(f, guid, level, live)
    if not f or not guid or not guid:match("^Player%-%w") then return end
    if not f.combatants then
        f.combatants, f.opponentCount = {}, 0
        if live then
            local hp = GL.Clean(GL.Safe(UnitHealth, "player"), "number")
            local max = GL.Clean(GL.Safe(UnitHealthMax, "player"), "number")
            if hp and max and hp > 0 and hp <= max and max < math.huge then
                f.firstHealth = math.floor(100 * (hp / max) + 0.5)
            end
            f.observerLevel = GL.Clean(GL.Safe(UnitLevel, "player"), "number")
            -- How the fight began for you (owner, 25/11: "toujours plus d'infos"): when, on your
            -- mount or not, in a group of how many, how long after you came back to life.
            local now = GL.Now()
            f.startedAt = f.startedAt or now
            f.mounted = GL.Clean(GL.Safe(IsMounted), "boolean")
            local members = GL.Clean(GL.Safe(GetNumGroupMembers), "number")
            f.groupSize = members and members >= 1 and members <= 40 and math.floor(members) or 1
            if revivedAt and now >= revivedAt and now - revivedAt <= 900 then f.sinceRevive = now - revivedAt end
        end
    end
    if not f.combatants[guid] then
        f.opponentCount = f.opponentCount + 1
        f.combatants[guid] = true
    end
    if live and not level and f.combatants[guid] == true then
        local token = GL.Clean(GL.Safe(UnitTokenFromGUID, guid), "string")
        if token and GL.Clean(GL.Safe(UnitGUID, token), "string") == guid then level = GL.ValidLevel(GL.Safe(UnitLevel, token)) end
    end
    if level and level > 0 and level < math.huge then f.combatants[guid] = level end
end

local function combatSnapshot(f, identity, viaPet, credit)
    if not f or not f.combatants then return end
    local level = identity.guid and f.combatants[identity.guid]
    local snapshot = { healthPct = f.firstHealth, playerLevel = f.observerLevel, opponentLevel = level,
        opponents = f.opponentCount, pve = f.npcPressure, pet = viaPet,
        mounted = f.mounted or nil, groupSize = f.groupSize, sinceRevive = f.sinceRevive }
    local now = GL.Now()
    if f.startedAt and now >= f.startedAt and now - f.startedAt <= 3600 then snapshot.duration = now - f.startedAt end
    -- What was left of the opponent at that moment, when the game shows them (a nameplate, a target).
    local token = identity.guid and GL.Clean(GL.Safe(UnitTokenFromGUID, identity.guid), "string")
    if token and GL.Clean(GL.Safe(UnitGUID, token), "string") == identity.guid then
        local hp, max = GL.Clean(GL.Safe(UnitHealth, token), "number"), GL.Clean(GL.Safe(UnitHealthMax, token), "number")
        if hp and max and max > 0 and hp >= 0 and hp <= max and max < math.huge then
            snapshot.opponentHealthPct = math.floor(100 * hp / max + 0.5)
        end
    end
    local opening = f.opening
    if opening and opening.guid == identity.guid and not opening.defeated and not (credit and f.endedAt) then
        snapshot.opener, snapshot.hadGrudge, snapshot.encounterId = opening.opener, opening.hadGrudge, f.id
        snapshot.priorDeath = opening.priorDeath
    elseif not opening and f.struck and f.struck[identity.guid or ""] then
        snapshot.opener, snapshot.encounterId = "player", f.id
    end
    return snapshot
end

-- The name of a member of your party or raid, or nil.
-- A groupmate's pet counts as the groupmate (owner, 30/11: a hunter's pet finished the player).
local function groupmate(guid)
    if not GL.Safe(IsInGroup) then return nil end
    local prefix = GL.Safe(IsInRaid) and "raid" or "party"
    for i = 1, math.min(GL.Clean(GL.Safe(GetNumGroupMembers), "number") or 0, 40) do
        if GL.Safe(UnitGUID, prefix .. i) == guid or GL.Safe(UnitGUID, prefix .. "pet" .. i) == guid then
            return GL.Clean(GL.Safe(UnitName, prefix .. i), "string") or "?"
        end
    end
    return nil
end

-- When a helping hand was last written for a player, to take it back if the victory turns out yours.
local recentHelp = {}
local function creditKill(identity, confidence, evidence, native, assist)
    if not enabled() or not identity then return end
    local key = identity.guid or identity.key
    local now, previous = GL.Now(), recentCredits[key] or (identity.alias and recentCredits[identity.alias])
    local f = combatSession()
    if previous and f and f.opening and f.opening.guid == identity.guid and previous.fightId ~= f.id then
        previous = nil -- a freshly witnessed opening proves this is a different encounter
    end
    -- The native event identifies each kill, even without a visible resurrection.
    -- Coalesce its other evidence for ten seconds and same-tick native repeats.
    if previous and now >= previous.at and now - previous.at <= 10
        and not (native and previous.nativeAt and now > previous.nativeAt) then
        if identity.guid and previous == recentCredits[identity.alias] then
            GL.Remember(identity)
            recentCredits[identity.alias], recentCredits[key] = nil, previous
        end
        if confidence == "confirmed" and previous.observed and not previous.event.voided then
            previous.observed, previous.event.evidence = nil, evidence
        end
        if assist and not previous.event.voided then
            previous.event.combat = previous.event.combat or {}
            previous.event.combat.assist = assist
        end
        if native then previous.nativeAt = now end
        return
    end
    local logFight = fight or (f and f.combatants and f.combatants[identity.guid] and f)
    if not fight and identity.guid and leadLog and now >= leadLog.at and now - leadLog.at <= 2 then
        for _, hit in ipairs(leadLog.log) do
            if hit.src == identity.guid or hit.dst == identity.guid then logFight = leadLog break end
        end
    end
    observeOpponent(f, identity.guid)
    local snapshot = combatSnapshot(f, identity, nil, true)
    if assist then
        snapshot = snapshot or {}
        snapshot.assist = assist
    end
    local record, event = GL.RecordPvP(identity, "kill", "confirmed", evidence, nextID("kill"), snapshot, combatReport(logFight, key))
    if event then
        if logFight and logFight.logCount then
            logFight.logCuts = logFight.logCuts or {}
            logFight.logCuts[key] = logFight.logCount
        end
        recentCredits[key] = { at = now, observed = confidence == "observed", nativeAt = native and now, event = event, fightId = f and f.id }
        -- A helping hand written for this same death a moment ago was premature.
        if recentHelp[key] and now >= recentHelp[key] and now - recentHelp[key] <= 15 then
            recentHelp[key] = nil
            GL.RetractAssist(identity)
        end
        if f and f.opening and f.opening.guid == identity.guid then f.opening.defeated = true end
    end
    return record
end

-- Forever exposes this native event independently of restricted combat-log access.
-- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua
local function killingBlow(src, dst, name, evidence, native, srcFlags)
    src, dst = GL.Clean(src, "string"), GL.Clean(dst, "string")
    if not src or not dst or not dst:match("^Player%-%w") or not enabled() then return end
    local me = playerGUID()
    if not me or dst == me then return end
    if src ~= me then
        -- A groupmate's (or their pet's) killing blow on a player of YOUR fight is your victory too, even
        -- just after your death. A contact two minutes earlier, far away, no longer is (owner, 24/11).
        -- Your fight: the player hit you, or you hit them (owner, 30/11: you struck a player busy with
        -- your groupmate, who finished them; the player had never been your target).
        local session = combatSession()
        local inFight = session and (session.enemies["guid:" .. dst] or (session.combatants and session.combatants[dst]))
        local mate = groupmate(src)
        if mate and inFight then
            creditKill(identityForGUID(dst, name), "confirmed", "Coup fatal d’un membre de votre groupe.", native, mate)
            return
        end
        if src:match("^Player%-%w") then
            local f, previous = session, recentCredits[dst]
            local enemy = f and f.enemies["guid:" .. dst]
            if enemy then enemy.otherKiller = true end
            local age = previous and GL.Now() - previous.at
            -- A later fight against the same GUID need not concern the death we
            -- inferred. Retract only while the corpse/credit was just observed.
            if age and age >= 0 and age <= 2 and previous.observed and not previous.event.voided
                and not (f and f.opening and f.opening.guid == dst and previous.fightId ~= f.id) then
                GL.VoidPvP("guid:" .. dst, previous.event, false, "other-killer")
            end
            return
        end
        if src == GL.Clean(GL.Safe(UnitGUID, "pet"), "string") then
            evidence = "Votre familier a porté le coup fatal à ce joueur."
        else
            -- A monster finished a player of YOUR fight (owner, 26/11): no other player killed them,
            -- the victory is yours, not a helping hand. Another player's pet does not count.
            local f = combatSession()
            local fought = f and (f.enemies["guid:" .. dst] or (f.combatants and f.combatants[dst]))
            -- A totem or a guardian of a player is not a monster (audit 01/12: a shaman's totem of
            -- your faction finishing your opponent counted as your victory). The combat log says
            -- who controls the source; the native event has no flags and keeps the rule as it was.
            local playerControlled = srcFlags and hasFlag(srcFlags, COMBATLOG_OBJECT_CONTROL_PLAYER or 256)
            local monster = (src:match("^Creature%-") or src:match("^Vehicle%-")) and not petOwners[src] and not playerControlled
            if not (fought and monster) then return end
            evidence = "Achevé par un monstre pendant votre combat : aucun autre joueur ne lui a porté le coup fatal."
        end
    end
    creditKill(identityForGUID(dst, name), "confirmed", evidence, native)
    local credit=recentCredits[dst]
    if credit and not credit.guildReported and not credit.event.voided and not GL.IsPvPInstance() then
        credit.guildReported=true
        GL.Emit("BOUNTY_KILL",dst,credit.event.combat)
    end
end

local function unresolvedAttack(f)
    return f.pve or (f.unknownPets and next(f.unknownPets))
end

-- Who struck first, written only when it is plain: alone against one player, outside, both seen out of
-- combat just before (the rule of the combat log version, which Forever never feeds).
openFight = function(f, identity, opener, idle)
    if openingFeed or f.opening or not idle or not identity.guid or deathHandled or not worldActive
        or unresolvedAttack(f) or f.otherCombatant or GL.Clean(GL.Safe(GetNumGroupMembers), "number") ~= 0 then return end
    if opener == "opponent" and f.struck then return end
    local inside, kind = GL.Safe(IsInInstance)
    if inside ~= false or kind ~= "none" then return end
    for guid in pairs(f.combatants or {}) do if guid ~= identity.guid then return end end
    local relation = GL.Relation(GL.Remember(identity))
    local hadGrudge = relation == "warning" or relation == "enemy"
    local event = GL.RecordOpening(identity, opener, hadGrudge, f.id)
    if event then
        f.opening = { guid = identity.guid, opener = opener, hadGrudge = hadGrudge, priorDeath = event.priorDeath }
        observeOpponent(f, identity.guid, nil, true)
    end
end

local function recordAggression(f, identity, confidence, evidence, viaPet)
    if not f or not identity or not enabled() then return end
    f.aggressions = f.aggressions or {}
    local key = identity.guid or identity.key
    if f.aggressions[key] or (identity.alias and f.aggressions[identity.alias]) then return end
    f.aggressions[key] = true
    GL.RecordAggression(identity, confidence, evidence, f.id .. ":attack:" .. key, combatSnapshot(f, identity, viaPet))
end

local function recentAttackers(f, age)
    local candidates, now = {}, GL.Now()
    for key, enemy in pairs(f.enemies) do
        if enemy.dead == false and enemy.aliveAt and now - enemy.aliveAt <= age
            and enemy.targetingMeAt and now - enemy.targetingMeAt <= age then
            candidates[key] = enemy.identity
        end
    end
    for key, attack in pairs(f.petAttackers or {}) do
        if now - attack.at <= age then candidates[key] = attack.owner end
    end
    return candidates
end

-- A monster on you excuses nobody (owner, 27/11): a player who hits you meanwhile still attacks you.
-- Only a pet whose owner is unseen leaves the blow unexplained.
local function aggressionBlocked(f)
    return f.unknownPets and next(f.unknownPets)
end

-- No one visibly targets you (an ambush, a hidden target): the only hostile player in combat seen
-- around you in the last two seconds is the attacker (owner, 27/11), unless a monster is on you.
local function loneAttacker(f)
    local now = GL.Now()
    if (f.pveAt and now - f.pveAt <= 3) or aggressionBlocked(f) then return nil end
    local found, count = nil, 0
    for key, seen in pairs(f.nearby or {}) do
        if now - seen.at <= 2 then count, found = count + 1, { [key] = seen.identity } end
    end
    return count == 1 and found or nil
end

local function observeHealth()
    local f = fight
    if not enabled() or not f then return end
    if deathHandled or bool(UnitIsDeadOrGhost, "player") ~= false then
        f.pendingAggression = nil
        return
    end
    local health = GL.Clean(GL.Safe(UnitHealth, "player"), "number")
    local maximum = GL.Clean(GL.Safe(UnitHealthMax, "player"), "number")
    local now = GL.Now()
    local hurt = health and maximum and f.health and f.maxHealth == maximum and f.healthAt
        and now - f.healthAt <= 2 and health < f.health
    -- Forever can hide health in combat; the client's own "you were wounded" event says the same.
    if not hurt and f.woundAt and now - f.woundAt <= 1 then hurt = true end
    f.woundAt = nil
    if hurt and not f.damageLogged then
        local idle = f.idleOpponents
        if not f.opening then f.idleOpponents = nil end
        local candidates, lone = recentAttackers(f, 2), nil
        if not next(candidates) then
            candidates = loneAttacker(f)
            lone = candidates ~= nil
        end
        if aggressionBlocked(f) or not candidates then
            -- Say why nothing was written, so a missed ambush can be explained.
            if not aggressionBlocked(f) and not (f.pveAt and now - f.pveAt <= 3) then GL.Trace("unseen") end
        elseif not f.pendingAggression then
            f.pendingAggression = { candidates = candidates, at = now, lone = lone, idle = idle }
        end
    end
    f.health, f.maxHealth, f.healthAt = health, maximum, now
end

-- A harmful effect a hostile player put on you is an attack, whatever else hits you (owner, 27/11).
local function auraSource(index)
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HARMFUL")
        data = ok and GL.Clean(data, "table")
        if not data then return false end
        return GL.Clean(data.sourceUnit, "string")
    end
    if type(UnitDebuff) ~= "function" then return false end
    local ok, name, _, _, _, _, _, source = pcall(UnitDebuff, "player", index)
    if not ok or not GL.Clean(name) then return false end
    return GL.Clean(source, "string")
end

local function observeAuras()
    local f = fight
    if not enabled() or not f or deathHandled or bool(UnitIsPVP, "player") ~= true then return end
    local faction = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    for index = 1, 40 do
        local source = auraSource(index)
        if source == false then break end
        if source and bool(UnitCanAttack, "player", source) == true and bool(UnitIsPVP, source) == true then
            local identity = GL.Identity(source, true)
            if identity and faction and identity.faction and identity.faction ~= faction then
                observeOpponent(f, identity.guid, identity.level, true)
                recordAggression(f, identity, "confirmed", "Effet néfaste posé sur vous par ce joueur hostile pendant le combat.")
            end
        end
    end
end

local function tryAggression()
    local f = combatSession()
    local pending = f and f.pendingAggression
    if not pending then return end
    if deathHandled or bool(UnitIsDeadOrGhost, "player") ~= false then
        f.pendingAggression = nil
        return
    end
    local age = GL.Now() - pending.at
    if age < 1 then return end -- give explicit combat-log evidence priority
    f.pendingAggression = nil
    if age <= 3 and not aggressionBlocked(f) and not f.damageLogged then
        local candidates = pending.lone and pending.candidates or recentAttackers(f, 2)
        local key, only = next(pending.candidates)
        if only and next(pending.candidates, key) == nil and not pending.lone and candidates[key] then
            local seen = pending.idle and pending.idle[only.guid]
            openFight(f, only, "opponent", seen and f.beganAt >= seen and f.beganAt - seen <= 2)
        end
        for key, identity in pairs(pending.candidates) do
            if pending.lone then
                recordAggression(f, identity, "confirmed",
                    "Baisse de santé alors que ce joueur hostile était le seul adversaire en combat autour de vous ; source non confirmée.")
            elseif candidates[key] then
                local pet = f.petAttackers and f.petAttackers[key]
                local evidence = pet and GL.Now() - pet.at <= 2 and "Votre santé a baissé pendant que le familier de ce joueur vous ciblait en combat."
                    or "Baisse de santé pendant que cet adversaire PvP en combat vous ciblait ; participation déduite, source de dégâts non confirmée."
                recordAggression(f, identity, "confirmed", evidence, pet and GL.Now() - pet.at <= 2)
            end
        end
    end
end

function T.Observe(unit, reuseObservation)
    if GL.IsPvPInstance() then return end
    local f = combatSession()
    if not unit then return end
    local identity = GL.Identity(unit, reuseObservation)
    local dead
    if idleOpponents and identity and identity.guid then
        local idle = bool(UnitAffectingCombat, unit) == false and bool(UnitIsDeadOrGhost, unit) == false
        idleOpponents[identity.guid] = idle and idleAt or nil
    end
    if identity then
        local key = identity.guid or identity.key
        local receipt = recentCredits[key]
        if receipt then
            dead = bool(UnitIsDeadOrGhost, unit)
            local now = GL.Now()
            if now < receipt.at or now - receipt.at > 10 then recentCredits[key] = nil
            elseif dead then receipt.observedDead, receipt.at = true, now
            elseif dead == false and receipt.observedDead then recentCredits[key] = nil end
        end
        local record = GL.Get(identity)
        local previousGuild = record and record.guild
        record = GL.RecordSeen(identity)
        if record and GL.ObservePortrait then GL.ObservePortrait(unit) end
        if record and (unit=="target" or not reuseObservation) and GL.InspectDossierUnit then GL.InspectDossierUnit(unit,identity.guid) end
        if record and record.guild ~= previousGuild then GL.Emit("CHANGED", record) end
    end
    if not enabled() or not f or deathHandled then return end
    local hostile = bool(UnitCanAttack, "player", unit) == true
    local engaged = bool(UnitAffectingCombat, unit) == true
    local targetingMe = bool(UnitIsUnit, unit .. "target", "player") == true
    if not identity then
        if hostile and targetingMe and engaged and bool(UnitIsPlayer, unit) == false then
            local guid = GL.Clean(GL.Safe(UnitGUID, unit), "string")
            local controlled = bool(UnitPlayerControlled, unit)
            local owner = controlled and petOwner(guid, unit, f)
            if owner and bool(UnitIsPVP, "player") == true then
                observeOpponent(f, owner.guid, owner ~= GL.Get(owner) and owner.level, true)
                if f.unknownPets then f.unknownPets[guid] = nil end
                f.petAttackers = f.petAttackers or {}
                f.petAttackers[owner.key] = { owner = owner, at = GL.Now() }
            elseif controlled and guid then
                f.unknownPets = f.unknownPets or {}
                f.unknownPets[guid] = true
            else
                f.pve, f.pveAt = true, GL.Now()
                if controlled == false and guid and guid:match("^Creature%-") then f.npcPressure = true end
            end
        end
        return
    end
    if not hostile then
        if engaged and not bool(UnitIsUnit, unit, "player") then f.otherCombatant = true end
        return
    end
    -- A duel can look hostile. Normal same-faction and unflagged encounters are
    -- never inferred; exact combat-log evidence still works for real FFA combat.
    local faction = GL.Clean(GL.Safe(UnitFactionGroup, "player"), "string")
    if not faction or not identity.faction or faction == identity.faction then return end
    if bool(UnitIsPVP, "player") ~= true or bool(UnitIsPVP, unit) ~= true then return end
    -- Every hostile player in combat around you, targeting you or not (see loneAttacker).
    f.nearby = f.nearby or {}
    if fight and engaged and bool(UnitIsDeadOrGhost, unit) == false then
        -- Updated in place: this runs for every hostile player in sight, four times a second.
        local seen = f.nearby[identity.key]
        if seen then seen.identity, seen.at = identity, GL.Now()
        else f.nearby[identity.key] = { identity = identity, at = GL.Now() } end
    else f.nearby[identity.key] = nil end
    local enemy = f.enemies[identity.key]
    if not enemy and identity.guid and identity.alias then
        enemy = f.enemies[identity.alias]
        if enemy then f.enemies[identity.alias], f.enemies[identity.key] = nil, enemy end
    end
    if not enemy then
        if not fight or not engaged then return end
        if not targetingMe and bool(UnitIsUnit, unit, "target") ~= true then return end
        enemy = { identity = identity }
        f.enemies[identity.key] = enemy
    end
    enemy.identity = identity
    if GL.InspectDossierUnit then GL.InspectDossierUnit(unit, identity.guid) end
    local now = GL.Now()
    if dead == nil then dead = bool(UnitIsDeadOrGhost, unit) end
    if dead == false then
        if engaged then
            if targetingMe then
                enemy.targetingMeAt = now
                observeOpponent(f, identity.guid, identity.level, true)
            end
            if bool(UnitIsUnit, unit, "target") == true then enemy.targetedAt = now end
        else enemy.targetingMeAt, enemy.targetedAt = nil, nil end
        if enemy.dead then
            enemy.signalAt, enemy.deadAt, enemy.credited, enemy.otherKiller = nil, nil, nil, nil
            if f.opening and f.opening.guid == identity.guid then f.opening.defeated = true end
            recentCredits[identity.guid or identity.key] = nil
            if identity.alias then recentCredits[identity.alias] = nil end
        end
        enemy.aliveAt, enemy.dead = now, false
    elseif dead == true and enemy.dead == false then
        enemy.dead, enemy.deadAt = true, now
    end
end

local function tryKills()
    local f = combatSession()
    if not enabled() or not f or f.otherCombatant or unresolvedAttack(f) then return end
    -- Honor is shared. Even a named honor line is not personal killing-blow proof.
    -- ponytail: only infer isolated solo encounters; crowded/group fights need CLE proof.
    local grouped = GL.Clean(GL.Safe(GetNumGroupMembers), "number")
    if grouped ~= 0 then return end
    local now, candidate, count = GL.Now(), nil, 0
    for _, enemy in pairs(f.enemies) do
        if enemy.aliveAt and now - enemy.aliveAt <= 6 then
            count = count + 1
            candidate = enemy
        end
    end
    if count ~= 1 or not candidate or candidate.credited or candidate.otherKiller then return end
    local e = candidate
    for _, attack in pairs(f.petAttackers or {}) do
        if attack.owner.guid ~= e.identity.guid and now - attack.at <= 6 then return end
    end
    if not e.deadAt or not e.signalAt or not e.targetingMeAt or not e.targetedAt then return end
    if now - e.deadAt < 1 or now - e.deadAt > 3 then return end
    if math.abs(e.signalAt - e.deadAt) > 2 or e.deadAt - e.aliveAt > 3 then return end
    if e.deadAt - e.targetingMeAt > 4 or e.deadAt - e.targetedAt > 4 then return end
    e.credited = true
    creditKill(e.identity, "observed", "Adversaire vu vivant puis mort, combat mutuel isolé et gain d'honneur concordant.")
end

-- Forever GlobalStrings, build 1.60.1.70938. Only the four named victories
-- report the points from this defeat. COMBATLOG_HONORAWARD also covers quests.
local honorFormats, honorRanks = {}, {}
local honorLines, honorSlots, nextHonorSlot = {}, {}, 1
local hasHonorTemplates = COMBATLOG_HONORGAIN or COMBATLOG_HONORGAIN_NO_RANK
    or COMBATLOG_HONORGAIN_EXHAUSTION1 or COMBATLOG_HONORGAIN_NO_RANK_EXHAUSTION1
local function addHonorFormat(fmt, pointsArg)
    if type(fmt) ~= "string" then return end
    -- Expand the client's Russian plurals and Korean particles once at load.
    local first, last, choices = fmt:find("|4([^;]+);")
    if not first then first, last, choices = fmt:find("|1([^;]+;[^;]+);") end
    if first then
        for word in choices:gmatch("[^:;]+") do
            addHonorFormat(fmt:sub(1, first - 1) .. word .. fmt:sub(last + 1), pointsArg)
        end
        return
    end
    local pattern, capture, cursor, count = "^", {}, 1, 0
    while cursor <= #fmt do
        local at = fmt:find("%", cursor, true) or #fmt + 1
        pattern = pattern .. fmt:sub(cursor, at - 1):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
        if at > #fmt then break end
        local token, position, kind = fmt:sub(at):match("^(%%(%d*%$?)([sd]))")
        if token then
            count = count + 1
            local arg = position == "" and count or tonumber(position:match("^(%d+)%$$"))
            if not arg or capture[arg] or (kind == "d") ~= (arg == pointsArg) then return end
            capture[arg] = count
            pattern = pattern .. (kind == "d" and "([0-9]+)" or "(.-)")
            cursor = at + #token
        elseif fmt:sub(at, at + 1) == "%%" then
            pattern, cursor = pattern .. "%%", at + 2
        else return end
    end
    if capture[1] and capture[pointsArg] and (pointsArg == 2 or capture[2]) then
        honorFormats[#honorFormats + 1] = { pattern = pattern .. "$", name = capture[1],
            points = capture[pointsArg], rank = pointsArg == 3 and capture[2] }
    end
end
addHonorFormat(COMBATLOG_HONORGAIN, 3)
addHonorFormat(COMBATLOG_HONORGAIN_NO_RANK, 2)
addHonorFormat(COMBATLOG_HONORGAIN_EXHAUSTION1, 3)
addHonorFormat(COMBATLOG_HONORGAIN_NO_RANK_EXHAUSTION1, 2)
-- Faction leaders can also award honor. A known player rank identifies the
-- source without requiring a visible unit. Rank 19 is the special NPC rank.
for rank = 0, 19 do
    for faction = 0, 1 do
        local key = ("PVP_RANK_%d_%d"):format(rank, faction)
        for _, label in pairs({ _G[key], _G[key .. "_FEMALE"] }) do
            if label ~= "" then honorRanks[label] = rank == 19 and "leader" or "player" end
        end
    end
end
if PVP_RANK_LEADER then honorRanks[PVP_RANK_LEADER] = "leader" end

local function recordHonorReceipt(message, lineID, f)
    local inside, kind = GL.Safe(IsInInstance)
    if not worldActive or inside ~= false or kind ~= "none" or #message > 2048 then return end
    lineID = GL.Clean(lineID, "number")
    if not (lineID and lineID > 0 and lineID < math.huge and lineID == math.floor(lineID)) then lineID = nil end
    if lineID and honorLines[lineID] then return end
    for _, format in ipairs(honorFormats) do
        local fields = { message:match(format.pattern) }
        local victim = fields[format.name]
        if victim then
            local points = tonumber(fields[format.points])
            local rank = honorRanks[format.rank and fields[format.rank]]
            if not points or points > 2147483647 or rank == "leader" then return end
            victim = victim:match("^|c%x%x%x%x%x%x%x%x(.-)|r$") or victim:match("^|cn[%w_]+:(.-)|r$") or victim
            local linkName = victim:match("^|Hplayer:([^:|]+)[^|]*|h%[[^|]+%]|h$")
            -- Some hyperlinks qualify a complete regional name with -Realm.
            -- A single Given-Realm is still an incomplete regional identity.
            if linkName then linkName = linkName:match("^([^ %-]+ [^ %-]+)%-[^ %-]+$") or linkName end
            victim = linkName or victim
            -- A link may join the two names with a dash: the opponent of the fight says which name it is.
            for _, enemy in pairs(linkName and f and f.enemies or {}) do
                local full = enemy.identity.fullName
                if full and GL.NameKey(full) == GL.NameKey(linkName) then victim = full end
            end
            if #victim > 160 or not victim:match("^[A-Za-z\128-\255][A-Za-z\128-\255'%-]* ?[A-Za-z\128-\255'%-]*$")
                or victim:sub(-1) == " "
                or GL.ContainsControlOrMarkup(victim) then return end
            local name = GL.IdentityFromName(victim)
            local candidate = name and GL.Get(name)
            local verified, ambiguous = linkName or rank == "player", name and GL.db.aliases[name.alias] == false
            local function observe(identity)
                if not identity or identity.fullName ~= victim then return end
                verified = true
                if candidate and candidate.guid and identity.guid and candidate.guid ~= identity.guid then ambiguous = true end
                if not candidate or identity.guid then candidate = identity end
            end
            for _, enemy in pairs(f and f.enemies or {}) do observe(enemy.identity) end
            for _, unit in ipairs(units()) do
                local first, last = GL.Safe(UnitName, unit)
                if type(first) == "string" and (first == victim or
                    (type(last) == "string" and first .. " " .. last == victim)) then
                    -- An NPC or our own character with the printed name makes the source unsafe.
                    if bool(UnitIsPlayer, unit) ~= true or bool(UnitIsUnit, unit, "player") == true then return end
                    observe(GL.Identity(unit))
                end
            end
            if not verified then return end
            local first, last = GL.Safe(UnitName, "player")
            if name and type(first) == "string" and (first == victim or (type(last) == "string" and first .. " " .. last == victim)) then return end
            -- A bare given name is never a unique key on Forever. A client with
            -- no usable lineID delivers one frame event per award; identical text
            -- and timestamps can legitimately describe two separate defeats.
            local identity = name and not ambiguous and (candidate or name) or nil
            if not GL.RecordHonor(identity, points) then return end
            if lineID then
                -- ponytail: remember the last 256 awards; extend this window
                -- if a client begins replaying older native chat lines.
                local old = honorSlots[nextHonorSlot]
                if old then honorLines[old] = nil end
                honorSlots[nextHonorSlot], honorLines[lineID] = lineID, true
                nextHonorSlot = nextHonorSlot % 256 + 1
            end
            return identity
        end
    end
end

-- Owner's rule (0.36.0): honor named for a player you were fighting, without a killing blow from
-- you or your group, is a helping hand, not a victory. The killing blow can be announced just after
-- the honor line, and a solo victory can be inferred up to five seconds after it: the decision waits six seconds, and a victory written later still takes the helping hand back.
-- The journal itself is asked whether a victory was written for this death: the short-lived credit
-- table is emptied by a zone change and by a victim seen alive again.
local function victoryAround(identity, at)
    local record = GL.Get(identity)
    local history = record and record.history or {}
    for i = #history, 1, -1 do
        local e = history[i]
        if type(e) == "table" and type(e.time) == "number" then
            if e.time < at - 10 then return false end
            if e.kind == "kill" and not e.voided then return true end
        end
    end
    return false
end
local function helped(identity)
    local key, at = identity.guid or identity.key, GL.Now()
    local function settle()
        local now, last = GL.Now(), recentHelp[key]
        if victoryAround(identity, at) then return end
        if last and now >= last and now - last <= 15 then return end
        recentHelp[key] = now
        GL.RecordAssist(identity)
    end
    if C_Timer and C_Timer.After then C_Timer.After(6, settle) else settle() end
end

function T.OnHonorMessage(message, lineID)
    message = GL.Clean(message, "string")
    if not enabled() or not message then return end
    local f = combatSession()
    if hasHonorTemplates then
        local identity = recordHonorReceipt(message, lineID, f)
        local enemy = identity and f and (f.enemies[identity.key] or f.enemies[identity.alias])
        if enemy then enemy.signalAt = GL.Now() tryKills() end
        if identity and (enemy or GL.FoughtRecently(identity)) then helped(identity) end
        return
    end
    -- Compatibility with clients missing all named formats: this old signal
    -- can corroborate an isolated kill but cannot establish any points.
    if not f then return end
    for _, enemy in pairs(f.enemies) do
        local name = enemy.identity.fullName
        -- Match the whole known identity; never use only a shared first name.
        if name and enemy.identity.surname and enemy.identity.surname ~= "" then
            local a, b = message:find(name, 1, true)
            if a and (a == 1 or not message:sub(a - 1, a - 1):match("[%w_]"))
                and (b == #message or not message:sub(b + 1, b + 1):match("[%w_]")) then
                enemy.signalAt = GL.Now()
            end
        end
    end
    tryKills()
end

function T.OnHonorCount()
    local count = GL.Clean(GL.Safe(GetPVPSessionStats), "number")
    local increased = count and honorBaseline and count > honorBaseline
    honorBaseline = count or honorBaseline
    if not enabled() or not increased then return end
    local f = combatSession()
    if not f then return end
    for _, enemy in pairs(f.enemies) do enemy.signalAt = GL.Now() end
    tryKills()
end

-- Public Forever API; no combat-log access or protected-data workaround required.
-- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/DeathRecapDocumentation.lua
local function readRecap(death)
    local events = C_DeathRecap and GL.Safe(C_DeathRecap.GetRecapEvents)
    if type(events) ~= "table" then return end
    local rows, newest = {}, nil
    -- Its clock is the server's, the session's or your computer's, which can be seconds away: the last
    -- blow is the death, so the clock that puts it closest is the right one (0.64.2).
    local last, shift
    for _, event in ipairs(events) do
        event = GL.Clean(event, "table")
        local stamp = event and GL.Clean(event.timestamp, "number")
        if stamp and stamp < math.huge and (not last or stamp > last) then last = stamp end
    end
    for _, base in pairs({ death.at, death.uptime or death.at, death.clock or death.at }) do
        if last and (not shift or math.abs(last - base) < math.abs(last + shift - death.at)) then shift = death.at - base end
    end
    for _, event in ipairs(events) do
        event = GL.Clean(event, "table")
        if event then
            local kind = GL.Clean(event.event, "string")
            local stamp = GL.Clean(event.timestamp, "number")
            stamp = stamp and shift and stamp + shift
            local amount = GL.Clean(event.amount, "number")
            if stamp and stamp >= death.at - 10 and stamp <= death.at + 1
                and (not death.previousAt or stamp > death.previousAt)
                and (kind == "SPELL_INSTAKILL" or (damageEvents[kind] and amount and amount > 0 and amount < math.huge)) then
                newest = math.max(newest or stamp, stamp)
                rows[#rows + 1] = {
                    guid = GL.Clean(event.sourceGUID, "string"), name = GL.Clean(event.sourceName, "string"),
                    flags = GL.Clean(event.sourceFlags, "number"), overkill = GL.Clean(event.overkill, "number"),
                    kind = kind, at = stamp, health = GL.Clean(event.currentHP, "number"),
                    amount = amount, spell = publicText(event.spellName), environment = publicText(event.environmentalType),
                }
            end
        end
    end
    if newest and newest >= death.at - 2 and (not lastRecapStamp or newest > lastRecapStamp) then
        return rows, newest
    end
end

local function resolveDeath(flush)
    local death = pendingDeath
    if not death then return end
    if not enabled() then pendingDeath = nil return end
    local rows, stamp = readRecap(death)
    if not flush and not rows and C_DeathRecap and type(C_DeathRecap.GetRecapEvents) == "function"
        and GL.Now() - death.at < 2 then return end
    local participants, lethal, lethalPet = death.candidates, death.confirmed, death.pet
    local petSources
    local hurtBy, hurtAt = {}, {}
    if rows then
        participants = {}
        for _, enemy in pairs(death.fight.enemies) do
            if enemy.damageAt and death.at - enemy.damageAt <= 10 then
                participants[enemy.identity.guid or enemy.identity.key] = enemy.identity
            end
        end
        local waitingForOwner
        petSources = {}
        local recap, me = {}, playerGUID()
        for _, row in ipairs(rows) do
            local identity, viaPet
            local hostile = hostileFlags(row.flags)
            if hostile then identity, viaPet = attacker(row.guid, row.name, row.flags, death.fight) end
            -- Combat log bits 10 through 14 identify player, NPC, pet, guardian or object.
            local sourceType = hostile and math.floor(row.flags / 1024) % 32
            local nameOnly = not row.flags or (not row.guid and (sourceType == 0 or sourceType == 1))
            if not identity and nameOnly and row.name then
                -- Match only an engaged hostile already identified in this fight.
                for _, enemy in pairs(death.fight.enemies) do
                    if enemy.identity.surname and GL.NameKey(enemy.identity.fullName) == GL.NameKey(row.name)
                        and (not row.guid or enemy.identity.guid == row.guid)
                        and (enemy.damageAt or enemy.targetingMeAt) then
                        if identity then identity = nil break end
                        identity = enemy.identity
                    end
                end
            end
            local fatal = row.kind == "SPELL_INSTAKILL" or (row.overkill and row.overkill >= 0 and row.overkill < math.huge)
                or (row.health == 0 and row.at == stamp)
            local line = combatLine(row.kind, row.at, identity and identity.guid or row.guid, me,
                row.name, nil, row.spell, row.environment, row.amount, fatal, row.overkill)
            line.srcPet, line.order = viaPet or nil, #recap + 1
            recap[#recap+1] = line
            if identity then
                local key = identity.guid or identity.key
                participants[key] = identity
                hurtBy[key] = (hurtBy[key] or 0) + (row.amount or 0)
                hurtAt[key] = math.max(hurtAt[key] or 0, row.at)
                if viaPet then petSources[key] = true end
                observeOpponent(death.fight, identity.guid)
                if fatal and not lethal then lethal, lethalPet = identity, viaPet end
            elseif viaPet then waitingForOwner = true end
        end
        for key, identity in pairs(participants) do
            local viaPet = petSources[key]
            recordAggression(death.fight, identity, "confirmed", viaPet and "Le récapitulatif attribue les dégâts au familier de ce joueur."
                or "Récapitulatif de mort : dégâts reçus de ce joueur hostile.", viaPet)
        end
        if not flush and waitingForOwner and C_TooltipInfo and GL.Now() - death.at < 2 then return end
        table.sort(recap, function(a, b) return a.at < b.at or a.at == b.at and a.order < b.order end)
        death.recap = recap
        lastRecapStamp = stamp
    end
    pendingDeath, resolvedDeath = nil, death
    if lethal then
        participants[lethal.guid or lethal.key] = lethal
        recordAggression(death.fight, lethal, "confirmed", "Dégâts létaux explicitement attribués à ce joueur.", lethalPet)
    end
    -- The death goes to the killing blow; the other attackers keep their aggression (owner, 24/11).
    -- Without a known killing blow, every attacker of the last seconds shares it, as before.
    for _, identity in pairs(participants) do
        local confirmed = lethal and (identity.guid or identity.key) == (lethal.guid or lethal.key)
        if lethal and not confirmed then identity = nil end
        if identity then
        local pet = death.fight.petAttackers and death.fight.petAttackers[identity.key]
        local evidence = confirmed and (lethalPet and "Le familier de ce joueur vous a porté le coup fatal."
            or "Dégâts létaux explicitement attribués à ce joueur.")
            or (not rows and pet and death.at - pet.at <= 5 and "Le familier de ce joueur vous ciblait en combat juste avant votre mort. Le coup fatal reste incertain.")
            or "Participation à l’attaque ayant causé votre mort."
        local viaPet = confirmed and lethalPet or (petSources and petSources[identity.guid or identity.key])
            or (not rows and pet and death.at - pet.at <= 5)
        local recorded, event = GL.RecordPvP(identity, "death", "confirmed", evidence, death.id, combatSnapshot(death.fight, identity, viaPet),
            combatReport(death.fight, identity.guid or identity.key, death.recap), confirmed == true)
        if recorded and confirmed then GL.Emit("BOUNTY_DEATH",identity.guid,identity.fullName) end
        if recorded then death.recorded = true end
        -- Shared for want of a killing blow: taken back if the game names the killer a moment later.
        if recorded and event and not confirmed then
            death.shared = death.shared or {}
            death.shared[#death.shared + 1] = { key = recorded.key, who = identity.guid or identity.key, event = event }
        end
        end
    end
    -- Without a known killing blow the death still reaches the guild's journal (owner, 29/11: "les
    -- derniers trucs qui m'ont tué" were missing), under the attacker who hurt you most. Never the
    -- bounties: a notice or a claim on a guess would accuse the wrong player. A killing blow known
    -- a moment later (just below) goes instead, once.
    if not lethal and death.recorded then
        local best, most, latest
        for _, identity in pairs(participants) do
            local enemy = death.fight.enemies[identity.key]
            -- Without a combat log: the recap's blows, else the last one who had you as their target.
            local key = identity.guid or identity.key
            local hurt = enemy and enemy.damage or hurtBy[key] or 0
            local at = enemy and enemy.damageAt or hurtAt[key] or enemy and enemy.targetingMeAt or 0
            if identity.guid and (not best or hurt > most or hurt == most and (at > latest or at == latest and identity.guid < best.guid)) then
                best, most, latest = identity, hurt, at
            end
        end
        if best then
            local function share()
                if not death.killerKnown then GL.Emit("GUILD_DEATH", best.guid, best.fullName) end
            end
            if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(2.5, share) else share() end
        end
    end
end

function T.OnDeath(confirmed, viaPet)
    if pendingDeath and confirmed then pendingDeath.confirmed, pendingDeath.pet = confirmed, viaPet return end
    if deathHandled then
        if confirmed and resolvedDeath and GL.Now() - resolvedDeath.at <= 2 and enabled() then
            local recorded = GL.RecordPvP(confirmed, "death", "confirmed", viaPet and "Le familier de ce joueur vous a porté le coup fatal." or "Dégâts létaux explicitement attribués à ce joueur.",
                resolvedDeath.id, combatSnapshot(resolvedDeath.fight, confirmed, viaPet),
                combatReport(resolvedDeath.fight, confirmed.guid or confirmed.key, resolvedDeath.recap), true)
            if recorded then
                resolvedDeath.killerKnown = true
                GL.Emit("BOUNTY_DEATH",confirmed.guid,confirmed.fullName)
                -- One death, one killer (audit 01/12): the others who shared it for want of a known
                -- killing blow give it back and keep their aggression, as when the killer is known at once.
                local killer = confirmed.guid or confirmed.key
                for _, shared in ipairs(resolvedDeath.shared or {}) do
                    if shared.who ~= killer and not shared.event.voided then
                        GL.VoidPvP(shared.key, shared.event, true, "other-killer")
                    end
                end
            end
        end
        return
    end
    resolvedDeath = nil
    -- Freeze the encounter before waiting for a delayed recap. Later sightings cannot join it.
    deathHandled = true
    local f, now = combatSession(), GL.Now()
    if enabled() then
        local candidates = {}
        if f then
            if f.damageLogged then
                for _, enemy in pairs(f.enemies) do
                    if enemy.damageAt and now - enemy.damageAt <= 10 then
                        candidates[enemy.identity.guid or enemy.identity.key] = enemy.identity
                    end
                end
            elseif not unresolvedAttack(f) then
                for _, identity in pairs(recentAttackers(f, 5)) do candidates[identity.guid or identity.key] = identity end
            end
        end
        pendingDeath = { at = now, previousAt = lastDeathAt, id = nextID("death"), candidates = candidates,
            uptime = GL.Clean(GL.Safe(GetTime), "number"), clock = GL.Clean(GL.Safe(time), "number"),
            confirmed = confirmed, pet = viaPet,
            fight = f or newFight() }
        resolveDeath()
    end
    lastDeathAt = now
end

-- ponytail: require both players on visible unit tokens, idle within two
-- seconds. A bidirectional client encounter feed could cover unseen ambushes.
local function observeOpening(sub, args, me, src, dst, srcName, dstName, srcFlags, dstFlags)
    local idle = fight and fight.idleOpponents or idleOpponents
    if not openingFeed or not idle or not next(idle) or not worldActive or deathHandled then return end
    local pet = GL.Clean(GL.Safe(UnitGUID, "pet"), "string")
    local aura = sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_APPLIED_DOSE" or sub == "SPELL_AURA_REFRESH"
    if aura and GL.Clean(args[15], "string") == "BUFF" then return end
    if priorActions[sub] and src and src == dst then return end
    local function ourUnit(guid)
        if not guid then return false end
        if guid == me or guid == pet then return true end
        local summoned = petOwners[guid]
        local age = summoned and GL.Now() - summoned.at
        return age and age >= 0 and age < 120 and summoned.mine
    end
    local ours, theirs = ourUnit(src), ourUnit(dst)
    if not ours and not theirs then
        if not src or not dst then
            if fight then fight.idleOpponents = nil end
            idleOpponents = nil
            return
        end
        idle[src], idle[dst] = nil, nil
        local fromPet, toPet = petOwners[src], petOwners[dst]
        if fromPet and fromPet.owner then idle[fromPet.owner.guid] = nil end
        if toPet and toPet.owner then idle[toPet.owner.guid] = nil end
        return
    end
    local amountAt = sub == "SWING_DAMAGE" and 12 or 15
    local amount = GL.Clean(args[amountAt], "number")
    if amount == 0 and (sub == "SWING_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "SPELL_DAMAGE") then return end
    if not fight then
        fight, lastFight = newFight(), nil
    end
    local f = fight
    -- Only the earliest personal health damage is eligible. Unknown/indirect
    -- first hits close the window instead of letting later retaliation claim it.
    f.idleOpponents, idleOpponents = nil, nil
    local opponentGUID, opponentName, flags = src, srcName, srcFlags
    if ours then opponentGUID, opponentName, flags = dst, dstName, dstFlags end
    if (sub ~= "SWING_DAMAGE" and sub ~= "RANGE_DAMAGE" and sub ~= "SPELL_DAMAGE")
        or not amount or not (amount > 0 and amount < math.huge) or ours and theirs
        or not hostileFlags(flags) or unresolvedAttack(f) or f.otherCombatant or f.pendingAggression
        or GL.Clean(GL.Safe(GetNumGroupMembers), "number") ~= 0 then return end
    local inside, kind = GL.Safe(IsInInstance)
    if inside ~= false or kind ~= "none" then return end
    local identity = attacker(opponentGUID, opponentName, flags, f)
    local at = identity and idle[identity.guid]
    local now = GL.Now()
    if not at or now < at or now - at > 2 then return end
    for guid in pairs(f.combatants or {}) do if guid ~= identity.guid then return end end
    local relation = GL.Relation(GL.Remember(identity))
    local opener, hadGrudge = ours and "player" or "opponent", relation == "warning" or relation == "enemy"
    local event = GL.RecordOpening(identity, opener, hadGrudge, f.id)
    if event then
        f.opening = {guid = identity.guid, opener = opener, hadGrudge = hadGrudge, priorDeath = event.priorDeath}
        observeOpponent(f, identity.guid, identity ~= GL.Get(identity) and identity.level, true)
    end
end

function T.OnCombatLog(...)
    if not enabled() then return end
    local args
    if select("#", ...) > 0 then args = { ... }
    else
        local getter = (C_CombatLog and C_CombatLog.GetCurrentEventInfo) or CombatLogGetCurrentEventInfo
        -- select preserves nil payload slots, including concealed player names.
        args = type(getter) == "function" and { select(2, pcall(getter)) } or {}
    end
    local sub = GL.Clean(args[2], "string")
    local src = GL.Clean(args[4], "string")
    local dst = GL.Clean(args[8], "string")
    local me = playerGUID()
    if not sub or not me then
        idleOpponents = nil
        if fight then fight.idleOpponents = nil end
        return
    end
    local srcName, dstName = GL.Clean(args[5], "string"), GL.Clean(args[9], "string")
    local srcFlags, dstFlags = args[6], args[10]
    if (fight and fight.idleOpponents or idleOpponents) and (damageEvents[sub] or sub == "SPELL_INSTAKILL"
        or priorActions[sub] and (hostileFlags(srcFlags) or hostileFlags(dstFlags))) then
        -- A witnessed hostile cast, control effect, or miss may precede damage.
        observeOpening(sub, args, me, src, dst, srcName, dstName, srcFlags, dstFlags)
    end
    captureLine(args, sub, me, src, dst, srcName, dstName)
    if sub == "SPELL_SUMMON" and src and src:match("^Player%-") and (src == me or hostileFlags(srcFlags))
        and dst and (dst:match("^Pet%-") or dst:match("^Creature%-")) then
        if src == me then rememberPet(dst, nil, true)
        else
            local owner = identityForGUID(src, srcName)
            if owner then rememberPet(dst, owner) end
        end
    elseif sub == "PARTY_KILL" then
        killingBlow(src, dst, dstName, "Journal de combat : coup fatal personnel (PARTY_KILL).", nil, srcFlags)
    elseif dst ~= me and hostileFlags(dstFlags) and (damageEvents[sub] or sub == "SPELL_INSTAKILL") then
        if src == me and fight and not deathHandled then
            observeOpponent(fight, dst, nil, true)
            if dst and dst:match("^Creature%-") and hasFlag(dstFlags, COMBATLOG_OBJECT_CONTROL_NPC or 512)
                and not petOwners[dst] then fight.npcPressure = true end
        end
        -- Zero overkill is ambiguous across clients. Require a strictly positive
        -- surplus here; PARTY_KILL can still confirm an exact-zero killing blow.
        local amountAt = sub == "SWING_DAMAGE" and 12 or 15
        local amount, excess = GL.Clean(args[amountAt], "number"), GL.Clean(args[amountAt + 1], "number")
        if sub == "SPELL_INSTAKILL" or (sub ~= "ENVIRONMENTAL_DAMAGE" and amount and excess
            and excess > 0 and excess <= amount and amount < math.huge) then
            killingBlow(src, dst, dstName, "Le journal de combat vous attribue les dégâts mortels.", nil, srcFlags)
        end
    -- Only health-damage payloads contain overkill. LEECH/DRAIN use powerType in
    -- that position, and durability damage is not damage to the player either.
    elseif dst == me and (damageEvents[sub] or sub == "SPELL_INSTAKILL") then
        local identity, viaPet = attacker(src, srcName, srcFlags)
        local f = combatSession()
        if not identity and f then
            f.pve, f.pveAt = true, GL.Now()
            if src and src:match("^Creature%-") and hasFlag(srcFlags, COMBATLOG_OBJECT_CONTROL_NPC or 512)
                and hostileFlags(srcFlags) and not viaPet then f.npcPressure = true end
        end
        local hostile = hostileFlags(srcFlags)
        if identity and hostile and not deathHandled then
            -- Initial damage can arrive before PLAYER_REGEN_DISABLED.
            if not fight then fight = newFight() end
            f = fight
            observeOpponent(f, identity.guid, identity ~= GL.Get(identity) and identity.level, true)
            -- DAMAGE_SHIELD is a player's aura (Thorns, Retribution Aura) answering YOUR blow: it makes
            -- nobody an aggressor (audit 24/11). A death from it is still a death.
            if sub ~= "DAMAGE_SHIELD" then
                recordAggression(f, identity, "confirmed", viaPet and "Le journal de combat attribue les dégâts au familier de ce joueur."
                    or "Journal de combat : dégâts reçus de ce joueur hostile (" .. sub .. ").", viaPet)
            end
            local enemy = f.enemies[identity.key] or { identity = identity }
            enemy.damageAt = GL.Now()
            -- How much each one hurt you: without a known killing blow, the guild's journal names the
            -- one who hurt you most (owner, 29/11).
            local hurt = GL.Clean(args[sub == "SWING_DAMAGE" and 12 or 15], "number")
            if hurt and hurt > 0 and hurt < math.huge then enemy.damage = (enemy.damage or 0) + hurt end
            f.enemies[identity.key] = enemy
        end
        -- ponytail: once incoming damage is logged, use its explicit source for this
        -- encounter. Guessing from health could blame the selected player instead.
        if f then f.damageLogged, f.pendingAggression = true, nil end
        local overkill = GL.Clean(args[sub == "SWING_DAMAGE" and 13 or 16], "number")
        if identity and hostile and (sub == "SPELL_INSTAKILL" or (overkill and overkill >= 0)) then
            T.OnDeath(identity, viaPet)
        end
    end
end

-- "%1$s has defeated %2$s in a duel" in the client's language: who won, who lost.
local function duelPattern(template)
    if type(template) ~= "string" then return nil end
    local winnerFirst = (template:find("%%1%$s", 1) or 0) <= (template:find("%%2%$s", 1) or 0)
    local pattern = template:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%d%%%$s", "(.+)"):gsub("%%s", "(.+)")
    return "^" .. pattern .. "$", winnerFirst
end
function T.OnSystemMessage(message)
    -- Not enabled(): that pauses PvP inference during the duel, and the result arrives right then.
    if not GL.db or not GL.Settings().pvpTracking or type(message) ~= "string" or GL.IsPvPInstance() then return end
    for _, template in ipairs({ DUEL_WINNER_KNOCKOUT, DUEL_WINNER_RETREAT }) do
        local pattern, winnerFirst = duelPattern(template)
        local first, second
        if pattern then first, second = message:match(pattern) end
        if first and second then
            local winner, loser = winnerFirst and first or second, winnerFirst and second or first
            local mine = GL.Clean(GL.Safe(UnitName, "player"), "string")
            local identity = GL.Identity("target")
            local other = identity and identity.name
            -- The message names each duellist in full; compare whole names or whole first names.
            local function is(text, name)
                return text == name or GL.SplitName(text) == name
            end
            if mine and other and ((is(winner, mine) and is(loser, other)) or (is(loser, mine) and is(winner, other))) then
                GL.RecordDuel(identity, is(winner, mine))
            end
            return
        end
    end
end

local groupTimers = {}
-- Group members not yet in your book, for this session only (never saved): if you add one within
-- six hours, for instance by marking them Friend after the dungeon, the group counts for them.
local strangers = {}
local function adoptStranger(record)
    local stranger = strangers[record.key]
    if not stranger then return end
    strangers[record.key] = nil
    local me, state = playerGUID(), GL.db.tracker
    if not me or GL.Now() - stranger.at > 6 * 3600 or not GL.Settings().groupTracking or type(state) ~= "table"
        or type(state.groups) ~= "table" or type(state.serial) ~= "number" then return end
    state.serial = state.serial + 1
    local id = me .. ":group:" .. state.serial
    if GL.RecordGroup(stranger.identity, id, stranger.zone) and type(state.groups[me]) == "table" and stranger.current then
        state.groups[me][record.key] = id
    end
end
GL.On("CHANGED", function(record, reason)
    if reason ~= "deleted" then
        if type(record) == "table" and record.key then adoptStranger(record) end
        return
    end
    local groups = type(GL.db.tracker) == "table" and GL.db.tracker.groups
    for _, members in pairs(type(groups) == "table" and groups or {}) do
        if type(members) == "table" and members[record.key] then
            groupTimers[members[record.key]] = nil
            members[record.key] = nil
        end
    end
end)
local function groupTime(timer, now)
    return math.max(0, math.floor((now or GL.Now()) - timer.started))
end
local function stopGroupTime(now, online)
    for id, timer in pairs(groupTimers) do
        if not online or not online[id] then
            timer.event.seconds = GL.GroupDuration(timer.event, now)
            groupTimers[id] = nil
        end
    end
end
function GL.GroupDuration(event, now)
    local seconds = GL.Clean(event.seconds, "number") or 0
    local timer = event.sessionId and groupTimers[event.sessionId]
    return (seconds >= 0 and seconds < math.huge and seconds or 0) + (timer and timer.event == event and groupTime(timer, now) or 0)
end

function T.ScanGroup()
    local now = GL.Now()
    if not worldActive or not GL.db or not GL.Settings().groupTracking or GL.IsPvPInstance() then stopGroupTime(now) return end
    local size = GL.Clean(GL.Safe(GetNumGroupMembers), "number")
    local me = playerGUID()
    if size == nil or not me then stopGroupTime(now) return end
    if type(GL.db.tracker) ~= "table" then GL.db.tracker = {} end
    local state = GL.db.tracker
    if type(state.groups) ~= "table" then state.groups = {} end
    if type(state.serial) ~= "number" or state.serial ~= state.serial or state.serial < 0 or state.serial == math.huge then state.serial = 0 end
    local previous, current = type(state.groups[me]) == "table" and state.groups[me] or {}, {}
    local identified, online = 0, {}
    local raid = bool(IsInRaid) == true
    if size > 0 then
        local selfOnline = GL.Safe(UnitIsConnected, "player") == true
        for i = 1, raid and math.min(size, 40) or 4 do
            local unit = (raid and "raid" or "party") .. i
            local identity = GL.Identity(unit)
            if identity then
                identified = identified + 1
                local record = GL.Get(identity)
                local id = previous[identity.key] or (record and previous[record.key])
                record = GL.RecordSeen(identity)
                if not record and identity.guid then
                    -- Keep the same entry from scan to scan: it carries the time spent together.
                    local known = strangers[identity.key]
                    if not known then
                        strangers[identity.key] = { identity = identity, zone = GL.Where(), at = now }
                    end
                end
                if record then
                    if not id then
                        state.serial = state.serial + 1
                        id = me .. ":group:" .. state.serial
                        GL.RecordGroup(identity, id, GL.Where())
                    end
                    current[record.key] = id
                    if selfOnline and GL.Safe(UnitIsConnected, unit) == true then
                        online[id] = true
                        if not groupTimers[id] then
                            -- A session may predate this login. Accumulate only intervals observed online.
                            for n = #record.history, 1, -1 do
                                local entry = record.history[n]
                                if type(entry) == "table" and entry.kind == "grouped" and entry.sessionId == id then
                                    groupTimers[id] = { event = entry, started = now }
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if identified < math.max(0, size - 1) then
        -- Roster tokens can be incomplete during login or a raid transition.
        for key, id in pairs(previous) do if not current[key] then current[key] = id end end
    end
    state.groups[me] = current
    -- There at the last scan: there until this one, the departure included. A gap between two groups
    -- does not count.
    for _, stranger in pairs(strangers) do
        if stranger.current and stranger.last then
            stranger.together = (stranger.together or 0) + math.max(0, now - stranger.last)
        end
        stranger.current = nil
    end
    for i = 1, size > 0 and (raid and math.min(size, 40) or 4) or 0 do
        local identity = GL.Identity((raid and "raid" or "party") .. i)
        local stranger = identity and strangers[identity.key]
        if stranger then
            stranger.current, stranger.last = true, now
        end
    end
    -- A good group with a stranger who just left: offer once to add them to your book.
    for _, stranger in pairs(strangers) do
        local together = stranger.together or 0
        if not stranger.current and not stranger.suggested and together >= 900 then
            stranger.suggested = true
            GL.Emit("COMPANION_SUGGESTION", stranger.identity, together)
        end
    end
    stopGroupTime(now, online)
end

function T.Poll()
    if not GL.db then return end
    local inside, kind = GL.Safe(IsInInstance)
    if kind == "pvp" or kind == "arena" then
        -- Discard pending inference too, so a late recap cannot cross the boundary.
        fight, lastFight, pendingDeath, idleOpponents, leadLog = nil, nil, nil, nil, nil
        return
    end
    resolveDeath()
    if not fight then
        if worldActive and GL.Settings().pvpTracking and not duel and not deathHandled and inside == false and kind == "none"
            and bool(UnitAffectingCombat, "player") == false and bool(UnitIsDeadOrGhost, "player") == false then
            idleOpponents, idleAt = {}, GL.Now()
        else idleOpponents = nil end
    end
    -- The same units as units(), without a list built four times a second.
    T.Observe("target", true)
    T.Observe("focus", true)
    T.Observe("mouseover", true)
    for unit in pairs(plates) do T.Observe(unit, true) end
    observeHealth()
    observeAuras()
    tryAggression()
    tryKills()
    local now = GL.Now()
    for key, credit in pairs(recentCredits) do if now < credit.at or now - credit.at > 10 then recentCredits[key] = nil end end
    for key, at in pairs(recentHelp) do
        if now < at or now - at > 15 then recentHelp[key] = nil end
    end
end

-- What UNIT_COMBAT says when no harm is done, and the actions that are no attack at all.
local unharmed = { ABSORB = true, BLOCK = true, RESIST = true }
local kindly = { HEAL = true, ENERGIZE = true, BUFF = true, DEBUFF = true }
function T.HandleEvent(event, ...)
    if not GL.db then return end
    local arg, second = ...
    if event == "PLAYER_LOGOUT" or event == "PLAYER_LEAVING_WORLD" then
        worldActive, leadLog, pendingCast = false, nil, nil
        idleOpponents = nil
        if fight then fight.idleOpponents, fight.opening = nil, nil end
        stopGroupTime(GL.Now())
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "PLAYER_ENTERING_WORLD" then worldActive = true end
        recentCredits, idleOpponents, resolvedDeath, leadLog, pendingCast = {}, nil, nil, nil, nil
        petOwners, petSlots, nextPetSlot = {}, {}, 1
        fight, lastFight, plates, duel, duelPendingUntil, pendingDeath = nil, nil, {}, false, nil, nil
        honorBaseline = GL.Clean(GL.Safe(GetPVPSessionStats), "number")
        deathHandled = bool(UnitIsDeadOrGhost, "player") == true
        local visible = C_NamePlate and GL.Safe(C_NamePlate.GetNamePlates)
        for _, plate in ipairs(type(visible) == "table" and visible or {}) do
            local unit = GL.Clean(plate.namePlateUnitToken, "string")
                or (plate.UnitFrame and GL.Clean(plate.UnitFrame.unit, "string"))
            if unit then plates[unit] = true end
        end
        if not deathHandled and enabled() and bool(UnitAffectingCombat, "player") == true then
            fight = newFight()
            T.Poll()
        end
        T.ScanGroup()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION"
        or event == "PARTY_MEMBER_ENABLE" or event == "PARTY_MEMBER_DISABLE" then T.ScanGroup()
    elseif event == "DUEL_REQUESTED" or event == "DUEL_TO_THE_DEATH_REQUESTED" or event == "DUEL_INBOUNDS" or event == "DUEL_OUTOFBOUNDS" then
        duel, leadLog, pendingCast = true, nil, nil
        -- Failed/ignored outgoing requests must not disable tracking forever.
        duelPendingUntil = (event == "DUEL_REQUESTED" or event == "DUEL_TO_THE_DEATH_REQUESTED") and (GL.Now() + 120) or nil
        fight, lastFight, pendingDeath, idleOpponents = nil, nil, nil, nil
    elseif event == "DUEL_FINISHED" then
        duel, duelPendingUntil, leadLog = false, nil, nil
        fight, lastFight, pendingDeath, idleOpponents = nil, nil, nil, nil
    elseif event == "PLAYER_REGEN_DISABLED" then
        if enabled() then
            if not fight then fight = newFight() fight.idleOpponents = idleOpponents end
            idleOpponents = nil
            lastFight = nil
            honorBaseline = GL.Clean(GL.Safe(GetPVPSessionStats), "number")
            T.Poll()
            local strike = fight and fight.strike
            if strike then
                fight.strike = nil
                struck(strike.identity, true, strike.idle)
            end
        end
    elseif event == "PLAYER_ENTER_COMBAT" then autoAttack = true
    elseif event == "PLAYER_LEAVE_COMBAT" then autoAttack = false
    elseif event == "PLAYER_REGEN_ENABLED" then
        idleOpponents, leadLog, pendingCast = nil, nil, nil
        leadWound, leadStrike = nil, nil
        if fight then fight.endedAt = GL.Now() lastFight = fight fight = nil end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if bool(UnitIsDeadOrGhost, "player") == false then
            revivedAt = GL.Now()
            resolveDeath(true)
            deathHandled, resolvedDeath, leadLog, pendingCast = false, nil, nil, nil
            fight, lastFight, pendingDeath, idleOpponents = nil, nil, nil, nil
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        arg = GL.Clean(arg, "string")
        if arg then plates[arg] = true T.Observe(arg) end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        arg = GL.Clean(arg, "string")
        if arg then plates[arg] = nil end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then T.Poll()
    elseif event == "UNIT_AURA" then
        if GL.Clean(arg, "string") == "player" then observeAuras() end
    elseif event == "UNIT_COMBAT" then
        -- Forever hides every amount (read in its documentation, 0.64.2): a wound is a wound, unless
        -- the amount is readable and zero, or the flag says nothing went through.
        local unit, action, flag, raw = GL.Clean(arg, "string"), GL.Clean(second, "string"), (select(3, ...)), (select(4, ...))
        local amount = GL.Clean(raw, "number")
        local wound = action == "WOUND" and (amount and amount > 0 or not amount and type(raw) ~= "nil"
            and not unharmed[GL.Clean(flag, "string") or ""])
        if unit == "player" then
            if action and not kindly[action] then incomingAt = GL.Now() end
            if wound and fight then fight.woundAt = GL.Now() elseif wound then leadWound = GL.Now() end
        elseif unit == "target" and wound and not openingFeed and enabled() then
            -- Your auto-attack, or your pet on that target.
            if bool(UnitIsPlayer, "target") == true and (autoAttack or bool(UnitIsUnit, "pettarget", "target") == true) then
                local identity = bool(UnitCanAttack, "player", "target") == true and GL.Identity("target", true)
                if identity and identity.guid and not sameFaction(identity) then
                    local idle = fight and fight.idleOpponents or not fight and idleOpponents
                    struck(identity, strikesFirst(identity), idle and idle[identity.guid] ~= nil)
                end
            end
        end
    elseif event == "UNIT_TARGET" or event == "UNIT_FLAGS" or event == "UNIT_HEALTH" or event == "UNIT_NAME_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
        arg = GL.Clean(arg, "string")
        if event == "UNIT_HEALTH" then
            -- Health changes many times a second in a fight (audit 01/12: a full look at each one, for
            -- every unit, raid members included). Groupmates are no opponents and the group scan sees
            -- them; any other unit, and your own health, are looked at four times a second at most.
            if not arg or arg:match("^party%d") or arg:match("^raid%d") then return end
            local clock = GL.Clean(GL.Safe(GetTime), "number")
            if clock then
                local last = healthSeen[arg]
                if last and clock >= last and clock - last < 0.25 then return end
                healthSeen[arg] = clock
            end
        end
        if event == "UNIT_HEALTH" and arg == "player" then T.Poll() else T.Observe(arg) end
    elseif event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not openingFeed then observePlayerCast(event, ...) end
    elseif event == "PLAYER_DEAD" then T.OnDeath()
    elseif event == "PARTY_KILL" then
        local me = playerGUID()
        if me and GL.Clean(second, "string") == me and enabled() then
            local killer = identityForGUID(GL.Clean(arg, "string"))
            if killer then T.OnDeath(killer) end
        else
            killingBlow(arg, second, nil, "Le jeu vous attribue le coup fatal (PARTY_KILL).", true)
        end
    elseif event == "CHAT_MSG_SYSTEM" then T.OnSystemMessage(GL.Clean(arg, "string"))
    elseif event == "PLAYER_PVP_KILLS_CHANGED" then T.OnHonorCount()
    elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then T.OnHonorMessage(arg, (select(11, ...))) -- field 12 is the sender, never the victim
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then T.OnCombatLog() end
end

GL.On("READY", function()
    if registered then return end
    registered = true
    session = tostring(GL.Now()) .. ":" .. tostring(GL.Safe(GetTimePreciseSec) or GL.Safe(GetTime) or 0)
    local events = {
        "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE",
        "UNIT_CONNECTION", "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT",
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_TARGET", "UNIT_FLAGS", "UNIT_HEALTH", "UNIT_NAME_UPDATE", "PLAYER_GUILD_UPDATE",
        "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "PLAYER_PVP_KILLS_CHANGED", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_SYSTEM", "DUEL_REQUESTED", "DUEL_TO_THE_DEATH_REQUESTED", "DUEL_INBOUNDS", "DUEL_OUTOFBOUNDS", "DUEL_FINISHED",
    }
    T.nativeKillEvent = pcall(frame.RegisterEvent, frame, "PARTY_KILL")
    for _, event in ipairs(events) do pcall(frame.RegisterEvent, frame, event) end
    for _, watched in ipairs({ { "UNIT_AURA", "player" }, { "UNIT_COMBAT", "player", "target" } }) do
        if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, unpack(watched))
        else pcall(frame.RegisterEvent, frame, watched[1]) end
    end
    -- Forever may reject registration even when the getter exists.
    if (C_CombatLog and C_CombatLog.GetCurrentEventInfo) or CombatLogGetCurrentEventInfo then
        openingFeed = pcall(frame.RegisterEvent, frame, "COMBAT_LOG_EVENT_UNFILTERED")
    end
    if not openingFeed then
        for _, event in ipairs({"UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED"}) do
            if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, event, "player")
            else pcall(frame.RegisterEvent, frame, event) end
        end
    end
    -- Blizzard's player menu and /duel call StartDuel. A secure post-hook observes
    -- outgoing requests; DUEL_REQUESTED is only delivered to the recipient.
    if type(hooksecurefunc) == "function" and type(StartDuel) == "function" then
        pcall(hooksecurefunc, "StartDuel", function() T.HandleEvent("DUEL_REQUESTED") end)
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        local ok, err = pcall(T.HandleEvent, event, ...)
        if not ok then GL.Debug(L("Suivi JcJ : %s"):format(tostring(err))) end
    end)
    local elapsedTotal = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 0.25 then return end
        elapsedTotal = 0
        local ok, err = pcall(T.Poll)
        if not ok then GL.Debug(L("Suivi JcJ : %s"):format(tostring(err))) end
    end)
    honorBaseline = GL.Clean(GL.Safe(GetPVPSessionStats), "number")
    deathHandled = bool(UnitIsDeadOrGhost, "player") == true
    -- Roster data can still be empty at ADDON_LOADED; PLAYER_ENTERING_WORLD scans it.
end)

GL.On("SETTINGS", function()
    if not GL.Settings().pvpTracking then fight, lastFight, pendingDeath, idleOpponents, leadLog, pendingCast = nil, nil, nil, nil, nil, nil end
    T.ScanGroup()
end)
