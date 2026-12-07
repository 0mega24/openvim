-- Buffer changes shared by the modes: undo and redo (as diffs), registers, marks, the
-- cursor limits and scrolling.
local S = require("vim.state")
local syn = require("vim.syntax")
local M = {}

-- -- Undo / redo ---------------------------------------------------------------

-- An undo step is a diff: { first, old, count, cx, cy }. Lines first..first+count-1 of the
-- buffer replace by the lines in old to undo it; (cx, cy) is the cursor before the change.
-- snapshot() keeps one full copy of the buffer (S.undoBase); the next snapshot, undo or redo
-- turns it into a diff against the buffer then (the lines between the common start and end),
-- so the stack holds only the changed lines.

-- Lines first..first+old-1 became new lines: marks under them move with their lines, and a
-- mark on a line that went away is gone (Vim's mark_adjust).
local function adjustMarks(first, old, new)
    for name, m in pairs(S.marks) do
        if m[1] >= first + old then
            m[1] = m[1] + new - old
        elseif m[1] >= first and m[1] - first >= new then
            S.marks[name] = nil
        end
    end
end

-- Turns S.undoBase into an undo step. A change that changed nothing is no step (as in Vim).
local function finishStep()
    local base = S.undoBase
    if not base then return end
    S.undoBase = nil
    local a, b = base.buf, S.buf
    local n = math.min(#a, #b)
    local p = 0
    while p < n and a[p + 1] == b[p + 1] do
        p = p + 1
    end
    if p == #a and p == #b then return end
    local sfx = 0
    while sfx < n - p and a[#a - sfx] == b[#b - sfx] do
        sfx = sfx + 1
    end
    local old = {}
    for i = p + 1, #a - sfx do
        old[#old + 1] = a[i]
    end
    adjustMarks(p + 1, #old, #b - sfx - p)
    table.insert(
        S.undoStack,
        { first = p + 1, old = old, count = #b - sfx - p, cx = base.cx, cy = base.cy }
    )
    if #S.undoStack > S.MAX_UNDO then table.remove(S.undoStack, 1) end
end

-- Marks move when the change in progress becomes an undo step: call this before a mark is
-- read or set. Not inside :g or :normal, whose commands share one step.
function M.syncMarks()
    if not S.batchUndo then finishStep() end
end

-- Saves the buffer for undo. While S.batchUndo is set (:g, :normal over a range) the
-- commands it runs share the one snapshot taken before them.
function M.snapshot()
    if S.batchUndo then return end
    finishStep()
    -- U restores the line as it was before the changes made on it in a row.
    if not S.uLine or S.uLine.row ~= S.cy then S.uLine = { row = S.cy, text = S.buf[S.cy] } end
    local copy = {}
    for i, l in ipairs(S.buf) do
        copy[i] = l
    end
    S.undoBase = { buf = copy, cx = S.cx, cy = S.cy }
    S.redoStack = {}
end

-- Applies a step and returns its inverse (same cursor: Vim keeps one per change). The cursor
-- goes where Vim puts it (u_undoredo): back to where the change started when that is in the
-- changed lines, else to the first changed line at the wanted column.
local function applyStep(e)
    local buf, out, removed = S.buf, {}, {}
    for i = 1, e.first - 1 do
        out[i] = buf[i]
    end
    for i = e.first, e.first + e.count - 1 do
        removed[#removed + 1] = buf[i]
    end
    for _, l in ipairs(e.old) do
        out[#out + 1] = l
    end
    for i = e.first + e.count, #buf do
        out[#out + 1] = buf[i]
    end
    if #out == 0 then out[1] = "" end
    S.buf = out
    adjustMarks(e.first, e.count, #e.old)

    local top = e.first - 1
    local cy = top + 1
    if e.cy >= top and e.cy <= top + #e.old + 1 then cy = e.cy end
    if e.cy + 1 == cy and cy > 1 then cy = cy - 1 end
    if cy > #out then
        S.cy, S.cx = #out, 1
    elseif cy == e.cy then
        S.cy, S.cx = cy, e.cx
    else
        S.cy = cy
        S.cx = math.max(1, math.min(S.want or S.cx, #out[cy]))
    end
    S.modified = true
    if #e.old == e.count then
        for row = e.first, e.first + e.count - 1 do
            syn.markBufDirty(row, false)
        end
    else
        syn.markBufDirty(e.first)
    end
    return { first = e.first, old = removed, count = #e.old, cx = e.cx, cy = e.cy }
end

function M.undo()
    finishStep()
    if #S.undoStack == 0 then
        S.message = "Already at oldest change"
        return
    end
    table.insert(S.redoStack, applyStep(table.remove(S.undoStack)))
    S.message = "Undo"
end

function M.redo()
    finishStep()
    if #S.redoStack == 0 then
        S.message = "Already at newest change"
        return
    end
    table.insert(S.undoStack, applyStep(table.remove(S.redoStack)))
    S.message = "Redo"
end

-- -- Cursor & scroll -----------------------------------------------------------

function M.clampCursor()
    S.cy = math.max(1, math.min(S.cy, #S.buf))
    local ll = #S.buf[S.cy]
    if S.mode == "insert" then
        S.cx = math.max(1, math.min(S.cx, ll + 1))
    else
        S.cx = math.max(1, math.min(S.cx, math.max(1, ll)))
    end
end

function M.adjustScroll()
    local cfg = require("vim.config").cfg
    local nw = require("vim.config").numWidth()
    local so = cfg.scrollOff
    local sr = S.cy - S.scrollY
    if sr < 1 or sr > S.textH then
        S.scrollY = math.max(0, S.cy - math.floor(S.textH / 2) - 1)
    else
        if S.cy - 1 < S.scrollY + so then S.scrollY = math.max(0, S.cy - 1 - so) end
        if S.cy - 1 >= S.scrollY + S.textH - so then
            S.scrollY = math.max(0, S.cy - S.textH + so)
        end
    end
    -- Off the side: sidescroll 0 puts the cursor in the middle (Vim), n moves n columns or
    -- more (Neovim: 1). A jump redraws the text once per half screen, not once per key.
    local tw, ss = S.W - nw, cfg.sideScroll
    if S.cx <= S.scrollX then
        S.scrollX =
            math.max(0, ss == 0 and S.cx - math.ceil(tw / 2) or math.min(S.cx - 1, S.scrollX - ss))
    elseif S.cx > S.scrollX + tw then
        S.scrollX = ss == 0 and S.cx - math.ceil(tw / 2) or math.max(S.cx - tw, S.scrollX + ss)
    end
end

function M.scrollCenter() S.scrollY = math.max(0, S.cy - math.floor(S.textH / 2) - 1) end
function M.scrollTop() S.scrollY = math.max(0, S.cy - 1 - require("vim.config").cfg.scrollOff) end
function M.scrollBottom()
    S.scrollY = math.max(0, S.cy - S.textH + require("vim.config").cfg.scrollOff)
end

-- -- Buffer editing primitives -------------------------------------------------

function M.insertChar(ch)
    S.buf[S.cy] = S.buf[S.cy]:sub(1, S.cx - 1) .. ch .. S.buf[S.cy]:sub(S.cx)
    S.cx = S.cx + 1
    S.modified = true
    syn.markBufDirty(S.cy, false)
end

function M.deleteCharAt(row, col)
    local line = S.buf[row]
    if col < 1 or col > #line then return end
    S.buf[row] = line:sub(1, col - 1) .. line:sub(col + 1)
    S.modified = true
    syn.markBufDirty(row, false)
end

function M.breakLine()
    local line = S.buf[S.cy]
    local old = S.cy
    S.buf[S.cy] = line:sub(1, S.cx - 1)
    table.insert(S.buf, S.cy + 1, line:sub(S.cx))
    S.cy = S.cy + 1
    S.cx = 1
    S.modified = true
    syn.markBufDirty(old)
end

function M.joinLines(row)
    if row >= #S.buf then return end
    S.buf[row] = S.buf[row] .. S.buf[row + 1]
    table.remove(S.buf, row + 1)
    S.modified = true
    syn.markBufDirty(row)
end

-- Delete character range: (r1,c1) inclusive to (r2,c2) exclusive.
function M.deleteCharRange(r1, c1, r2, c2)
    if r1 > r2 or (r1 == r2 and c1 >= c2) then return end
    if r1 == r2 then
        S.buf[r1] = S.buf[r1]:sub(1, c1 - 1) .. S.buf[r1]:sub(c2)
    else
        S.buf[r1] = S.buf[r1]:sub(1, c1 - 1) .. S.buf[r2]:sub(c2)
        for _ = r1 + 1, r2 do
            table.remove(S.buf, r1 + 1)
        end
    end
    if #S.buf == 0 then S.buf = { "" } end
    if S.cy > #S.buf then S.cy = #S.buf end
    S.modified = true
    syn.markBufDirty(r1)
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
    for l in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = l
    end
    return lines
end

-- Text from (r1,c1) to (r2,c2), both inclusive, as a list of lines.
function M.getText(r1, c1, r2, c2)
    if r1 == r2 then return { S.buf[r1]:sub(c1, c2) } end
    local t = { S.buf[r1]:sub(c1) }
    for r = r1 + 1, r2 - 1 do
        t[#t + 1] = S.buf[r]
    end
    t[#t + 1] = S.buf[r2]:sub(1, c2)
    return t
end

-- Inserts lines at (row, col): the first line joins the text before col, the last line
-- the text after it. Returns the row and column of the last inserted character.
function M.insertText(row, col, lines)
    local line = S.buf[row]
    local head, tail = line:sub(1, col - 1), line:sub(col)
    if #lines == 1 then
        S.buf[row] = head .. lines[1] .. tail
        return row, col + #lines[1] - 1
    end
    S.buf[row] = head .. lines[1]
    for i = 2, #lines - 1 do
        table.insert(S.buf, row + i - 1, lines[i])
    end
    local last = row + #lines - 1
    table.insert(S.buf, last, lines[#lines] .. tail)
    return last, #lines[#lines]
end

-- Stores text in the register the command named (S.reg) and in the unnamed register.
-- "_ discards the text; "A to "Z append to "a to "z. As in Vim (op_delete): a yank with no
-- register named also goes to "0; a delete that is linewise, spans lines or used a motion
-- of S.regOne goes to "1 (and "1-"8 move to "2-"9); a delete within a line with no
-- register named goes to "-.
function M.setReg(lines, linewise, yank)
    local name = S.reg
    S.reg = nil
    local regOne = S.regOne
    S.regOne = false
    if name == "_" then return end
    local entry = { lines = lines, line = linewise }
    local regs = S.regs
    if yank then
        if not name then regs["0"] = entry end
    else
        if linewise or #lines > 1 or regOne then
            for i = 9, 2, -1 do
                regs[tostring(i)] = regs[tostring(i - 1)]
            end
            regs["1"] = entry
        end
        if not name and not linewise and #lines == 1 then regs["-"] = entry end
    end
    if name and name:match("^%u$") then
        name = name:lower()
        local old = S.regs[name]
        if old then
            local merged = {}
            for _, l in ipairs(old.lines) do
                merged[#merged + 1] = l
            end
            if old.line or linewise then
                for _, l in ipairs(lines) do
                    merged[#merged + 1] = l
                end
            else
                merged[#merged] = merged[#merged] .. lines[1]
                for i = 2, #lines do
                    merged[#merged + 1] = lines[i]
                end
            end
            entry = { lines = merged, line = old.line or linewise }
        end
    end
    if name and name:match("^%l$") then regs[name] = entry end
    regs['"'] = entry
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
            for _, l in ipairs(reg.lines) do
                at = at + 1
                table.insert(S.buf, at, l)
            end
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
