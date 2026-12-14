-- The bounty view is kept between reads (13/12) and rebuilt whenever what it reads changes: a line of
-- the log written or received, a claim heard, the roster, or the clock alone (an expiry, the 38 days).
local clients, now, network = {}, 1800000000, {}
local target="Player-9-dead"
local function client(i)
    local id="Player-1-"..i
    local c={id=id,name="Member"..i.."-Realm",online=true,guild="Guild",db={}}
    clients[i]=c
    local env=setmetatable({}, {__index=_G})
    local ev={}
    env.GrudgeLedger={db=c.db,Safe=function(f,...) return f(...) end,Clean=function(v,k) if type(v)==k then return v end end,Now=function() return now end,
        -- The real one is Core's; guild_names_test.lua plays the writings the game sends.
        NameKey=function(v) return (v:lower():gsub("%-realm$","")) end,
        RequestArmory=function(key,name,guid) c.request={key,name,guid} end,
        ContainsControlOrMarkup=function(v) return v:find("[|%c]") end,
        On=function(k,v) ev[k]=v end}
    env.GetGuildInfo=function() return c.guild,nil,nil,"Realm" end
    env.GetNormalizedRealmName=function() return "Realm" end
    env.UnitGUID=function(u) return u=="player" and id or clients[1].id end
    env.GetNumGuildMembers=function() return #clients end
    env.GetGuildRosterInfo=function(n)
        local a={[1]=clients[n].name,[17]=clients[n].id};return unpack(a,1,17)
    end
    env.IsInRaid=function() return false end
    env.GetNumGroupMembers=function() return c.group and 2 or 0 end
    env.UnitExists=function(u) return u=="party1" end
    env.UnitIsUnit=function() return false end
    env.UnitIsVisible=function() return true end
    -- Each frame receives only the events it registered, as in the game.
    local frames={}
    env.CreateFrame=function()
        local frame={events={}}
        frame.RegisterEvent=function(self,name) self.events[name]=true end
        frame.SetScript=function(self,_,fn) self.handler=fn end
        frames[#frames+1]=frame
        return frame
    end
    c.event=function(_,name,...)
        for _,frame in ipairs(frames) do
            if frame.events[name] and frame.handler then frame.handler(frame,name,...) end
        end
    end
    env.C_Timer={NewTicker=function(_,f) c.tick=f end}
    env.C_ChatInfo={RegisterAddonMessagePrefix=function() end,SendAddonMessage=function(p,t,ch)
        network[#network+1]={i,p,t,ch,c.name};return 0 end}
    for _,name in ipairs({"Transport.lua","Bounties.lua"}) do
        local f=assert(loadfile(TEST_ROOT.."/"..name));setfenv(f,env);f()
    end
    c.env=env;c.b=env.GrudgeLedger.Bounties;c.hook=ev
    c.event(nil,"PLAYER_LOGIN")
    for _,p in ipairs(clients) do if p.online then p.event(nil,"GUILD_ROSTER_UPDATE") end end
    return c
end
-- Messages may wait in a client's queue (the login relay leaves after a random delay): the network
-- is quiet only when nothing is in flight and nothing is queued.
local function queued()
    for _,c in ipairs(clients) do
        local s=c.online and c.b.GuildScope()
        if s then
            local urgent,bulk=c.env.GrudgeLedger.Transport.Pending(s)
            if urgent+bulk>0 then return true end
        end
    end
    return false
end
local function flush()
    for _=1,400 do
        now=now+1
        for _,c in ipairs(clients) do if c.online then c.tick() end end
        if #network==0 and not queued() then return end
        local batch=network;network={}
        for _,m in ipairs(batch) do
            for _,c in ipairs(clients) do
                if c.online and c.guild==clients[m[1]].guild then
                    for j=1,2 do c.event(nil,"CHAT_MSG_ADDON",m[2],m[3],m[4],m[5]) end
                end
            end
        end
    end
    error("message loop")
end
local a,b=client(1),client(2)
local empty=a.b.List()
assert(a.b.List()==empty, "an unchanged log gives the same view")
local order=assert(a.b.Post(target,"Target Player",100000))
local posted=a.b.List()
assert(posted~=empty and posted[order].state=="open", "a line written is read at once")
flush()
local seen=b.b.List()
assert(seen[order] and b.b.List()==seen, "a line received is read at once, then kept")
assert(b.b.Pledge(order,50000))
flush()
assert(a.b.List()[order].pot[b.id]==50000, "a pledge received is read at once")
local kept=a.b.List()
a.event(nil,"GUILD_ROSTER_UPDATE")
assert(a.b.List()==kept, "the same roster keeps the view")
b.env.GrudgeLedger.Print=function() end
local c=client(3)
flush()
assert(a.b.List()~=kept, "a new member is a new view (payments read the roster)")
-- A claim heard: the second contract is won for everyone.
local other="Player-9-other"
local second=assert(a.b.Post(other,"Other Player",1000))
flush()
assert(c.b.List()[second].state=="open")
c.group=true
c.hook.BOUNTY_KILL(other)
flush()
-- Claimed, then fulfilled at once: the issuer is online and names the winner.
assert(c.b.List()[second].state=="fulfilled" and b.b.List()[second].state=="fulfilled", "a claim is read at once")
-- The clock alone: the first contract expires, then its lines leave after 38 days.
local o=b.b.List()[order]
assert(o.state=="open")
local open=b.b.List()
now=o.expires
assert(b.b.List()[order].state=="open", "not expired at its last second")
now=o.expires+1
assert(b.b.List()~=open and b.b.List()[order].state=="expired", "an order expires on time with no new line")
now=o.at+38*86400+1
assert(b.b.List()[order]==nil, "a line older than 38 days leaves the view")
-- The view kept for archiving (every line, whatever its age) is a separate one.
assert(b.b.Authors()[a.id], "archiving reads still see the old lines")
print("PASS bounty view cache: kept while nothing changes, rebuilt for lines written or received, pledges, claims, "
    .."roster changes, expiry and the 38 days")
