-- A read-only page over the whole screen: key help, mapping and setting lists, Markdown
-- preview and outline, the pastebin preview. The buffer does not change while it is open.
--
-- M.open{ title, lines, sel, onEnter, onKey } shows it; S.mode is "view" until it closes.
-- A line is a string or a list of runs { text, fg, bg } (bg optional). With sel set, one line
-- is selected and <CR> calls onEnter(index); onKey(tok) may take other keys (true: handled).
local S = require("vim.state")

local M = {}

local SYN = require("vim.syntax").SYN
local UI = require("vim.colors").UI

function M.open(v)
    v.top = 1
    S.view = v
    S.viewFrom = S.mode
    S.mode = "view"
    S.keys = {}
end

function M.close()
    S.view = nil
    S.mode = "normal"
    S.prevScrollY = -1 -- the buffer comes back: draw it from scratch
end

local function height() return S.H - 1 end

-- Keeps the selected line on the page.
local function follow(v)
    if not v.sel then return end
    local h = height()
    if v.sel < v.top then v.top = v.sel end
    if v.sel > v.top + h - 1 then v.top = v.sel - h + 1 end
end

local function move(v, n)
    if v.sel then
        v.sel = math.max(1, math.min(#v.lines, v.sel + n))
        follow(v)
    else
        v.top = math.max(1, math.min(math.max(1, #v.lines - height() + 1), v.top + n))
    end
end

function M.key(tok)
    local v = S.view
    if v.onKey and v.onKey(tok) then return end
    local h = height()
    if tok == "q" or tok == "<Esc>" then
        M.close()
    elseif tok == "j" or tok == "<Down>" then
        move(v, 1)
    elseif tok == "k" or tok == "<Up>" then
        move(v, -1)
    elseif tok == "<C-d>" then
        move(v, math.floor(h / 2))
    elseif tok == "<C-u>" then
        move(v, -math.floor(h / 2))
    elseif tok == " " or tok == "<PageDown>" or tok == "<C-f>" then
        move(v, h)
    elseif tok == "<PageUp>" or tok == "<C-b>" then
        move(v, -h)
    elseif tok == "g" then
        move(v, -#v.lines)
    elseif tok == "G" then
        move(v, #v.lines)
    elseif tok == "<CR>" and v.onEnter and v.sel then
        local sel = v.sel
        M.close()
        v.onEnter(sel)
    end
end

-- Draws the page (every frame while it is open: views are short and keys there are rare).
function M.draw(gpu)
    local v, W, h = S.view, S.W, height()
    gpu.setBackground(UI.bg)
    gpu.fill(1, 1, W, h, " ")
    for row = 1, h do
        local i = v.top + row - 1
        local line = v.lines[i]
        if not line then break end
        local bg = (i == v.sel) and UI.cursorLineBg or UI.bg
        if bg ~= UI.bg then
            gpu.setBackground(bg)
            gpu.fill(1, row, W, 1, " ")
        end
        local x = 1
        if type(line) == "string" then line = { { line } } end
        for _, run in ipairs(line) do
            gpu.setForeground(run[2] or SYN.normal)
            gpu.setBackground(run[3] or bg)
            gpu.set(x, row, run[1])
            x = x + #run[1]
        end
    end
    local hint = v.sel and "j/k move  Enter pick  q close" or "j/k scroll  q close"
    local where = #v.lines > h
            and ("  %d-%d/%d"):format(v.top, math.min(#v.lines, v.top + h - 1), #v.lines)
        or ""
    gpu.setForeground(UI.statusFg)
    gpu.setBackground(UI.statusBg)
    gpu.fill(1, S.H, W, 1, " ")
    gpu.set(1, S.H, " " .. (v.title or "") .. where)
    gpu.set(math.max(1, W - #hint), S.H, hint)
end

return M
