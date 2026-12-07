local S   = require("vim.state")
local syn = require("vim.syntax")
local M   = {}

-- -- Undo / redo ---------------------------------------------------------------

-- Saves the buffer for undo. While S.batchUndo is set (:g, :normal over a range) the
-- commands it runs share the one snapshot taken before them.
function M.snapshot()
    if S.batchUndo then return end
    local s = { buf={}, cx=S.cx, cy=S.cy }
    for i,l in ipairs(S.buf) do s.buf[i]=l end
    table.insert(S.undoStack, s)
    if #S.undoStack > S.MAX_UNDO then table.remove(S.undoStack, 1) end
    S.redoStack = {}
end

local function applySnap(s)
    S.buf = {}
    for i,l in ipairs(s.buf) do S.buf[i]=l end
    S.cx, S.cy = s.cx, s.cy
    S.modified  = true
end

function M.undo()
    if #S.undoStack == 0 then S.message="Already at oldest change"; return end
    local cur = { buf={}, cx=S.cx, cy=S.cy }
    for i,l in ipairs(S.buf) do cur.buf[i]=l end
    table.insert(S.redoStack, cur)
    applySnap(table.remove(S.undoStack))
    S.message = "Undo"
end

function M.redo()
    if #S.redoStack == 0 then S.message="Already at newest change"; return end
    local cur = { buf={}, cx=S.cx, cy=S.cy }
    for i,l in ipairs(S.buf) do cur.buf[i]=l end
    table.insert(S.undoStack, cur)
    applySnap(table.remove(S.redoStack))
    S.message = "Redo"
end

-- -- Cursor & scroll -----------------------------------------------------------

function M.clampCursor()
    S.cy = math.max(1, math.min(S.cy, #S.buf))
    local ll = #S.buf[S.cy]
    if S.mode == "insert" then
        S.cx = math.max(1, math.min(S.cx, ll+1))
    else
        S.cx = math.max(1, math.min(S.cx, math.max(1, ll)))
    end
end

function M.adjustScroll()
    local cfg = require("vim.config").cfg
    local nw  = require("vim.config").numWidth()
    local so  = cfg.scrollOff
    local sr  = S.cy - S.scrollY
    if sr < 1 or sr > S.textH then
        S.scrollY = math.max(0, S.cy - math.floor(S.textH/2) - 1)
    else
        if S.cy-1 < S.scrollY+so          then S.scrollY = math.max(0, S.cy-1-so)       end
        if S.cy-1 >= S.scrollY+S.textH-so then S.scrollY = math.max(0, S.cy-S.textH+so) end
    end
    local tw = S.W - nw
    if S.cx <= S.scrollX    then S.scrollX = math.max(0, S.cx-1) end
    if S.cx > S.scrollX+tw  then S.scrollX = S.cx-tw              end
end

function M.scrollCenter()
    S.scrollY = math.max(0, S.cy - math.floor(S.textH/2) - 1)
end
function M.scrollTop()
    S.scrollY = math.max(0, S.cy - 1 - require("vim.config").cfg.scrollOff)
end
function M.scrollBottom()
    S.scrollY = math.max(0, S.cy - S.textH + require("vim.config").cfg.scrollOff)
end

-- -- Buffer editing primitives -------------------------------------------------

function M.insertChar(ch)
    S.buf[S.cy] = S.buf[S.cy]:sub(1,S.cx-1) .. ch .. S.buf[S.cy]:sub(S.cx)
    S.cx = S.cx+1
    S.modified = true
    syn.markBufDirty(S.cy, false)
end

function M.deleteCharAt(row, col)
    local line = S.buf[row]
    if col < 1 or col > #line then return end
    S.buf[row] = line:sub(1,col-1) .. line:sub(col+1)
    S.modified  = true
    syn.markBufDirty(row, false)
end

function M.breakLine()
    local line = S.buf[S.cy]
    local old  = S.cy
    S.buf[S.cy] = line:sub(1,S.cx-1)
    table.insert(S.buf, S.cy+1, line:sub(S.cx))
    S.cy = S.cy+1; S.cx = 1
    S.modified = true
    syn.markBufDirty(old)
end

function M.joinLines(row)
    if row >= #S.buf then return end
    S.buf[row] = S.buf[row] .. S.buf[row+1]
    table.remove(S.buf, row+1)
    S.modified = true
    syn.markBufDirty(row)
end

function M.deleteLine(row)
    if #S.buf == 1 then S.buf[1]=""; syn.markBufDirty(1); return end
    table.remove(S.buf, row)
    if S.cy > #S.buf then S.cy=#S.buf end
    S.modified = true
    syn.markBufDirty(row)
end

-- Delete character range: (r1,c1) inclusive to (r2,c2) exclusive.
function M.deleteCharRange(r1, c1, r2, c2)
    if r1 > r2 or (r1==r2 and c1>=c2) then return end
    if r1 == r2 then
        S.buf[r1] = S.buf[r1]:sub(1,c1-1) .. S.buf[r1]:sub(c2)
    else
        S.buf[r1] = S.buf[r1]:sub(1,c1-1) .. S.buf[r2]:sub(c2)
        for _ = r1+1, r2 do table.remove(S.buf, r1+1) end
    end
    if #S.buf == 0 then S.buf = {""} end
    if S.cy > #S.buf then S.cy = #S.buf end
    S.modified = true
    syn.markBufDirty(r1)
end

-- Toggle case of n characters starting at (row, col).
function M.toggleCase(row, col, n)
    local line = S.buf[row]
    local res  = {}
    for i = 1, #line do
        local ch = line:sub(i,i)
        if i >= col and i < col+n then
            local lo = ch:lower()
            ch = (ch == lo) and ch:upper() or lo
        end
        res[#res+1] = ch
    end
    S.buf[row]  = table.concat(res)
    S.modified  = true
    syn.markBufDirty(row, false)
end

-- o and O: opens a line below or above the cursor with the same indent (autoindent).
function M.openLine(below)
    local indent = S.buf[S.cy]:match("^%s*")
    local row = below and S.cy + 1 or S.cy
    table.insert(S.buf, row, indent)
    S.cy, S.cx = row, #indent + 1
    S.modified = true
    syn.markBufDirty(row)
end

-- -- Text and registers --------------------------------------------------------

function M.firstNonBlank(row)
    local line = S.buf[row]
    return line:find("%S") or math.max(1, #line)
end

local function split(text)
    local lines = {}
    for l in (text .. "\n"):gmatch("(.-)\n") do lines[#lines+1] = l end
    return lines
end

-- Text from (r1,c1) to (r2,c2), both inclusive, as a list of lines.
function M.getText(r1, c1, r2, c2)
    if r1 == r2 then return { S.buf[r1]:sub(c1, c2) } end
    local t = { S.buf[r1]:sub(c1) }
    for r = r1+1, r2-1 do t[#t+1] = S.buf[r] end
    t[#t+1] = S.buf[r2]:sub(1, c2)
    return t
end

-- Inserts lines at (row, col): the first line joins the text before col, the last line
-- the text after it. Returns the row and column of the last inserted character.
function M.insertText(row, col, lines)
    local line = S.buf[row]
    local head, tail = line:sub(1, col-1), line:sub(col)
    if #lines == 1 then
        S.buf[row] = head .. lines[1] .. tail
        return row, col + #lines[1] - 1
    end
    S.buf[row] = head .. lines[1]
    for i = 2, #lines - 1 do table.insert(S.buf, row+i-1, lines[i]) end
    local last = row + #lines - 1
    table.insert(S.buf, last, lines[#lines] .. tail)
    return last, #lines[#lines]
end

-- Stores text in the register the command named (S.reg) and in the unnamed register.
-- "_ discards the text; "A to "Z append to "a to "z.
function M.setReg(lines, linewise)
    local name = S.reg
    S.reg = nil
    if name == "_" then return end
    local entry = { lines = lines, line = linewise }
    if name and name:match("^%u$") then
        name = name:lower()
        local old = S.regs[name]
        if old then
            local merged = {}
            for _, l in ipairs(old.lines) do merged[#merged+1] = l end
            if old.line or linewise then
                for _, l in ipairs(lines) do merged[#merged+1] = l end
            else
                merged[#merged] = merged[#merged] .. lines[1]
                for i = 2, #lines do merged[#merged+1] = lines[i] end
            end
            entry = { lines = merged, line = old.line or linewise }
        end
    end
    if name and name:match("^%l$") then S.regs[name] = entry end
    S.regs['"'] = entry
end

-- The register the command named (S.reg), or the unnamed one; nil if it is empty.
function M.getReg()
    local name = S.reg
    S.reg = nil
    if name and name ~= '"' then return S.regs[name:lower()] end
    return S.regs['"']
end

-- p and P: puts the register n times after or before the cursor (below or above the
-- line for linewise text). Returns false when the register is empty.
function M.put(after, n)
    local reg = M.getReg()
    if not reg or #reg.lines == 0 then return false end
    M.snapshot()
    if reg.line then
        local at = after and S.cy or S.cy - 1
        local first = at + 1
        for _ = 1, n do
            for _, l in ipairs(reg.lines) do at = at + 1; table.insert(S.buf, at, l) end
        end
        S.cy = first
        S.cx = M.firstNonBlank(first)
    else
        local lines = reg.lines
        if n > 1 then lines = split(table.concat(lines, "\n"):rep(n)) end
        local len = #S.buf[S.cy]
        local col = (after and len > 0) and S.cx + 1 or S.cx
        local _, ec = M.insertText(S.cy, col, lines)
        S.cx = (#lines == 1) and ec or col
    end
    S.modified = true
    syn.markBufDirty()
    return true
end

return M
