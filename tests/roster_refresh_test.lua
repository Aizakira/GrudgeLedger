-- The guild list is told again whenever an addon asks for it: the guild sharing refresh it starts runs
-- once per ten seconds at most, and the last one asked meanwhile is never lost (13/12).
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local S = GL.SharedDossiers
local clock, timers = 100, {}
GetTime = function() return clock end
C_Timer = C_Timer or {}
C_Timer.After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end
local runs, refresh = 0, S.RefreshOpinions
S.RefreshOpinions = function(...) runs = runs + 1 return refresh(...) end
mock.Fire("GUILD_ROSTER_UPDATE")
assert(runs == 1, "the first roster update refreshes at once")
for i = 1, 20 do
    clock = clock + 0.4
    mock.Fire("GUILD_ROSTER_UPDATE")
end
assert(runs == 1 and #timers == 1, "updates within ten seconds wait for one refresh")
assert(math.abs(timers[1].at - 110) < 1e-9, "the waiting refresh runs ten seconds after the last one")
clock = timers[1].at
timers[1].fn()
assert(runs == 2, "the update asked meanwhile is not lost")
mock.Fire("PLAYER_ENTERING_WORLD")
assert(runs == 3, "entering the world still refreshes at once")
clock = clock + 10
local waiting = #timers
mock.Fire("GUILD_ROSTER_UPDATE")
assert(runs == 4 and #timers == waiting, "after ten quiet seconds a roster update refreshes at once")
S.RefreshOpinions = refresh
assert(#GL.errors == 0, GL.errors[1] and GL.errors[1].text)
print("PASS roster refresh: guild sharing refreshed once per ten seconds of roster updates, the last one kept")
