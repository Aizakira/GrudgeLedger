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
    revenge = "revanche", group = "groupe", won = "gagnee", ["gagnée"] = "gagnee", due = "regler", ["régler"] = "regler",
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

-- Listed under the public commands, on this client only.
GL.DevHelp = L("Outils de test : /gl test, /gl apercu horde|alliance|guildes, /gl avis, /gl carte, /gl sonde, /gl images, /glprobe")
