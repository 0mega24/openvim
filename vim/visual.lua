-- Visual mode: v selects characters, V lines, Ctrl+V a block. Motions and text objects
-- move the cursor end of the selection; an operator then works on the selection with the
-- same code as normal mode (vim/normal.lua).
local S = require("vim.state")
local edit = require("vim.edit")
local syn = require("vim.syntax")
local normal = require("vim.normal")

local M = {}

function M.start(vmode)
    S.mode = "visual"
    S.vmode = vmode
    S.vx, S.vy = S.cx, S.cy
    S.keys = {}
    S.message = ""
    syn.markBufDirty(1) -- redraw: the highlight changes shape
end

-- gv: selects the last selection again.
function M.reselect()
    local v = S.lastVisual
    if not v or v.vy > #S.buf or v.cy > #S.buf then return false end
    M.start(v.vmode)
    S.vy, S.vx, S.cy, S.cx = v.vy, v.vx, v.cy, v.cx
end

-- The selection: rows r1..r2; for v the columns c1 (on r1) to c2 (on r2), for a block the
-- columns c1..c2 on every row.
function M.range()
    local r1, c1, r2, c2 = S.vy, S.vx, S.cy, S.cx
    if S.vmode == "B" then
        return math.min(r1, r2), math.min(c1, c2), math.max(r1, r2), math.max(c1, c2)
    end
    if r1 > r2 or (r1 == r2 and c1 > c2) then
        r1, c1, r2, c2 = r2, c2, r1, c1
    end
    return r1, c1, r2, c2
end

-- Columns of row that the selection covers, or nil (for the highlight in vim/render.lua).
function M.span(row)
    local r1, c1, r2, c2 = M.range()
    if row < r1 or row > r2 then return nil end
    local len = #S.buf[row]
    if S.vmode == "V" then return 1, math.max(1, len) end
    if S.vmode == "B" then return c1, c2 end
    local s = (row == r1) and c1 or 1
    return s, (row == r2) and c2 or math.max(s, len)
end

local function leave()
    S.lastVisual = { vmode = S.vmode, vy = S.vy, vx = S.vx, cy = S.cy, cx = S.cx }
    S.mode = "normal"
    S.keys = {}
    syn.markBufDirty(1)
end

-- Text typed on the first row of a block (I, A, c) goes to the other rows too when insert
-- ends (vim/insert.lua). Rows shorter than col-1 get nothing, or spaces first when pad is set
-- (A); col nil: each row's end ($A).
local function blockInsert(r1, left, r2, col, pad)
    local rows = {}
    for r = r1 + 1, r2 do
        local len = #S.buf[r]
        if not col or pad or len >= col - 1 then rows[#rows + 1] = r end
    end
    S.blockIns = { row = r1, rows = rows, col = col, len = #S.buf[r1], pad = pad, left = left }
end

-- Block operators work row by row on columns c1..c2.
local function blockOp(op, r1, c1, r2, c2)
    local text = {}
    for r = r1, r2 do
        text[#text + 1] = S.buf[r]:sub(c1, c2)
    end
    edit.setReg(text, false, op == "y")
    if op == "y" then
        S.cy, S.cx = r1, c1
        return
    end
    edit.snapshot()
    for r = r1, r2 do
        local line = S.buf[r]
        S.buf[r] = line:sub(1, c1 - 1) .. line:sub(c2 + 1)
    end
    S.modified = true
    syn.markBufDirty(r1)
    S.cy, S.cx = r1, c1
    if op == "c" then
        blockInsert(r1, c1, r2, c1, false)
        normal.startInsert(1, "c")
    end
end

-- Operator keys in visual mode and what they do: { op, linewise }. X, D, Y, C, S and R
-- work on whole lines; > and < always do.
local OPS = {
    d = { "d" },
    x = { "d" },
    ["<Del>"] = { "d" },
    y = { "y" },
    c = { "c" },
    s = { "c" },
    ["~"] = { "g~" },
    u = { "gu" },
    U = { "gU" },
    [">"] = { ">", true },
    ["<"] = { "<", true },
    X = { "d", true },
    D = { "d", true },
    Y = { "y", true },
    C = { "c", true },
    S = { "c", true },
    R = { "c", true },
}

local function operate(key, n)
    local op, linewise = OPS[key][1], OPS[key][2]
    local r1, c1, r2, c2 = M.range()
    local vmode = S.vmode
    leave()
    if vmode == "B" and not linewise then return blockOp(op, r1, c1, r2, c2) end
    if vmode == "V" or linewise then
        normal.applyOp(op, r1, 1, r2, #S.buf[r2], "line", c1)
        for _ = 2, (op == ">" or op == "<") and n or 1 do
            normal.applyOp(op, r1, 1, r2, #S.buf[r2], "line", c1)
        end
        return
    end
    -- On an empty line the selection is its line break; the text ends at the line's end.
    normal.applyOp(op, r1, c1, r2, math.min(c2, #S.buf[r2]), "incl")
end

local function replaceChars(ch)
    local r1, c1, r2, c2 = M.range()
    local vmode = S.vmode
    leave()
    edit.snapshot()
    for r = r1, r2 do
        local line = S.buf[r]
        local a, b = 1, #line
        if vmode == "B" then
            a, b = c1, math.min(c2, #line)
        elseif vmode == "v" then
            a = (r == r1) and c1 or 1
            b = (r == r2) and math.min(c2, #line) or #line
        end
        if a <= b then S.buf[r] = line:sub(1, a - 1) .. ch:rep(b - a + 1) .. line:sub(b + 1) end
    end
    S.modified = true
    syn.markBufDirty(r1)
    S.cy, S.cx = r1, (vmode == "V") and 1 or c1
end

local function join(spaces)
    local r1, _, r2 = M.range()
    leave()
    S.cy = r1
    normal.key(tostring(math.max(2, r2 - r1 + 1)))
    normal.key(spaces and "J" or "g")
    if not spaces then normal.key("J") end
end

-- . repeats a visual change on as much text from the cursor (Vim's redo_VIsual): as many
-- lines, a block as wide, as many characters within one line, or over lines the same end
-- column. It is kept as the keys that select that text, then the operator keys. Keys typed
-- in insert mode after c are added by vim/input.lua.
local function recordDot(opKeys)
    if S.inDot then return end
    local r1, c1, r2, c2 = M.range()
    local keys = {}
    local function add(count, key)
        if count <= 0 then return end
        for d in tostring(count):gmatch("%d") do
            keys[#keys + 1] = d
        end
        keys[#keys + 1] = key
    end
    if S.vmode == "V" then
        keys[1] = "V"
        add(r2 - r1, "j")
    elseif S.vmode == "B" then
        keys[1] = "<C-v>"
        add(r2 - r1, "j")
        add(c2 - c1, "l")
    elseif r1 == r2 then
        keys[1] = "v"
        add(c2 - c1, "l")
    else
        keys[1] = "v"
        add(r2 - r1, "j")
        keys[#keys + 1] = "0"
        add(c2 - 1, "l")
    end
    for _, k in ipairs(opKeys) do
        keys[#keys + 1] = k
    end
    S.lastChange = { keys = keys, visual = true }
    S.dotKeys = nil
end

-- After a change that started insert mode, the keys typed there belong to it.
local function dotInsert()
    if not S.inDot and S.mode == "insert" then S.dotKeys = S.lastChange.keys end
end

-- Keys collect in S.keys like in normal mode: [count] motion | text object | command.
function M.key(tok)
    if tok == "<Esc>" then return leave() end
    local t = S.keys
    t[#t + 1] = tok
    local n, i = normal.readCount(t, 1)
    local k = t[i]
    if not k then return end
    local hadCount = n ~= nil
    n = n or 1

    if k == "i" or k == "a" then
        if not t[i + 1] then return end
        S.keys = {}
        local r1, c1, r2, c2, kind = normal.textObject(k .. t[i + 1], n)
        if r1 then
            S.vy, S.vx, S.cy, S.cx = r1, c1, r2, math.max(1, c2)
            if kind == "line" and S.vmode == "v" then S.vmode = "V" end
        end
        return
    end
    if k == "r" then
        if not t[i + 1] then return end
        S.keys = {}
        if #t[i + 1] == 1 then
            recordDot({ "r", t[i + 1] })
            replaceChars(t[i + 1])
        end
        return
    end
    if k == "g" then
        local k2 = t[i + 1]
        if not k2 then return end
        if k2 == "J" then
            S.keys = {}
            recordDot({ "g", "J" })
            return join(false)
        end
        if k2 == "v" then
            S.keys = {}
            local v = S.lastVisual
            if v then
                local cur = { vmode = S.vmode, vy = S.vy, vx = S.vx, cy = S.cy, cx = S.cx }
                S.vmode, S.vy, S.vx, S.cy, S.cx = v.vmode, v.vy, v.vx, v.cy, v.cx
                S.lastVisual = cur
            end
            return
        end
    end

    local st, mot = normal.readMotion(t, i)
    if st == "more" then return end
    S.keys = {}
    if st == "ok" then
        local sy, sx = S.cy, S.cx
        if not normal.motion(mot, n, hadCount) then
            S.cy, S.cx = sy, sx
        end
        return
    end

    if S.vmode == "B" and (k == "I" or k == "A") then
        recordDot({ k })
        local r1, c1, r2, c2 = M.range()
        local atEnd = k == "A" and S.want == math.huge
        leave()
        local col = (k == "I") and c1 or (not atEnd and c2 + 1) or nil
        S.cy, S.cx = r1, c1 -- the change starts here (the cursor undo goes back to)
        edit.snapshot()
        local line = S.buf[r1]
        if col and #line < col - 1 then S.buf[r1] = line .. string.rep(" ", col - 1 - #line) end
        S.cx = col or #S.buf[r1] + 1
        blockInsert(r1, c1, r2, col, k == "A")
        normal.startInsert(1, k)
        return dotInsert()
    end
    if OPS[k] then
        if OPS[k][1] ~= "y" then recordDot({ k }) end
        operate(k, n)
        return dotInsert()
    end
    if k == "J" then
        recordDot({ "J" })
        return join(true)
    end
    if k == "o" or k == "O" then
        S.vx, S.vy, S.cx, S.cy = S.cx, S.cy, S.vx, S.vy
    elseif k == "v" or k == "V" or k == "<C-v>" then
        local vmode = (k == "<C-v>") and "B" or k
        if vmode == S.vmode then return leave() end
        S.vmode = vmode
        syn.markBufDirty(1)
    elseif k == ":" then
        local r1, _, r2 = M.range()
        leave()
        edit.syncMarks()
        S.marks["<"], S.marks[">"] = { r1, 1 }, { r2, 1 }
        S.mode = "command"
        S.cmdline = "'<,'>"
    end
end

return M
