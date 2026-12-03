-- 0.65.1 (owner, 03/12): what the issuer of a bounty decided reaches a member who logs in while the issuer
-- is away: the winner, a withdrawal, a renewal. The issuer's own word wins over what others passed on.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local DAY = 86400
local now = 1800000000
GetServerTime = function() return now end
mock.units.player.guild, mock.units.player.realm = "Guild", "Realm"
GetNormalizedRealmName = function() return "Realm" end
local me, issuer, hunter, rival, mate = mock.units.player.guid, "Player-1-issuer", "Player-1-hunter", "Player-1-rival", "Player-1-mate"
local roster = { { "Testeur-Realm", me, true }, { "Issuer-Realm", issuer, false }, { "Hunter-Realm", hunter, false },
    { "Rival-Realm", rival, false }, { "Mate-Realm", mate, true } }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return unpack({ [1] = roster[i][1], [9] = roster[i][3], [17] = roster[i][2] }, 1, 17) end
local sent = {}
C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text return 0 end
C_ChatInfo.InChatMessagingLockdown = function() return false end
local tick
C_Timer = { NewTicker = function(every, fn)
    if every == 0.5 then tick = fn end
    return { Cancel = function() end }
end, After = function(_, fn) fn() end }
mock.Fire("PLAYER_LOGIN")
mock.Fire("GUILD_ROSTER_UPDATE")
local B = GL.Bounties
local function hear(text, from) mock.Fire("CHAT_MSG_ADDON", "GLBounty1", text, "GUILD", from) end
local function relay(text) hear("R;" .. text, "Mate-Realm") end
local seq = 0
local function line(kind, actor, order, value, detail)
    seq = seq + 1
    local id = now * 1000 + seq
    return table.concat({ kind, actor, id, now, order, value, detail }, ";"), actor .. ":" .. id
end
local function bounty(n)
    local text, id = line("O", issuer, "Player-2-target" .. n, 50000, "Cible " .. n)
    relay(text)
    assert(B.List()[id].state == "open")
    now = now + 60
    return id
end

-- The winner: named while we and the issuer were never connected together. Our pledge is owed.
local won = bounty(1)
assert(B.Pledge(won, 20000))
now = now + 60
local claim, claimKey = line("K", hunter, won, "", "")
relay(claim)
assert(B.List()[won].state == "open", "a relayed claim alone still counts for nothing")
now = now + 5
local crowned = line("F", issuer, won, claimKey, "")
relay(crowned)
local o = B.List()[won]
assert(o.winner and o.winner.actor == hunter and o.state == "fulfilled", tostring(o.state))
assert(B.Due(o, me, hunter) == 20000, "the payer knows what is owed: " .. tostring(B.Due(o, me, hunter)))

-- A receipt is still said by the one who received only.
local received = line("V", hunter, won, "0,20000", me)
relay(received)
assert(not next(B.List()[won].arrivals), "nobody else confirms a receipt")

-- A renewal, then a withdrawal.
local renewed = bounty(2)
local before = B.List()[renewed].expires
now = now + 5 * DAY
relay((line("U", issuer, renewed, "1", "Vers le moulin")))
o = B.List()[renewed]
assert(o.expires > before and o.note == "Vers le moulin")
now = now + 60
relay((line("X", issuer, renewed, "", "")))
assert(B.List()[renewed].state == "withdrawn", B.List()[renewed].state)

-- We pass them on in our turn.
sent = {}
hear("Q", "Mate-Realm")
for _ = 1, 200 do now = now + 1 tick() end
local passed = {}
for _, text in ipairs(sent) do
    local kind = text:match("^R;(%a);" .. issuer:gsub("%-", "%%-"))
    if kind then passed[kind] = true end
end
assert(passed.F and passed.X and passed.U and passed.O, "the issuer's decisions are in our catch-up answer")

-- A withdrawal and a winner made up in the issuer's name: the issuer's own word wins.
local kept = bounty(3)
relay((line("X", issuer, kept, "", "")))
assert(B.List()[kept].state == "withdrawn")
local disputed = bounty(4)
local first, firstKey = line("K", rival, disputed, "", "")
relay(first)
now = now + 10
local second, secondKey = line("K", hunter, disputed, "", "")
relay(second)
now = now + 10
relay((line("F", issuer, disputed, firstKey, "")))
assert(B.List()[disputed].winner.actor == rival)
roster[2][3] = true
mock.Fire("GUILD_ROSTER_UPDATE")
now = now + 60
hear((line("U", issuer, kept, "0", "Toujours valable")), "Issuer-Realm")
assert(B.List()[kept].state == "open" and B.List()[kept].note == "Toujours valable", B.List()[kept].state)
hear((line("F", issuer, disputed, secondKey, "")), "Issuer-Realm")
assert(B.List()[disputed].winner.actor == hunter, "the winner heard from the issuer")

-- Connected, the issuer speaks for itself: what others say in its name is refused.
local gone = line("X", issuer, kept, "", "")
relay(gone)
assert(B.List()[kept].state == "open", "a connected member speaks for itself")
-- And nobody changes our own bounties.
local mine = assert(B.Post("Player-2-mine", "Ma cible", 1000))
now = now + 60
relay((line("X", me, mine, "", "")))
assert(B.List()[mine].state == "open", "our bounty is ours")
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS bounty relayed decisions: winner, renewal and withdrawal while the issuer is away, the issuer's own word wins")
