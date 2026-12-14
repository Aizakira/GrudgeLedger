-- The public package (owner, 29/11): no test or measurement command. They come with the developers'
-- addon "Grudge Ledger · outils de test" (GrudgeLedgerDev), never in the release ZIP.
TEST_RELEASE = true
local mock, _, sounds = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
TEST_RELEASE = nil
local GL = GrudgeLedger
local printed = {}
GL.Print = function(text) printed[#printed + 1] = text end
assert(GL.DevCommands == nil and GL.DevHelp == nil and not SlashCmdList.GRUDGELEDGERPROBE, "no developers' tool in the public addon")
local heard = #sounds
for _, word in ipairs({ "test ennemi", "test tout", "apercu horde", "apercu guildes", "avis", "carte", "sonde", "probe" }) do
    local before = #printed
    SlashCmdList.GRUDGELEDGER(word)
    assert(#printed == before + 1 and printed[#printed]:find("Commandes : /gl", 1, true), word .. ": " .. tostring(printed[#printed]))
end
assert(#sounds == heard and not (GrudgeLedgerAlertPreview and GrudgeLedgerAlertPreview:IsShown())
    and not (GrudgeLedgerNearbyAlert and GrudgeLedgerNearbyAlert:IsShown()), "no test alert")
assert(not printed[#printed]:find("apercu", 1, true) and not printed[#printed]:find("/gl test", 1, true))
-- The ZIP is the committed GrudgeLedger folder only: the developers' addon lives beside it.
local toc = assert(io.open(TEST_ROOT .. "/GrudgeLedger.toc", "r")):read("*a")
assert(not toc:find("MinimapProbe", 1, true) and not toc:find("DevTools", 1, true))
assert(not io.open(TEST_ROOT .. "/DevTools.lua", "r") and not io.open(TEST_ROOT .. "/MinimapProbe.lua", "r"))
print("PASS release package: no test command, no probe, the developers' tools stay in GrudgeLedgerDev")
