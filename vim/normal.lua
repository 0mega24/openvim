-- Normal mode. Keys collect in S.keys until they form a command:
--   ["x] [count] command [count] [motion | text object]
-- An operator (d y c < > g~ gu gU) works on the text that a motion or a text object
-- covers, with Vim's rules for exclusive, inclusive and linewise motions. Visual mode
-- uses the same motions, text objects and operators (M.motion, M.textObject, M.applyOp).
local S = require("vim.state")
local edit = require("vim.edit")
local syn = require("vim.syntax")
local motion = require("vim.motion")
local cfg = require("vim.config")

local M = {}

local function isBlank(row) return S.buf[row]:match("^%s*$") ~= nil end

-- Moves to row and keeps the wanted column (Vim's curswant, with 'nostartofline').
local function vertical(row)
    if not S.want then S.want = S.cx end
    S.cy = row
    S.cx = math.max(1, math.min(S.want, #S.buf[row]))
end

-- Word classes for ge, cw and the word objects: 0 blank, 1 punctuation, 2 word character.
-- With big (WORD), every non-blank is class 1.
local function class(ch, big)
    if ch == "" or ch:match("%s") then return 0 end
    if big then return 1 end
    return ch:match("[%w_]") and 2 or 1
end

-- ge / gE: to the end of the previous word, across lines; an empty line is a word.
local function wordEndBack(n, big)
    local r, c = S.cy, S.cx
    for _ = 1, n do
        local cls = class(S.buf[r]:sub(c, c), big)
        local function back()
            if c > 1 then
                c = c - 1
                return true
            end
            if r == 1 then return false end
            r = r - 1
            c = math.max(1, #S.buf[r])
            return true
        end
        if not back() then return nil end
        while cls ~= 0 and class(S.buf[r]:sub(c, c), big) == cls do
            if not back() then break end
        end
        while class(S.buf[r]:sub(c, c), big) == 0 and #S.buf[r] > 0 do
            if not back() then break end
        end
    end
    S.cy, S.cx = r, c
    return "incl"
end

-- w / W. With an operator, a last word that ends its line ends the text there
-- (Vim: "dw" on the last word of a line does not join the next line).
local function wordForward(step, n, op)
    local sy, sx = S.cy, S.cx
    for i = 1, n do
        local ry, rx = S.cy, S.cx
        step()
        if S.cy == ry and S.cx == rx then break end
        if op and i == n and S.cy > ry then
            S.cy, S.cx = ry, #S.buf[ry] + 1
        end
    end
    if S.cy == sy and S.cx == sx then return nil end
    return "excl"
end

-- Runs a cursor motion n times; fails if it does not move.
local function repeated(step, n, kind)
    local sy, sx = S.cy, S.cx
    for _ = 1, n do
        step()
    end
    if S.cy == sy and S.cx == sx then return nil end
    return kind
end

local function findChar(n, ftype, ch)
    local sx = S.cx
    for _ = 1, n do
        if not motion.findChar(ftype, ch) then
            S.cx = sx
            return nil
        end
    end
    return (ftype == "f" or ftype == "t") and "incl" or "excl"
end

local REVERSE_FT = { f = "F", t = "T", F = "f", T = "t" }

-- Rows shown on screen now.
local function screenRows()
    local top = S.scrollY + 1
    return top, math.min(#S.buf, S.scrollY + S.textH)
end

-- Paragraph motions: } to the next blank line after text, { to the one before.
local function paragraph(n, dir)
    local r = S.cy
    local last = dir > 0 and #S.buf or 1
    for _ = 1, n do
        while r ~= last and isBlank(r) do
            r = r + dir
        end
        while r ~= last and not isBlank(r) do
            r = r + dir
        end
    end
    if r == S.cy then return nil end
    S.cy = r
    -- At the end of the buffer the motion stops after the last character.
    S.cx = (isBlank(r) or dir < 0) and 1 or #S.buf[r] + 1
    return "excl"
end

local function lineMotion(row)
    if row < 1 or row > #S.buf then return nil end
    S.cy = row
    S.cx = edit.firstNonBlank(row)
    return "line"
end

-- Motions: key -> function(n, hadCount, arg, op) that moves the cursor and returns the
-- kind ("excl", "incl" or "line"), or nil when the motion fails. op is the pending
-- operator, if any. A motion that fails leaves the cursor where the caller restores it.
local MOTIONS = {}

MOTIONS.h = function(n, _, _, op)
    -- With an operator, h at column 1 is an empty range, not a failure: Vim still runs the
    -- operator, so "X" there starts a new undo step and clears redo.
    if S.cx <= 1 then return op and "excl" or nil end
    S.cx = math.max(1, S.cx - n)
    return "excl"
end
MOTIONS["<Left>"] = MOTIONS.h

MOTIONS.l = function(n, _, _, op)
    -- An operator can reach past the last character: "dl" on it deletes it.
    local max = op and #S.buf[S.cy] + 1 or #S.buf[S.cy]
    if S.cx >= max then return nil end
    S.cx = math.min(S.cx + n, max)
    return "excl"
end
MOTIONS["<Right>"] = MOTIONS.l
MOTIONS[" "] = MOTIONS.l

MOTIONS.j = function(n)
    if S.cy >= #S.buf then return nil end
    vertical(math.min(#S.buf, S.cy + n))
    return "line"
end
MOTIONS["<Down>"] = MOTIONS.j

MOTIONS.k = function(n)
    if S.cy <= 1 then return nil end
    vertical(math.max(1, S.cy - n))
    return "line"
end
MOTIONS["<Up>"] = MOTIONS.k

MOTIONS["+"] = function(n)
    if S.cy >= #S.buf then return nil end
    return lineMotion(math.min(#S.buf, S.cy + n))
end
MOTIONS["<CR>"] = MOTIONS["+"]
MOTIONS["-"] = function(n)
    if S.cy <= 1 then return nil end
    return lineMotion(math.max(1, S.cy - n))
end
MOTIONS["_"] = function(n) return lineMotion(S.cy + n - 1) end

MOTIONS["0"] = function()
    S.cx = 1
    return "excl"
end
MOTIONS["<Home>"] = MOTIONS["0"]
MOTIONS["^"] = function()
    S.cx = edit.firstNonBlank(S.cy)
    return "excl"
end

MOTIONS["$"] = function(n)
    local row = S.cy + n - 1
    if row > #S.buf then return nil end
    S.cy = row
    S.cx = math.max(1, #S.buf[row])
    return "incl"
end
MOTIONS["<End>"] = MOTIONS["$"]

MOTIONS.w = function(n, _, _, op) return wordForward(motion.wordForward, n, op) end
MOTIONS.W = function(n, _, _, op) return wordForward(motion.WORDForward, n, op) end
MOTIONS.b = function(n) return repeated(motion.wordBack, n, "excl") end
MOTIONS.B = function(n) return repeated(motion.WORDBack, n, "excl") end
MOTIONS.e = function(n) return repeated(motion.wordEnd, n, "incl") end
MOTIONS.E = function(n) return repeated(motion.WORDEnd, n, "incl") end
MOTIONS.ge = function(n) return wordEndBack(n, false) end
MOTIONS.gE = function(n) return wordEndBack(n, true) end

MOTIONS.G = function(n, hadCount)
    vertical(hadCount and math.max(1, math.min(#S.buf, n)) or #S.buf)
    return "line"
end
MOTIONS.gg = function(n, hadCount)
    vertical(hadCount and math.max(1, math.min(#S.buf, n)) or 1)
    return "line"
end

MOTIONS.H = function(n)
    local top, bottom = screenRows()
    local row = math.min(bottom, top + n - 1)
    if top > 1 then row = math.max(row, math.min(bottom, top + cfg.cfg.scrollOff)) end
    vertical(row)
    return "line"
end
MOTIONS.L = function(n)
    local top, bottom = screenRows()
    local row = math.max(top, bottom - n + 1)
    if bottom < #S.buf then row = math.min(row, math.max(top, bottom - cfg.cfg.scrollOff)) end
    vertical(row)
    return "line"
end
MOTIONS.M = function()
    local top, bottom = screenRows()
    vertical(top + math.floor((bottom - top) / 2))
    return "line"
end

MOTIONS["}"] = function(n) return paragraph(n, 1) end
MOTIONS["{"] = function(n) return paragraph(n, -1) end

MOTIONS.f = function(n, _, ch)
    S.lastFt = { ftype = "f", ch = ch }
    return findChar(n, "f", ch)
end
MOTIONS.t = function(n, _, ch)
    S.lastFt = { ftype = "t", ch = ch }
    return findChar(n, "t", ch)
end
MOTIONS.F = function(n, _, ch)
    S.lastFt = { ftype = "F", ch = ch }
    return findChar(n, "F", ch)
end
MOTIONS.T = function(n, _, ch)
    S.lastFt = { ftype = "T", ch = ch }
    return findChar(n, "T", ch)
end
MOTIONS[";"] = function(n)
    if not S.lastFt then return nil end
    return findChar(n, S.lastFt.ftype, S.lastFt.ch)
end
MOTIONS[","] = function(n)
    if not S.lastFt then return nil end
    return findChar(n, REVERSE_FT[S.lastFt.ftype], S.lastFt.ch)
end

MOTIONS["%"] = function()
    local sy, sx = S.cy, S.cx
    -- Not on a bracket: use the first one after the cursor on the line, like Vim.
    local line = S.buf[S.cy]
    local at = line:find("[%(%)%[%]{}]", S.cx)
    if not at then return nil end
    S.cx = at
    motion.matchBracket()
    if S.cx == at and S.cy == sy then
        S.cx = sx
        return nil
    end
    return "incl"
end

local function search(found) return found and "excl" or nil end
MOTIONS.n = function(n)
    local ok = true
    for _ = 1, n do
        ok = ok and motion.searchNext(S.lastSearchDir)
    end
    return search(ok)
end
MOTIONS.N = function(n)
    local ok = true
    for _ = 1, n do
        ok = ok and motion.searchNext(S.lastSearchDir == "/" and "?" or "/")
    end
    return search(ok)
end
MOTIONS["*"] = function() return search(motion.searchWord(true)) end
MOTIONS["#"] = function() return search(motion.searchWord(false)) end

MOTIONS["`"] = function(_, _, name)
    edit.syncMarks()
    local m = S.marks[name]
    if not m or m[1] > #S.buf then return nil end
    S.cy, S.cx = m[1], m[2]
    return "excl"
end
MOTIONS["'"] = function(_, _, name)
    edit.syncMarks()
    local m = S.marks[name]
    if not m then return nil end
    return lineMotion(m[1])
end

-- Motions that keep the wanted column; every other motion sets it anew.
local VERTICAL = {
    j = true,
    k = true,
    ["<Down>"] = true,
    ["<Up>"] = true,
    G = true,
    gg = true,
    H = true,
    M = true,
    L = true,
}

-- Runs motion m ({ key, arg }) and returns its kind, or nil when it fails.
function M.motion(m, n, hadCount, op)
    local kind = MOTIONS[m.key](n, hadCount, m.arg, op)
    if kind and not VERTICAL[m.key] then
        S.want = (m.key == "$" or m.key == "<End>") and math.huge or nil
    end
    return kind
end

-- -- Text objects ----------------------------------------------------------------
-- Each returns r1, c1, r2, c2 (inclusive) and a kind ("incl" or "line"), or nil.

local function wordObject(around, big, n)
    local line, row = S.buf[S.cy], S.cy
    if #line == 0 then return nil end
    local function cls(i) return class(line:sub(i, i), big) end
    local function runEnd(i)
        local k = cls(i)
        while i < #line and cls(i + 1) == k do
            i = i + 1
        end
        return i
    end
    local s = S.cx
    while s > 1 and cls(s - 1) == cls(S.cx) do
        s = s - 1
    end
    local e = runEnd(S.cx)
    if around then
        if cls(S.cx) == 0 then
            if e < #line then e = runEnd(e + 1) end -- the blanks and the word after them
        elseif e < #line and cls(e + 1) == 0 then
            e = runEnd(e + 1) -- the word and the blanks after it
        else
            while s > 1 and cls(s - 1) == 0 do
                s = s - 1
            end -- else the blanks before it
        end
    end
    for _ = 2, n do
        if e >= #line then break end
        e = runEnd(e + 1)
        if around and e < #line and cls(e + 1) == 0 then e = runEnd(e + 1) end
    end
    return row, s, row, e, "incl"
end

local function quoteObject(around, q)
    local line, row = S.buf[S.cy], S.cy
    local quotes, i = {}, 1
    while true do
        local p = line:find(q, i, true)
        if not p then break end
        if p == 1 or line:sub(p - 1, p - 1) ~= "\\" then quotes[#quotes + 1] = p end
        i = p + 1
    end
    for k = 1, #quotes - 1, 2 do
        local a, b = quotes[k], quotes[k + 1]
        if S.cx <= b then
            if not around then return row, a + 1, row, b - 1, "incl" end
            local s, e = a, b
            if line:sub(e + 1, e + 1):match("^%s") then
                while line:sub(e + 1, e + 1):match("^%s") do
                    e = e + 1
                end
            else
                while s > 1 and line:sub(s - 1, s - 1):match("%s") do
                    s = s - 1
                end
            end
            return row, s, row, e, "incl"
        end
    end
    return nil
end

-- The n-th bracket pair around the cursor (a cursor on a bracket counts as inside).
local function bracketObject(around, open, close, n)
    local r, c = S.cy, S.cx
    if S.buf[r]:sub(c, c) == close then c = c - 1 end
    local depth, found = 0, 0
    local orow, ocol
    while r >= 1 and not orow do
        local line = S.buf[r]
        c = math.min(c, #line)
        while c >= 1 do
            local ch = line:sub(c, c)
            if ch == close then
                depth = depth + 1
            elseif ch == open then
                if depth == 0 then
                    found = found + 1
                    if found == n then
                        orow, ocol = r, c
                        break
                    end
                else
                    depth = depth - 1
                end
            end
            c = c - 1
        end
        r = r - 1
        if r >= 1 then c = #S.buf[r] end
    end
    if not orow then return nil end
    -- the matching close bracket
    r, c, depth = orow, ocol + 1, 0
    local crow, ccol
    while r <= #S.buf and not crow do
        local line = S.buf[r]
        while c <= #line do
            local ch = line:sub(c, c)
            if ch == open then
                depth = depth + 1
            elseif ch == close then
                if depth == 0 then
                    crow, ccol = r, c
                    break
                end
                depth = depth - 1
            end
            c = c + 1
        end
        r, c = r + 1, 1
    end
    if not crow then return nil end
    if around then return orow, ocol, crow, ccol, "incl" end
    local r1, c1, r2, c2 = orow, ocol + 1, crow, ccol - 1
    -- An inner block that starts at a line end and ends before a line of only the close
    -- bracket covers whole lines (Vim: "di{" on a block keeps the braces' lines).
    if c1 > #S.buf[r1] and r1 < r2 then
        r1, c1 = r1 + 1, 1
    end
    if r2 > r1 and S.buf[r2]:sub(1, c2):match("^%s*$") then
        r2 = r2 - 1
        c2 = #S.buf[r2]
        if c1 == 1 then return r1, 1, r2, c2, "line" end
    end
    return r1, c1, r2, c2, "incl"
end

local function paragraphObject(around)
    local blank = isBlank(S.cy)
    local r1, r2 = S.cy, S.cy
    while r1 > 1 and isBlank(r1 - 1) == blank do
        r1 = r1 - 1
    end
    while r2 < #S.buf and isBlank(r2 + 1) == blank do
        r2 = r2 + 1
    end
    if around then
        if r2 < #S.buf then
            local other = isBlank(r2 + 1)
            r2 = r2 + 1
            while r2 < #S.buf and isBlank(r2 + 1) == other do
                r2 = r2 + 1
            end
        elseif not blank then
            while r1 > 1 and isBlank(r1 - 1) do
                r1 = r1 - 1
            end
        end
    end
    return r1, 1, r2, #S.buf[r2], "line"
end

local BRACKETS = {
    ["("] = { "(", ")" },
    [")"] = { "(", ")" },
    b = { "(", ")" },
    ["{"] = { "{", "}" },
    ["}"] = { "{", "}" },
    B = { "{", "}" },
    ["["] = { "[", "]" },
    ["]"] = { "[", "]" },
    ["<"] = { "<", ">" },
    [">"] = { "<", ">" },
}

-- obj is "i" or "a" and the object key: "iw", "a(", "i\"", ...
function M.textObject(obj, n)
    local around, key = obj:sub(1, 1) == "a", obj:sub(2)
    if key == "w" or key == "W" then return wordObject(around, key == "W", n) end
    if key == '"' or key == "'" or key == "`" then return quoteObject(around, key) end
    if key == "p" then return paragraphObject(around) end
    local pair = BRACKETS[key]
    if pair then return bracketObject(around, pair[1], pair[2], n) end
    return nil
end

-- -- Operators -------------------------------------------------------------------

local function rows(r1, r2)
    local t = {}
    for r = r1, r2 do
        t[#t + 1] = S.buf[r]
    end
    return t
end

local function shiftRows(r1, r2, dir)
    local sw = cfg.cfg.tabWidth
    for r = r1, r2 do
        local line = S.buf[r]
        if dir > 0 then
            if line ~= "" then S.buf[r] = string.rep(" ", sw) .. line end
        else
            S.buf[r] = line:sub(math.min(sw, #line:match("^ *")) + 1)
        end
    end
end

local function changeCase(text, op)
    if op == "gu" then return text:lower() end
    if op == "gU" then return text:upper() end
    return (
        text:gsub("%a", function(ch)
            local lo = ch:lower()
            return ch == lo and ch:upper() or lo
        end)
    )
end

local function caseRange(r1, c1, r2, c2, op)
    for r = r1, r2 do
        local line = S.buf[r]
        local a = (r == r1) and c1 or 1
        local b = (r == r2) and c2 or #line
        S.buf[r] = line:sub(1, a - 1) .. changeCase(line:sub(a, b), op) .. line:sub(b + 1)
    end
end

function M.startInsert(n, kind)
    S.mode = "insert"
    S.insCount, S.insKind, S.insKeys = n, kind, {}
    S.replace = kind == "R"
    S.message = ""
end

-- Runs operator op on rows r1..r2 (kind "line") or on the text (r1,c1)..(r2,c2), both
-- inclusive (kind "incl"; c2 < c1 on one row is an empty text). col is the column that
-- linewise d, < and > keep (Vim with 'nostartofline').
function M.applyOp(op, r1, c1, r2, c2, kind, col)
    local linewise = kind == "line"
    if op == "y" then
        if linewise then
            edit.setReg(rows(r1, r2), true, true)
            S.cy = r1
        else
            edit.setReg(edit.getText(r1, c1, r2, c2), false, true)
            S.cy, S.cx = r1, c1
        end
        return
    end
    edit.snapshot()
    S.modified = true
    if op == ">" or op == "<" then
        shiftRows(r1, r2, op == ">" and 1 or -1)
        S.cy, S.cx = r1, col or edit.firstNonBlank(r1)
    elseif op == "g~" or op == "gu" or op == "gU" then
        if linewise then
            c1, c2 = 1, #S.buf[r2]
        end
        caseRange(r1, c1, r2, c2, op)
        S.cy, S.cx = r1, linewise and (col or 1) or c1
    elseif linewise then
        edit.setReg(rows(r1, r2), true)
        if op == "c" then
            local indent = S.buf[r1]:match("^%s*")
            for _ = r1 + 1, r2 do
                table.remove(S.buf, r1 + 1)
            end
            S.buf[r1] = indent
            S.cy, S.cx = r1, #indent + 1
        else
            for _ = r1, r2 do
                table.remove(S.buf, r1)
            end
            if #S.buf == 0 then S.buf[1] = "" end
            S.cy = math.min(r1, #S.buf)
            S.cx = col or edit.firstNonBlank(S.cy)
        end
    else
        if not (r1 == r2 and c2 < c1) then
            edit.setReg(edit.getText(r1, c1, r2, c2), false)
            edit.deleteCharRange(r1, c1, r2, c2 + 1)
        end
        S.cy, S.cx = r1, c1
    end
    if op == "c" then M.startInsert(1, "c") end
    syn.markBufDirty(r1)
end

-- Orders a motion's start and end and applies Vim's exclusive rules: the end is not
-- included, and an end in column 1 of a later line moves to the end of the line before
-- it; if the start is then at or before the first non-blank, the motion is linewise.
local function motionRange(sy, sx, ey, ex, kind)
    local r1, c1, r2, c2 = sy, sx, ey, ex
    if r1 > r2 or (r1 == r2 and c1 > c2) then
        r1, c1, r2, c2 = r2, c2, r1, c1
    end
    if kind == "excl" then
        if c2 == 1 and r2 > r1 then
            r2 = r2 - 1
            c2 = #S.buf[r2]
            local firstText = S.buf[r1]:find("%S") or #S.buf[r1] + 1
            kind = (c1 <= firstText) and "line" or "incl"
        else
            c2 = c2 - 1
            kind = "incl"
        end
    end
    return r1, c1, r2, c2, kind
end

-- cw and cW change to the end of the word, like ce, but a one-character word stays.
local function changeWordEnd(n, big)
    local line = S.buf[S.cy]
    local k = class(line:sub(S.cx, S.cx), big)
    while S.cx < #line and class(line:sub(S.cx + 1, S.cx + 1), big) == k do
        S.cx = S.cx + 1
    end
    for _ = 2, n do
        if big then
            motion.WORDEnd()
        else
            motion.wordEnd()
        end
    end
    return "incl"
end

-- Runs an operator command; returns false when its motion or text object fails.
-- Deletes with these motions go to register "1 even within one line (Vim, for Vi).
local REG_ONE = {
    ["%"] = true,
    ["("] = true,
    [")"] = true,
    ["`"] = true,
    ["/"] = true,
    ["?"] = true,
    n = true,
    N = true,
    ["{"] = true,
    ["}"] = true,
}

local function runOp(cmd, n, hadCount)
    local op = cmd.op
    local sy, sx = S.cy, S.cx
    local col = math.min(S.want or sx, sx)
    local r1, c1, r2, c2, kind
    if cmd.double then
        r1, c1, r2, c2, kind = S.cy, 1, math.min(#S.buf, S.cy + n - 1), 0, "line"
    elseif cmd.obj then
        r1, c1, r2, c2, kind = M.textObject(cmd.obj, n)
        if not r1 then return false end
    else
        local key = cmd.motion.key
        if op == "c" and (key == "w" or key == "W") and S.buf[S.cy]:sub(S.cx, S.cx):match("%S") then
            kind = changeWordEnd(n, key == "W")
        else
            kind = M.motion(cmd.motion, n, hadCount, op)
        end
        if not kind then
            S.cy, S.cx = sy, sx
            return false
        end
        r1, c1, r2, c2, kind = motionRange(sy, sx, S.cy, S.cx, kind)
        S.regOne = REG_ONE[key] or false
    end
    S.cy, S.cx = sy, sx
    M.applyOp(op, r1, c1, r2, c2, kind, col)
    S.regOne = false -- > and < store no text
    return true
end

-- An operator with a / or ? motion waits for the search to be typed (d/foo<CR>).
function M.searchDone(found)
    local p = S.searchOp
    S.searchOp = nil
    if not p then return end
    S.reg = p.reg
    if not found then
        S.cy, S.cx = p.sy, p.sx
        return
    end
    local r1, c1, r2, c2, kind = motionRange(p.sy, p.sx, S.cy, S.cx, "excl")
    S.cy, S.cx = p.sy, p.sx
    S.regOne = true
    M.applyOp(p.op, r1, c1, r2, c2, kind, p.sx)
    S.regOne = false
    -- For ".": the operator keys, then the pattern as typed and <CR>.
    if p.op ~= "y" and not S.inDot then
        local keys = p.keys
        for ch in S.lastSearch:gmatch(".") do
            keys[#keys + 1] = ch
        end
        keys[#keys + 1] = "<CR>"
        S.lastChange = { count = p.count, reg = p.reg, keys = keys }
        if S.mode == "insert" then S.dotKeys = keys end
    end
end

-- -- Other commands -------------------------------------------------------------
-- key -> function(n, hadCount, arg); returning false means the command failed.

local CMDS = {}

local function opCmd(op, key, double)
    return function(n, hadCount)
        return runOp({ op = op, motion = { key = key }, double = double }, n, hadCount)
    end
end
CMDS.x = opCmd("d", "l")
CMDS["<Del>"] = CMDS.x
CMDS.X = opCmd("d", "h")
CMDS.D = opCmd("d", "$")
CMDS.C = opCmd("c", "$")
CMDS.s = opCmd("c", "l")
CMDS.S = opCmd("c", nil, true)
CMDS.Y = opCmd("y", nil, true)

CMDS.i = function(n)
    edit.snapshot()
    M.startInsert(n, "i")
end
CMDS.a = function(n)
    edit.snapshot()
    if #S.buf[S.cy] > 0 then S.cx = S.cx + 1 end
    M.startInsert(n, "a")
end
CMDS.A = function(n)
    edit.snapshot()
    S.cx = #S.buf[S.cy] + 1
    M.startInsert(n, "A")
end
CMDS.I = function(n)
    edit.snapshot()
    S.cx = S.buf[S.cy]:find("%S") or #S.buf[S.cy] + 1
    M.startInsert(n, "I")
end
CMDS.gI = function(n)
    edit.snapshot()
    S.cx = 1
    M.startInsert(n, "I")
end
CMDS.o = function(n)
    edit.snapshot()
    edit.openLine(true)
    M.startInsert(n, "o")
end
CMDS.O = function(n)
    edit.snapshot()
    edit.openLine(false)
    M.startInsert(n, "O")
end
CMDS.R = function(n)
    edit.snapshot()
    M.startInsert(n, "R")
end

CMDS.p = function(n) return edit.put(true, n) end
CMDS.P = function(n) return edit.put(false, n) end

-- J joins n lines (at least two). With spaces (J) it drops the next line's indent and puts
-- one space between, except after a blank or before ")". gJ joins as is.
function M.join(n, spaces)
    local joins = math.max(1, n - 1)
    if S.cy >= #S.buf then return false end
    edit.snapshot()
    for _ = 1, joins do
        if S.cy >= #S.buf then break end
        local cur, nextLine = S.buf[S.cy], S.buf[S.cy + 1]
        local col
        if spaces then
            nextLine = nextLine:match("^%s*(.*)$")
            if cur == "" or cur:match("%s$") or nextLine == "" or nextLine:sub(1, 1) == ")" then
                col = #cur + 1
            else
                cur = cur .. " "
                col = #cur
            end
        else
            col = #cur + 1
        end
        S.buf[S.cy] = cur .. nextLine
        table.remove(S.buf, S.cy + 1)
        S.cx = math.min(col, math.max(1, #S.buf[S.cy]))
    end
    S.modified = true
    syn.markBufDirty(S.cy)
end
CMDS.J = function(n) return M.join(n, true) end
CMDS.gJ = function(n) return M.join(n, false) end

CMDS.r = function(n, _, ch)
    local line = S.buf[S.cy]
    if #ch ~= 1 or S.cx + n - 1 > #line then return false end
    edit.snapshot()
    S.buf[S.cy] = line:sub(1, S.cx - 1) .. ch:rep(n) .. line:sub(S.cx + n)
    S.cx = S.cx + n - 1
    S.modified = true
    syn.markBufDirty(S.cy, false)
end

CMDS["~"] = function(n)
    local line = S.buf[S.cy]
    if #line == 0 then return false end
    edit.snapshot()
    local e = math.min(#line, S.cx + n - 1)
    caseRange(S.cy, S.cx, S.cy, e, "g~")
    S.cx = math.min(e + 1, #line)
    S.modified = true
    syn.markBufDirty(S.cy, false)
end

-- Ctrl+A / Ctrl+X: adds n to the number at or after the cursor.
local function addNumber(delta)
    local line = S.buf[S.cy]
    local s = S.cx
    if line:sub(s, s):match("%d") then
        while s > 1 and line:sub(s - 1, s - 1):match("%d") do
            s = s - 1
        end
    else
        s = line:find("%d", s)
        if not s then return false end
    end
    local e = s
    while line:sub(e + 1, e + 1):match("%d") do
        e = e + 1
    end
    if s > 1 and line:sub(s - 1, s - 1) == "-" then s = s - 1 end
    edit.snapshot()
    local text = tostring(tonumber(line:sub(s, e)) + delta)
    S.buf[S.cy] = line:sub(1, s - 1) .. text .. line:sub(e + 1)
    S.cx = s + #text - 1
    S.modified = true
    syn.markBufDirty(S.cy, false)
end
CMDS["<C-a>"] = function(n) return addNumber(n) end
CMDS["<C-x>"] = function(n) return addNumber(-n) end

CMDS.u = function(n)
    for _ = 1, n do
        edit.undo()
    end
end
-- U undoes the latest changes on the last changed line. It is a change itself, so a second
-- U undoes the first.
CMDS.U = function()
    local u = S.uLine
    if not u or u.row > #S.buf then return false end
    edit.snapshot()
    S.buf[u.row], u.text = u.text, S.buf[u.row]
    S.cy, S.cx = u.row, 1
    S.modified = true
    syn.markBufDirty(u.row, false)
end
CMDS["<C-r>"] = function(n)
    for _ = 1, n do
        edit.redo()
    end
end
CMDS["<C-l>"] = function() S.prevScrollY = -1 end -- the next frame is drawn from scratch

CMDS.m = function(_, _, name)
    if not name:match("^%a$") then return false end
    edit.syncMarks()
    S.marks[name] = { S.cy, S.cx }
end

local function scroll(rowsBy) vertical(math.max(1, math.min(#S.buf, S.cy + rowsBy))) end
CMDS["<C-d>"] = function() scroll(math.floor(S.textH / 2)) end
CMDS["<C-u>"] = function() scroll(-math.floor(S.textH / 2)) end
CMDS["<C-f>"] = function() scroll(S.textH) end
CMDS["<C-b>"] = function() scroll(-S.textH) end
CMDS["<PageDown>"] = CMDS["<C-f>"]
CMDS["<PageUp>"] = CMDS["<C-b>"]

CMDS.z = function(_, _, arg)
    if arg == "z" then
        edit.scrollCenter()
    elseif arg == "t" then
        edit.scrollTop()
    elseif arg == "b" then
        edit.scrollBottom()
    else
        return false
    end
end
CMDS.Z = function(_, _, arg)
    if arg == "Z" then
        if require("vim.fileio").cmdSave() then S.running = false end
    elseif arg == "Q" then
        S.running = false
    else
        return false
    end
end

CMDS.v = function() require("vim.visual").start("v") end
CMDS.V = function() require("vim.visual").start("V") end
CMDS["<C-v>"] = function() require("vim.visual").start("B") end
CMDS.gv = function() return require("vim.visual").reselect() end

CMDS[":"] = function()
    S.mode = "command"
    S.cmdline = ""
    S.message = ""
end
local function startSearch(dir)
    S.mode = "search"
    S.searchDir = dir
    S.cmdline = ""
    S.message = ""
end
CMDS["/"] = function() startSearch("/") end
CMDS["?"] = function() startSearch("?") end

-- Macros: q{a-z} records keys into a register, q stops; @{a-z} plays it, @@ the last one.
-- A macro is register text, so a yanked line can be played too.
CMDS.q = function(_, _, name)
    if S.recording then
        local rec = S.macroRec
        rec[#rec] = nil -- the q that stopped the recording
        local text = table.concat(rec)
        local reg = S.regs[S.recording]
        if S.recordAppend and reg then text = table.concat(reg.lines, "\n") .. text end
        S.regs[S.recording] = { lines = { text }, line = false }
        S.recording = nil
        return
    end
    if not name:match("^%a$") then return false end
    S.recording, S.recordAppend, S.macroRec = name:lower(), name:match("%u") ~= nil, {}
end
CMDS["@"] = function(n, _, name)
    if name == "@" then name = S.lastMacro end
    local reg = name and S.regs[name:lower()]
    if not reg then return false end
    S.lastMacro = name
    local input = require("vim.input")
    local keys = input.parse(table.concat(reg.lines, "\n"))
    for _ = 1, n do
        input.play(keys)
    end
end

-- . repeats the last change; a count replaces the count it had.
CMDS["."] = function(n, hadCount)
    local c = S.lastChange
    if not c or not c.keys then return false end
    local keys = {}
    if c.reg then
        keys[1], keys[2] = '"', c.reg
    end
    if hadCount and not c.visual then c.count = n end -- a visual change repeats its size
    if c.count then
        for d in tostring(c.count):gmatch("%d") do
            keys[#keys + 1] = d
        end
    end
    for _, k in ipairs(c.keys) do
        keys[#keys + 1] = k
    end
    S.inDot = true
    local ok, err = pcall(require("vim.input").play, keys, true) -- keys after mapping
    S.inDot = false
    if not ok then error(err, 0) end
end

-- Commands that change the buffer: the last one is what "." repeats.
local CHANGES = {
    x = true,
    ["<Del>"] = true,
    X = true,
    D = true,
    C = true,
    s = true,
    S = true,
    i = true,
    a = true,
    A = true,
    I = true,
    gI = true,
    o = true,
    O = true,
    R = true,
    p = true,
    P = true,
    J = true,
    gJ = true,
    r = true,
    ["~"] = true,
    ["<C-a>"] = true,
    ["<C-x>"] = true,
}

-- Commands that keep the wanted column.
local KEEPS_WANT = {
    ["<C-d>"] = true,
    ["<C-u>"] = true,
    ["<C-f>"] = true,
    ["<C-b>"] = true,
    ["<PageDown>"] = true,
    ["<PageUp>"] = true,
    u = true,
    ["<C-r>"] = true,
}

-- -- Parser ---------------------------------------------------------------------

local OPS = {
    d = true,
    y = true,
    c = true,
    ["<"] = true,
    [">"] = true,
    ["g~"] = true,
    gu = true,
    gU = true,
}
local MOTION_ARG = { f = true, t = true, F = true, T = true, ["`"] = true, ["'"] = true }
local CMD_ARG = { r = true, m = true, q = true, ["@"] = true, z = true, Z = true }

-- Reads a count at t[i]; returns it (nil if none) and the next index.
function M.readCount(t, i)
    local digits = ""
    while t[i] and t[i]:match("^%d$") and (digits ~= "" or t[i] ~= "0") do
        digits = digits .. t[i]
        i = i + 1
    end
    return tonumber(digits), i
end

-- Reads a motion at t[i] ("w", "gg", "fx", "`a"). Returns "more" when keys are
-- missing, "bad" when t[i] starts no motion, else "ok", the motion and the next index.
function M.readMotion(t, i)
    local k = t[i]
    if not k then return "more" end
    if k == "g" then
        if not t[i + 1] then return "more" end
        if MOTIONS["g" .. t[i + 1]] then return "ok", { key = "g" .. t[i + 1] }, i + 2 end
        return "bad"
    end
    if MOTION_ARG[k] then
        local arg = t[i + 1]
        if not arg then return "more" end
        if #arg ~= 1 then return "bad" end
        return "ok", { key = k, arg = arg }, i + 2
    end
    if MOTIONS[k] then return "ok", { key = k }, i + 1 end
    return "bad"
end

-- Parses the keys typed so far: "more", "bad", or "ok" and the command
-- { reg, count, body (index after the count), op, count2, double, obj, search, motion, key, arg }.
local function parse(t)
    local cmd, i = {}, 1
    if t[1] == '"' then
        if not t[2] then return "more" end
        cmd.reg, i = t[2], 3
    end
    cmd.count, i = M.readCount(t, i)
    cmd.body = i
    local k = t[i]
    if not k then return "more" end
    local op = k
    if k == "g" then
        if not t[i + 1] then return "more" end
        op = "g" .. t[i + 1]
    end
    if OPS[op] then
        cmd.op = op
        cmd.count2, i = M.readCount(t, i + (k == "g" and 2 or 1))
        local m = t[i]
        if not m then return "more" end
        local last = op:sub(-1)
        if m == last then
            cmd.double = true
            return "ok", cmd
        end
        if k == "g" and m == "g" then
            if not t[i + 1] then return "more" end
            if t[i + 1] == last then
                cmd.double = true
                return "ok", cmd
            end
        end
        if m == "i" or m == "a" then
            if not t[i + 1] then return "more" end
            cmd.obj = m .. t[i + 1]
            return "ok", cmd
        end
        if m == "/" or m == "?" then
            cmd.search = m
            return "ok", cmd
        end
        local st, mot = M.readMotion(t, i)
        if st ~= "ok" then return st end
        cmd.motion = mot
        return "ok", cmd
    end
    local st, mot = M.readMotion(t, i)
    if st == "ok" then
        cmd.motion = mot
        return "ok", cmd
    end
    if st == "more" then return "more" end
    if k == "g" then
        k = op
        i = i + 1
    end
    if CMD_ARG[k] and not (k == "q" and S.recording) then
        if not t[i + 1] then return "more" end
        cmd.arg = t[i + 1]
    end
    if not CMDS[k] then return "bad" end
    cmd.key = k
    return "ok", cmd
end

local function run(cmd, t)
    local n = (cmd.count or 1) * (cmd.count2 or 1)
    local hadCount = cmd.count ~= nil or cmd.count2 ~= nil
    S.reg = cmd.reg
    local changed = false
    if cmd.op and cmd.search then
        S.searchOp = {
            op = cmd.op,
            reg = cmd.reg,
            sy = S.cy,
            sx = S.cx,
            count = cmd.count,
            keys = { table.unpack(t, cmd.body) },
        }
        startSearch(cmd.search)
        return
    elseif cmd.op then
        changed = runOp(cmd, n, hadCount) and cmd.op ~= "y"
        S.want = nil
    elseif cmd.motion then
        local sy, sx = S.cy, S.cx
        if not M.motion(cmd.motion, n, hadCount) then
            S.cy, S.cx = sy, sx
        end
    else
        local ok = CMDS[cmd.key](n, hadCount, cmd.arg) ~= false
        changed = ok and CHANGES[cmd.key] or false
        if not KEEPS_WANT[cmd.key] then S.want = nil end
    end
    S.reg = nil
    if changed and not S.inDot then
        local keys = { table.unpack(t, cmd.body) }
        S.lastChange = { count = cmd.count, reg = cmd.reg, keys = keys }
        -- An insert's typed keys are added by vim/input.lua until it ends.
        if S.mode == "insert" then S.dotKeys = keys end
    end
end

function M.key(tok)
    if tok == "<Esc>" then
        S.keys = {}
        return
    end
    local t = S.keys
    t[#t + 1] = tok
    local st, cmd = parse(t)
    if st == "more" then return end
    S.keys = {}
    if st == "ok" then run(cmd, t) end
end

return M
