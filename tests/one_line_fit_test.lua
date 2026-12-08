-- A one-line word never stays cut (owner's capture, 28/11: "Ennemis de la g…" in the Guilde book,
-- once the entries had their icon). In the game the book's font may not be loaded when a button is
-- built: the width of its word reads 0 and nothing shrinks. The word is measured again a moment
-- later and when its button shows.
local mock = assert(loadfile(TEST_WORK .. "/tests/addon_mock.lua"))()
local GL = GrudgeLedger
local UI = GL.UITheme
local methods = getmetatable(UIParent).__index
local loading = true
local measure = methods.GetStringWidth
function methods:GetStringWidth()
    if loading then return 0 end
    local size = self.font and self.font[2] or 13
    return #(self.text or "") * size * 0.5
end
local later = {}
C_Timer = C_Timer or {}
local after = C_Timer.After
C_Timer.After = function(_, fn) later[#later + 1] = fn end
local b = UI.button(UIParent, "Ennemis de la guilde", 0, 0, 168, function() end, true, nil, "ennemis-guilde")
local base = b.caption.font[2]
assert(#later >= 1, "the word is measured again later when the font is not there yet")
-- The font arrives: the next measure shrinks the word to the button, its icon's room kept.
loading = false
for _, fn in ipairs(later) do fn() end
local size = b.caption.font[2]
assert(size < base and #b.caption.text * size * 0.5 <= 168 - 48 - 2, ("%s -> %s"):format(base, size))
-- And it fits again whenever the button shows (a new reading size, another language).
b.caption.font[2] = base
if b.scripts.OnShow then b.scripts.OnShow(b) end
assert(b.caption.font[2] < base, "fitted again when the button shows")
methods.GetStringWidth, C_Timer.After = measure, after
print("PASS one-line fit: a word measured before its font is loaded is measured again, and fits when its button shows")
