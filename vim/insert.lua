-- Insert mode (and replace mode, R). The whole insert is one undo step: the command that
-- started it took the snapshot.
local S    = require("vim.state")
local edit = require("vim.edit")
local syn  = require("vim.syntax")
local cfg  = require("vim.config")

local M = {}

local function deleteWordBack()
    if S.cx > 1 then
        local line = S.buf[S.cy]
        local i = S.cx - 1
        while i >= 1 and line:sub(i, i):match("%s") do i = i - 1 end
        while i >= 1 and not line:sub(i, i):match("%s") do i = i - 1 end
        S.buf[S.cy] = line:sub(1, i) .. line:sub(S.cx)
        S.cx = i + 1
        S.modified = true
        syn.markBufDirty(S.cy, false)
    elseif S.cy > 1 then
        local len = #S.buf[S.cy - 1]
        edit.joinLines(S.cy - 1)
        S.cy, S.cx = S.cy - 1, len + 1
    end
end

local function backspace()
    if S.cx > 1 then
        S.cx = S.cx - 1
        -- Replace mode only moves back (Vim would restore the replaced character).
        if not S.replace then edit.deleteCharAt(S.cy, S.cx) end
    elseif S.cy > 1 and not S.replace then
        local len = #S.buf[S.cy - 1]
        edit.joinLines(S.cy - 1)
        S.cy, S.cx = S.cy - 1, len + 1
    end
end

local function newline()
    local indent = S.buf[S.cy]:match("^(%s*)") -- autoindent
    edit.breakLine()
    if #indent > 0 then
        S.buf[S.cy] = indent .. S.buf[S.cy]
        S.cx = #indent + 1
        syn.markBufDirty(S.cy, false)
    end
end

local function typeChar(ch)
    local line = S.buf[S.cy]
    if S.replace and S.cx <= #line then
        S.buf[S.cy] = line:sub(1, S.cx - 1) .. ch .. line:sub(S.cx + 1)
        S.cx = S.cx + 1
        S.modified = true
        syn.markBufDirty(S.cy, false)
    else
        edit.insertChar(ch)
    end
end

local KEYS = {
    ["<C-w>"] = deleteWordBack,
    ["<C-u>"] = function()
        if S.cx > 1 then
            S.buf[S.cy] = S.buf[S.cy]:sub(S.cx)
            S.cx = 1
            S.modified = true
            syn.markBufDirty(S.cy, false)
        end
    end,
    ["<BS>"] = backspace,
    ["<CR>"] = newline,
    ["<Del>"] = function()
        if S.cx <= #S.buf[S.cy] then edit.deleteCharAt(S.cy, S.cx)
        elseif S.cy < #S.buf then edit.joinLines(S.cy) end
    end,
    ["<Left>"] = function() S.cx = math.max(1, S.cx - 1) end,
    ["<Right>"] = function() S.cx = math.min(#S.buf[S.cy] + 1, S.cx + 1) end,
    ["<Up>"] = function() S.cy = math.max(1, S.cy - 1); edit.clampCursor() end,
    ["<Down>"] = function() S.cy = math.min(#S.buf, S.cy + 1); edit.clampCursor() end,
    ["<Home>"] = function() S.cx = 1 end,
    ["<End>"] = function() S.cx = #S.buf[S.cy] + 1 end,
    ["<Tab>"] = function() for _ = 1, cfg.cfg.tabWidth do typeChar(" ") end end,
}

-- Esc: a count types the text again ("3ia<Esc>"), on new lines for o and O; then back to
-- normal mode with the cursor on the last typed character.
local function leave()
    local n, keys = S.insCount, S.insKeys
    S.insCount, S.insKeys = 1, {}
    for _ = 2, n do
        if S.insKind == "o" then edit.openLine(true)
        elseif S.insKind == "O" then edit.openLine(false) end
        for _, tok in ipairs(keys) do M.key(tok) end
    end
    S.mode = "normal"
    S.replace = false
    S.cx = math.max(1, S.cx - 1)
    edit.clampCursor()
end

function M.key(tok)
    if tok == "<Esc>" then return leave() end
    local keys = S.insKeys
    keys[#keys + 1] = tok
    local f = KEYS[tok]
    if f then
        f()
    elseif #tok == 1 or tok:byte(1) > 127 then -- a character (unicode ones are longer)
        typeChar(tok)
    end
end

return M
