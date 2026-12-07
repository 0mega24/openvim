-- Colour schemes (:colorscheme). UI holds the colours of the editor's own parts; syntax.SYN
-- holds those of the text. apply() changes both tables in place, so modules keep a reference
-- to them and read the fields when they draw.
local syn = require("vim.syntax")

local M = {}

-- The default UI colours; :colorscheme {name} loads vim/colors/{name}.lua (a table
-- { syn = {...}, ui = {...} }) only when asked for, to keep memory free on small machines.
M.UI = {
    bg = 0x000000,
    text = 0xffffff,
    cursorLineBg = 0x1a1a2e,
    tilde = 0x3a3a6a,
    gutter = 0x4a4a6a,
    gutterCur = 0xffffff,
    foundFg = 0x000000,
    foundBg = 0xccaa00,
    ccFg = 0x888888,
    ccBg = 0x1a0020,
    ccFgCur = 0xdddddd,
    ccBgCur = 0x2d1030,
    selFg = 0xddddff,
    selBg = 0x3333aa,
    cursorFg = 0x000000,
    cursorBg = 0x7777bb,
    statusFg = 0x000000,
    statusBg = 0xcccccc,
    errFg = 0xffffff,
    errBg = 0xaa0000,
    cmdFg = 0xffffff,
    cmdBg = 0x000000,
}

local function copy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end
    return out
end

M.name = "default"

local default -- copies of the start colours, made on the first change

function M.apply(name)
    if not default then default = { syn = copy(syn.SYN), ui = copy(M.UI) } end
    local ok, s = true, default
    if name ~= "default" then
        ok, s = pcall(require, "vim.colors." .. name)
    end
    if not ok or type(s) ~= "table" then
        error(("E185: Cannot find color scheme '%s'"):format(name), 0)
    end
    package.loaded["vim.colors." .. name] = nil -- only the copy in UI and SYN stays
    for k, v in pairs(s.syn) do
        syn.SYN[k] = v
    end
    for k, v in pairs(s.ui) do
        M.UI[k] = v
    end
    M.name = name
end

return M
