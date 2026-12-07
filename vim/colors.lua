-- Colour schemes (:colorscheme). UI holds the colours of the editor's own parts; syntax.SYN
-- holds those of the text. apply() changes both tables in place, so modules keep a reference
-- to them and read the fields when they draw.
local syn = require("vim.syntax")

local M = {}

M.UI = {}

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

M.SCHEMES = {
    default = {
        syn = copy(syn.SYN),
        ui = {
            bg = 0x000000, text = 0xffffff, cursorLineBg = 0x1a1a2e, tilde = 0x3a3a6a,
            gutter = 0x4a4a6a, gutterCur = 0xffffff,
            foundFg = 0x000000, foundBg = 0xccaa00,
            ccFg = 0x888888, ccBg = 0x1a0020, ccFgCur = 0xdddddd, ccBgCur = 0x2d1030,
            selFg = 0xddddff, selBg = 0x3333aa, cursorFg = 0x000000, cursorBg = 0x7777bb,
            statusFg = 0x000000, statusBg = 0xcccccc, errFg = 0xffffff, errBg = 0xaa0000,
            cmdFg = 0xffffff, cmdBg = 0x000000,
        },
    },
    -- Only colours of the tier 2 GPU's 16-colour palette: other colours map to the nearest
    -- one there, and the dark tints of the default scheme all become black.
    tier2 = {
        syn = {
            normal = 0xcccccc, keyword = 0x6699ff, string = 0xffcc33, comment = 0x33cc33,
            number = 0xff6699, func = 0xffff33, builtin = 0xcc66cc, ocapi = 0x6699ff,
        },
        ui = {
            bg = 0x000000, text = 0xffffff, cursorLineBg = 0x333333, tilde = 0x333399,
            gutter = 0x336699, gutterCur = 0xffffff,
            foundFg = 0x000000, foundBg = 0xffcc33,
            ccFg = 0xcccccc, ccBg = 0x333333, ccFgCur = 0xffffff, ccBgCur = 0x333399,
            selFg = 0xffffff, selBg = 0x333399, cursorFg = 0x000000, cursorBg = 0xcccccc,
            statusFg = 0x000000, statusBg = 0xcccccc, errFg = 0xffffff, errBg = 0xff3333,
            cmdFg = 0xffffff, cmdBg = 0x000000,
        },
    },
}

M.name = "default"

function M.apply(name)
    local s = M.SCHEMES[name]
    if not s then error(("E185: Cannot find color scheme '%s'"):format(name), 0) end
    for k, v in pairs(s.syn) do syn.SYN[k] = v end
    for k, v in pairs(s.ui) do M.UI[k] = v end
    M.name = name
end

M.apply("default")

return M
