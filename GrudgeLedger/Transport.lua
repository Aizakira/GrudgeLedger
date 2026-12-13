-- The single door between Grudge Ledger and the guild addon channel.
-- Other modules hand over finished messages; this file sends, retries, receives,
-- splits long bodies and reassembles them. It knows nothing about bounties or dossiers.
local GL = GrudgeLedger
local T = {}
GL.Transport = T

local PREFIX = "GLBounty1"
-- Long transfers are only sent after every pending bounty or guild-card message.
local urgent, bulk = {}, {}
local queuedText = {}
local batches = {}
local active
local receiver

-- Enum.SendAddonMessageResult on Forever 1.60.1 (build 70959).
local SUCCESS = 0
-- Temporary refusals: keep the message and try again on a later tick.
local WAIT = { [3] = true, [8] = true, [11] = true }
local GENERAL_ERROR = 9
-- A message refused for an unknown reason is retried three times, then dropped.
local MAX_ATTEMPTS = 3
-- 512 waiting fragments is about eight minutes of sending at the game's sustained rate.
local BULK_LIMIT = 512

local function reset(scope)
    if active == scope then
        return
    end
    active = scope
    urgent = {}
    bulk = {}
    queuedText = {}
    batches = {}
end

function T.Available()
    return C_ChatInfo ~= nil and C_ChatInfo.RegisterAddonMessagePrefix ~= nil and C_ChatInfo.SendAddonMessage ~= nil
        and C_Timer ~= nil and C_Timer.NewTicker ~= nil
end

-- Bounty events, catch-up and guild cards: one message each, sent first.
function T.Send(scope, text)
    reset(scope)
    if queuedText[text] then
        return
    end
    queuedText[text] = true
    urgent[#urgent + 1] = { text = text }
end

-- A batch of fragments sent in order after urgent messages.
-- opts.key names the batch so it can be cancelled before its first fragment leaves.
-- opts.delay holds the batch back for that many seconds.
function T.SendBatch(scope, messages, opts)
    reset(scope)
    opts = opts or {}
    if #bulk + #messages > BULK_LIMIT then
        return false
    end
    local batch = { key = opts.key, due = GL.Now() + (opts.delay or 0), started = false }
    for _, text in ipairs(messages) do
        bulk[#bulk + 1] = { text = text, batch = batch }
    end
    if batch.key then
        batches[batch.key] = batch
    end
    return true
end

-- "queued" while no fragment has left, "sending" afterwards, nil once finished or unknown.
function T.State(scope, key)
    if active ~= scope then
        return nil
    end
    local batch = batches[key]
    if not batch then
        return nil
    end
    return batch.started and "sending" or "queued"
end

local function removeBatch(batch)
    local kept = {}
    for _, item in ipairs(bulk) do
        if item.batch ~= batch then
            kept[#kept + 1] = item
        end
    end
    bulk = kept
    if batch.key and batches[batch.key] == batch then
        batches[batch.key] = nil
    end
end

-- Removes a batch that has not started. A started batch finishes so receivers are not left with half a transfer.
function T.Cancel(scope, key)
    if active ~= scope then
        return false
    end
    local batch = batches[key]
    if not batch or batch.started then
        return false
    end
    removeBatch(batch)
    return true
end

function T.Pending(scope)
    if active ~= scope then
        return 0, 0
    end
    return #urgent, #bulk
end

function T.Split(body, size)
    local parts = {}
    for first = 1, #body, size do
        parts[#parts + 1] = body:sub(first, first + size - 1)
    end
    return parts
end

-- Reassembly with bounded memory.
-- A transfer opens only on its first fragment, a sender has one open transfer at a time,
-- fragments must follow in order and a silent transfer expires.
function T.Reassembler(limits)
    local open = {}
    local assembler = {}
    function assembler.Add(sender, id, part, total, body)
        local now = GL.Now()
        local count = 0
        for key, transfer in pairs(open) do
            if now - transfer.last > limits.idle then
                open[key] = nil
            else
                count = count + 1
            end
        end
        local transfer = open[sender]
        if part == 1 then
            if transfer and transfer.id == id and transfer.parts[1] == body then
                return nil
            end
            if not transfer and count >= limits.slots then
                return nil
            end
            transfer = { id = id, total = total, parts = {}, last = now }
            open[sender] = transfer
        elseif not transfer or transfer.id ~= id or transfer.total ~= total then
            return nil
        end
        local received = #transfer.parts
        if part <= received then
            if transfer.parts[part] ~= body then
                open[sender] = nil
            end
            return nil
        end
        if part ~= received + 1 then
            open[sender] = nil
            return nil
        end
        transfer.parts[part] = body
        transfer.last = now
        if part < total then
            return nil
        end
        open[sender] = nil
        return table.concat(transfer.parts)
    end
    function assembler.Open()
        local n = 0
        for _ in pairs(open) do
            n = n + 1
        end
        return n
    end
    return assembler
end

function T.OnReceive(handler)
    receiver = handler
end

local function nextItem()
    if urgent[1] then
        return urgent, urgent[1]
    end
    local item = bulk[1]
    if item and item.batch.due <= GL.Now() then
        return bulk, item
    end
end

local function finish(lane, item)
    table.remove(lane, 1)
    if lane == urgent then
        queuedText[item.text] = nil
        return
    end
    local batch = item.batch
    local following = bulk[1]
    if not following or following.batch ~= batch then
        if batch.key and batches[batch.key] == batch then
            batches[batch.key] = nil
        end
    end
end

local function drop(lane, item)
    if lane == urgent then
        finish(lane, item)
        return
    end
    -- The rest of a batch is useless once one of its fragments is lost.
    removeBatch(item.batch)
end

local function messagingLocked()
    local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not check then
        return false
    end
    local ok, locked = pcall(check)
    return ok and locked == true
end

local function tick()
    -- Messages queued for a guild the player has left are never sent to the new one.
    if not active or not GL.Bounties or GL.Bounties.GuildScope() ~= active or messagingLocked() then
        return
    end
    local lane, item = nextItem()
    if not item then
        return
    end
    if lane == bulk then
        item.batch.started = true
    end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.text, "GUILD")
    -- Older clients return nothing or a boolean; Forever returns a result code.
    if ok and (result == nil or result == true or result == SUCCESS) then
        finish(lane, item)
        return
    end
    if ok and WAIT[result] then
        return
    end
    if not ok or result == false or result == GENERAL_ERROR then
        item.attempts = (item.attempts or 0) + 1
        if item.attempts < MAX_ATTEMPTS then
            return
        end
    end
    drop(lane, item)
end

-- Friends (0.64.0, Friends.lua): one message to one friend at a time, on a prefix and a queue of
-- their own, one a second. Forever refuses addon messages on custom channels: a friend outside the
-- guild is only reached this way. The guild's lanes are never held up by it. "to" is a character's
-- name (a whisper) or a Battle.net game account (0.64.1: Forever's friends are Battle.net's).
local FRIEND_PREFIX = "GLAmis1"
local WHISPER_MAX = 120
local OFFLINE = 12
local whispers, whisperTicker, whisperReceiver, whisperSent, whisperReady = {}, nil, nil, nil, false
local function sendToFriend(item)
    if type(item.to) == "number" then
        local send = C_BattleNet and C_BattleNet.SendGameData or BNSendGameData
        if type(send) ~= "function" then return false end
        return pcall(send, item.to, FRIEND_PREFIX, item.text)
    end
    return pcall(C_ChatInfo.SendAddonMessage, FRIEND_PREFIX, item.text, "WHISPER", item.to)
end
local function whisperTick()
    local item = whispers[1]
    if not item or messagingLocked() then return end
    local ok, result = sendToFriend(item)
    local outcome
    if ok and WAIT[result] then
        outcome = "wait"
    else
        table.remove(whispers, 1)
        outcome = ok and (result == nil or result == true or result == SUCCESS) and "sent" or ok and result == OFFLINE and "offline" or "failed"
    end
    if whisperSent then pcall(whisperSent, item.to, outcome) end
end
-- urgent: a fight or a call for help goes before the greetings still waiting.
function T.Whisper(to, text, urgent)
    local known = type(to) == "number" or type(to) == "string" and to ~= ""
    if not whisperReady or not known or type(text) ~= "string" or #text > 250 then return false end
    if #whispers >= WHISPER_MAX then
        if not urgent then return false end
        table.remove(whispers)
    end
    local place = #whispers + 1
    if urgent then
        place = 1
        while whispers[place] and whispers[place].urgent do place = place + 1 end
    end
    table.insert(whispers, place, { to = to, text = text, urgent = urgent })
    -- The clock starts with the first message: nothing runs for a player without friends.
    if not whisperTicker then whisperTicker = C_Timer.NewTicker(1, whisperTick) end
    return true
end
-- handler(text, sender) for each message heard, sender being a name or a Battle.net game account;
-- sent(to, "sent" | "wait" | "offline" | "failed").
function T.OnWhisper(handler, sent)
    whisperReceiver, whisperSent = handler, sent
end
function T.Whispers() return #whispers end

-- A reader's error (audit 13/12) is noted for /gl debug instead of reaching the game, which would open
-- its error window at every message heard. The next message is read as usual.
local function deliver(handler, label, ...)
    local ok, err = pcall(handler, ...)
    if not ok and GL.Debug then
        GL.Debug(label .. ": " .. tostring(err))
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
pcall(frame.RegisterEvent, frame, "BN_CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
    if not T.Available() then
        return
    end
    if event == "PLAYER_LOGIN" then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        C_ChatInfo.RegisterAddonMessagePrefix(FRIEND_PREFIX)
        whisperReady = true
        -- Two attempts per second; the game's own limit answers 3 when the prefix allowance is spent.
        C_Timer.NewTicker(0.5, tick)
        return
    end
    -- A value the game protects can be neither compared nor read.
    prefix = GL.Clean(prefix, "string")
    if prefix == FRIEND_PREFIX then
        local battleNet = event == "BN_CHAT_MSG_ADDON"
        text, sender = GL.Clean(text, "string"), GL.Clean(sender, battleNet and "number" or "string")
        if whisperReceiver and text and sender and (battleNet or channel == "WHISPER") then deliver(whisperReceiver, FRIEND_PREFIX, text, sender) end
        return
    end
    if event ~= "CHAT_MSG_ADDON" then return end
    if prefix ~= PREFIX or channel ~= "GUILD" or not receiver then
        return
    end
    deliver(receiver, PREFIX, text, sender)
end)
