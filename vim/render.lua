-- Draws the frame: only what changed since the last one, in colour layers, with gpu.copy for
-- scrolls (docs/architecture.md, Rendering).
local S = require("vim.state")
local syn = require("vim.syntax")
local cfg = require("vim.config")
local motion = require("vim.motion")
local UI = require("vim.colors").UI

local gpu = require("component").gpu
local term = require("term")

local M = {}

local function setColor(fg, bg)
    if fg ~= S._curFg then
        gpu.setForeground(fg)
        S._curFg = fg
    end
    if bg ~= S._curBg then
        gpu.setBackground(bg)
        S._curBg = bg
    end
end

local function invalidateColorCache()
    S._curFg = -1
    S._curBg = -1
end

local function drawLineNum(row, bufRow, nw)
    if nw == 0 then return end
    local isCursor = cfg.cfg.cursorLine and (bufRow == S.cy)
    local rel = (cfg.cfg.relativeNums and not isCursor) and math.abs(bufRow - S.cy) or bufRow
    setColor(isCursor and UI.gutterCur or UI.gutter, isCursor and UI.cursorLineBg or UI.bg)
    gpu.set(1, row, string.format("%" .. (nw - 1) .. "d ", rel))
end

local function redrawGutter(nw, startRow, endRow)
    if nw == 0 then return end
    local fmt = "%" .. (nw - 1) .. "d "
    local curRow = S.cy - S.scrollY
    for row = startRow, endRow do
        local br = row + S.scrollY
        if br <= #S.buf and row ~= curRow then
            setColor(UI.gutter, UI.bg)
            local rel = cfg.cfg.relativeNums and math.abs(br - S.cy) or br
            gpu.set(1, row, string.format(fmt, rel))
        end
    end
    if curRow >= startRow and curRow <= endRow and curRow + S.scrollY <= #S.buf then
        setColor(UI.gutterCur, UI.cursorLineBg)
        gpu.set(1, curRow, string.format(fmt, S.cy))
    end
end

-- A relative number depends only on the screen distance to the cursor row, so when the cursor
-- moves d rows on screen the gutter moves d rows with it: one copy, then draw the rows the
-- copy did not fill and the cursor row. A full redraw when a row past the end of the buffer
-- (no number) is on screen now or was before.
local function shiftGutter(nw, d)
    if nw == 0 then return end
    local H = S.textH
    if math.abs(d) >= H or S.scrollY + H > math.min(#S.buf, S.prevBufLen) then
        return redrawGutter(nw, 1, H)
    end
    if d > 0 then
        gpu.copy(1, 1, nw, H - d, 0, d)
        redrawGutter(nw, 1, d)
    elseif d < 0 then
        gpu.copy(1, 1 - d, nw, H + d, 0, d)
        redrawGutter(nw, H + d + 1, H)
    end
    local cur = S.cy - S.scrollY
    redrawGutter(nw, cur, cur)
end

-- -- Rows ---------------------------------------------------------------------------
-- A colour change costs twice a set, so rows are drawn in layers (base text, syntax tokens,
-- colour column, visual selection, cursor), and each layer draws all its cells of one colour
-- together: a frame sets each colour once, not once per row. Within a row the layers keep
-- their order, so what is drawn over what does not change.

local COLOR = 16777216 -- colour key: background * COLOR + foreground, sorted by background

local function newLayer() return { keys = {}, cells = {} } end

local function addCell(layer, fg, bg, x, row, text)
    local key = bg * COLOR + fg
    local list = layer.cells[key]
    if not list then
        list = {}
        layer.cells[key] = list
        layer.keys[#layer.keys + 1] = key
    end
    list[#list + 1] = { x, row, text }
end

-- Cells of one colour in the same column on rows that follow each other draw with one call:
-- one-character cells (the colour column, a one-column side scroll) as a vertical set, blank
-- cells of one width (a side scroll strip, empty rows) as a fill.
local function drawLayer(layer)
    table.sort(layer.keys)
    for _, key in ipairs(layer.keys) do
        local cells = layer.cells[key]
        local fg = key % COLOR
        if fg ~= S._curFg then -- the foreground of spaces does not show: keep the current one
            for _, c in ipairs(cells) do
                if c[3]:find("%S") then
                    fg = nil
                    break
                end
            end
            fg = fg and S._curFg or key % COLOR
        end
        setColor(fg, key // COLOR)
        local i, n = 1, #cells
        while i <= n do
            local c = cells[i]
            local j = i
            local blank = #c[3] > 1 and not c[3]:find("%S")
            if blank then -- blank cells of one width stacked in rows: one fill
                while j < n do
                    local d = cells[j + 1]
                    if d[1] ~= c[1] or d[2] ~= c[2] + (j + 1 - i) or d[3] ~= c[3] then break end
                    j = j + 1
                end
            elseif #c[3] == 1 then
                while j < n do
                    local d = cells[j + 1]
                    if d[1] ~= c[1] or d[2] ~= c[2] + (j + 1 - i) or #d[3] ~= 1 then break end
                    j = j + 1
                end
            end
            if j == i then
                gpu.set(c[1], c[2], c[3])
            elseif blank then
                gpu.fill(c[1], c[2], #c[3], j - i + 1, " ")
            else
                local col = {}
                for k = i, j do
                    col[#col + 1] = cells[k][3]
                end
                gpu.set(c[1], c[2], table.concat(col), true)
            end
            i = j + 1
        end
    end
end

-- Token cells of line[fromCol..toCol] in their colours (over the base text in SYN.normal).
-- Tokens of one colour that only spaces separate join into one cell (a space looks the same
-- in any colour).
local function addTokens(layer, row, line, segs, fromCol, toCol, nw, lineBg)
    local normal = syn.SYN.normal
    local open = {} -- colour -> its last run { s, e }
    local runs = {}
    for _, seg in ipairs(segs) do
        local s = math.max(seg.col, fromCol)
        local e = math.min(seg.col + #seg.text - 1, toCol)
        if seg.color ~= normal and s <= e then
            local last = open[seg.color]
            if last and not line:sub(last[2] + 1, s - 1):find("%S") then
                last[2] = e
            else
                last = { s, e, seg.color }
                open[seg.color] = last
                runs[#runs + 1] = last
            end
        end
    end
    for _, r in ipairs(runs) do
        addCell(layer, r[3], lineBg, nw + r[1] - S.scrollX, row, line:sub(r[1], r[2]))
    end
end

-- Draws screen rows (a list) for buffer columns fromCol..toCol. wide: the rows span the whole
-- text area, so a row past the end of the buffer draws its "~" from column 1.
local function drawRows(rows, nw, fromCol, toCol, synType, wide, hl)
    if #rows == 0 then return end
    local width = toCol - fromCol + 1
    local scrX = nw + fromCol - S.scrollX
    local tokenize = syn.tokenizers[synType]
    local baseFg = tokenize and syn.SYN.normal or UI.text
    local cc = cfg.cfg.colorColumn
    if not (cc and cc > 0 and cc >= fromCol and cc <= toCol) then cc = nil end
    local visual = S.mode == "visual" and require("vim.visual")
    local base, tokens, column, top = newLayer(), newLayer(), newLayer(), newLayer()
    local found = newLayer()

    for _, row in ipairs(rows) do
        local bufRow = row + S.scrollY
        if bufRow > #S.buf then
            if wide then
                addCell(base, UI.tilde, UI.bg, 1, row, "~" .. string.rep(" ", S.W - 1))
            else
                addCell(base, UI.tilde, UI.bg, scrX, row, string.rep(" ", width))
            end
        else
            local isCursor = cfg.cfg.cursorLine and (bufRow == S.cy)
            local lineBg = isCursor and UI.cursorLineBg or UI.bg
            local line = S.buf[bufRow]
            local raw = line:sub(fromCol, toCol)
            addCell(base, baseFg, lineBg, scrX, row, raw .. string.rep(" ", width - #raw))
            if tokenize then
                addTokens(tokens, row, line, syn.segments(bufRow), fromCol, toCol, nw, lineBg)
            end
            if hl then
                motion.eachMatch(line, hl, function(s, e)
                    s, e = math.max(s, fromCol), math.min(e, toCol)
                    if s <= e then
                        addCell(
                            found,
                            UI.foundFg,
                            UI.foundBg,
                            nw + s - S.scrollX,
                            row,
                            line:sub(s, e)
                        )
                    end
                end)
            end
            if cc then
                local cch = cc <= #line and line:sub(cc, cc) or " "
                addCell(
                    column,
                    isCursor and UI.ccFgCur or UI.ccFg,
                    isCursor and UI.ccBgCur or UI.ccBg,
                    nw + cc - S.scrollX,
                    row,
                    cch
                )
            end
            -- The selection and the cursor cannot share a row's cell: one top layer.
            if visual then
                local ss, se = visual.span(bufRow)
                if ss then
                    local vss, vse = math.max(ss, fromCol), math.min(se, toCol)
                    if vss <= vse then
                        local sel = line:sub(vss, vse)
                        if sel == "" then sel = " " end
                        addCell(top, UI.selFg, UI.selBg, nw + vss - S.scrollX, row, sel)
                    end
                end
            elseif isCursor and S.cx >= fromCol and S.cx <= toCol then
                local cch = S.cx <= #line and line:sub(S.cx, S.cx) or " "
                addCell(top, UI.cursorFg, UI.cursorBg, nw + S.cx - S.scrollX, row, cch)
            end
        end
    end
    drawLayer(base)
    drawLayer(tokens)
    drawLayer(found)
    drawLayer(column)
    drawLayer(top)
end

-- Lines put or deleted move the lines under them. A row that must show the same line, in
-- the same syntax state, that row r-d showed (d: lines added) is moved there with one copy
-- instead of drawn again. Rows the copy fixes are taken out of dirty.
local function moveRows(dirty, nw, tw, synType)
    local d = #S.buf - S.prevBufLen
    if d == 0 or S.mode == "visual" or synType ~= S.prevSyn then return end
    local H, rowText, rowMl = S.textH, S.rowText, S.rowMl
    local function same(r)
        local src, line = r - d, r + S.scrollY
        return dirty[r]
            and src >= 1
            and src <= H
            and S.buf[line] ~= nil
            and rowText[src] == S.buf[line]
            and rowMl[src] == (S.mlCache[line] or false)
    end
    local a = 1
    while a <= H and not same(a) do
        a = a + 1
    end
    if a > H then return end
    local b = a
    while b < H and same(b + 1) do
        b = b + 1
    end
    if b == a then return end -- a copy costs about four sets
    gpu.copy(nw + 1, a - d, tw, b - a + 1, 0, d)
    for r = a, b do
        dirty[r] = nil
    end
    -- Cursor line rows: the old one moved with the copy, the new one may be in it.
    local old = S.prevCy - S.scrollY + d
    if old >= a and old <= b then dirty[old] = true end
    local cur = S.cy - S.scrollY
    if cur >= a and cur <= b then dirty[cur] = true end
end

-- What each screen row shows now, for moveRows in the next frame.
local function recordRows()
    local rowText, rowMl = S.rowText, S.rowMl
    for r = 1, S.textH do
        local line = r + S.scrollY
        rowText[r] = S.buf[line] or false
        rowMl[r] = S.mlCache[line] or false
    end
    for r = S.textH + 1, #rowText do
        rowText[r], rowMl[r] = nil, nil
    end
end

-- :set statusline: %f file, %m [+], %y [type], %M mode, %l line, %c column, %L lines,
-- %p percent, %% a %, %= the split between the left and the right part.
local function statusLine(fmt, modeLabel, synType)
    local items = {
        f = S.filename or "[No Name]",
        m = S.modified and "[+]" or "",
        y = "[" .. synType .. "]",
        M = modeLabel,
        l = S.cy,
        c = S.cx,
        L = #S.buf,
        p = math.floor(S.cy * 100 / #S.buf),
        ["%"] = "%",
    }
    local text = fmt:gsub(
        "%%(.)",
        function(c) return c == "=" and "\0" or items[c] and tostring(items[c]) end
    )
    local left, right = text:match("^(.-)\0(.*)$")
    return " " .. (left or text) .. " ", right and (" " .. right .. " ") or ""
end

local function drawStatusBar(synType)
    local modeLabel = ({
        normal = "NORMAL",
        insert = "INSERT",
        command = "COMMAND",
        visual = "VISUAL",
        search = "SEARCH",
    })[S.mode] or S.mode:upper()
    local left = string.format(
        " %s  %s%s ",
        modeLabel,
        S.filename or "[No Name]",
        S.modified and " [+]" or ""
    )
    -- Keys typed so far of a command that waits for more (Vim's showcmd), and what may follow.
    local pending, msg = "", S.message
    if S.mode == "normal" or S.mode == "visual" or S.mode == "insert" then
        pending = table.concat(S.mode == "insert" and {} or S.keys) .. table.concat(S.mapKeys)
        if msg == "" and #S.keys > 0 and S.mode ~= "insert" then
            msg = require("vim.help").hint(S.keys) or ""
        end
    end
    local right = string.format(
        " %s%s  %d:%d ",
        pending ~= "" and (pending .. "  ") or "",
        synType,
        S.cy,
        S.cx
    )
    local fmt = cfg.cfg.statusLine
    if fmt then
        local sright
        left, sright = statusLine(fmt, modeLabel, synType)
        right = (pending ~= "" and (" " .. pending) or "") .. sright
    end
    -- Centred, or after the left part when that would cover it; cut to fit before the right.
    local mx = math.max(math.floor((S.W - #msg) / 2) + 1, #left + 2)
    if #msg > S.W - #right - mx then msg = msg:sub(1, math.max(0, S.W - #right - mx)) end
    local key = left .. "\0" .. msg .. (S.messageErr and "\1" or "")
    -- Most keys change only the position: draw just that part, padded to the old width.
    if key == S.prevStatus then
        if right == S.prevRight then return end
        local w = math.max(#right, #S.prevRight)
        local x = S.W - w + 1
        if x > #left and (#msg == 0 or x > mx + #msg) then
            setColor(UI.statusFg, UI.statusBg)
            gpu.set(x, S.H, string.rep(" ", w - #right) .. right)
            S.prevRight = right
            return
        end
    end
    setColor(UI.statusFg, UI.statusBg)
    gpu.fill(1, S.H, S.W, 1, " ")
    gpu.set(1, S.H, left)
    if #msg > 0 then
        if S.messageErr then setColor(UI.errFg, UI.errBg) end
        gpu.set(mx, S.H, msg)
        setColor(UI.statusFg, UI.statusBg)
    end
    if S.W - #right + 1 > #left then gpu.set(S.W - #right + 1, S.H, right) end
    S.prevStatus, S.prevRight = key, right
end

-- -- Main render ---------------------------------------------------------------

function M.render()
    local edit = require("vim.edit")
    S.W, S.H = gpu.getResolution()
    S.textH = S.H - 1
    if S.mode == "view" then
        require("vim.view").draw(gpu)
        invalidateColorCache()
        S.prevMode, S.prevStatus = "view", nil
        term.setCursor(1, S.H)
        return
    end
    edit.adjustScroll()

    local nw = cfg.numWidth()
    local tw = S.W - nw
    local synType = syn.detectSyntax()

    local delta = S.scrollY - S.prevScrollY
    local first = S.prevScrollY < 0
    local modeChanged = S.mode ~= S.prevMode
    local xChanged = S.scrollX ~= S.prevScrollX
    local cdF = S.dirtyFrom

    if S.bufDirty then syn.buildMlCache(synType) end
    local cdTo = S.dirtyTo -- last buf line re-tokenised (set by buildMlCache)

    -- The pattern whose matches are highlighted; a change redraws every row.
    local hl = cfg.cfg.hlSearch and not S.hlHidden and S.lastSearch or false
    if hl == "" then hl = false end
    local full = nw ~= S.prevNw
        or first
        or modeChanged
        or hl ~= S.prevHl
        or math.abs(delta) >= S.textH
        or (xChanged and delta ~= 0)
        or math.abs(S.scrollX - S.prevScrollX) >= tw

    local function rowList(d)
        local list = {}
        for row = 1, S.textH do
            if d[row] then list[#list + 1] = row end
        end
        return list
    end
    local function addDirty(d, r)
        if r >= 1 and r <= S.textH then d[r] = true end
    end
    local function markVisDirty(d)
        if S.mode ~= "visual" then return end
        local loOld = math.min(S.vy, S.prevCy)
        local loNew = math.min(S.vy, S.cy)
        local hiOld = math.max(S.vy, S.prevCy)
        local hiNew = math.max(S.vy, S.cy)
        local loMin = math.min(loOld, loNew) - S.scrollY
        local loMax = math.max(loOld, loNew) - S.scrollY
        local hiMin = math.min(hiOld, hiNew) - S.scrollY
        local hiMax = math.max(hiOld, hiNew) - S.scrollY
        for r = math.max(1, loMin), math.min(S.textH, loMax) do
            d[r] = true
        end
        for r = math.max(1, hiMin), math.min(S.textH, hiMax) do
            d[r] = true
        end
    end
    local function markBufRows(d)
        if not S.bufDirty then return end
        local rFrom = math.max(1, cdF - S.scrollY)
        local rTo = math.min(S.textH, cdTo - S.scrollY)
        for r = rFrom, rTo do
            d[r] = true
        end
    end

    if full then
        local rows = {}
        for row = 1, S.textH do
            if row + S.scrollY <= #S.buf then drawLineNum(row, row + S.scrollY, nw) end
            rows[row] = row
        end
        drawRows(rows, nw, S.scrollX + 1, S.scrollX + tw, synType, true, hl)
    elseif delta ~= 0 then
        local abs = math.abs(delta)
        local down = delta > 0
        -- Relative numbers stay in place: they depend on the screen row, not the line.
        local x0 = cfg.cfg.relativeNums and nw + 1 or 1
        gpu.copy(x0, down and 1 + abs or 1, S.W - x0 + 1, S.textH - abs, 0, down and -abs or abs)
        invalidateColorCache()

        local dirty = {}
        local newLo = down and S.textH - abs + 1 or 1
        local newHi = down and S.textH or abs
        for row = newLo, newHi do
            dirty[row] = true
        end
        addDirty(dirty, S.prevCy - S.scrollY)
        addDirty(dirty, S.cy - S.scrollY)
        markBufRows(dirty)
        markVisDirty(dirty)

        if cfg.cfg.relativeNums then
            shiftGutter(nw, (S.cy - S.scrollY) - (S.prevCy - S.prevScrollY))
        else
            for row = newLo, newHi do
                local br = row + S.scrollY
                if br <= #S.buf then drawLineNum(row, br, nw) end
            end
            drawLineNum(S.prevCy - S.scrollY, S.prevCy, nw)
            drawLineNum(S.cy - S.scrollY, S.cy, nw)
        end

        drawRows(rowList(dirty), nw, S.scrollX + 1, S.scrollX + tw, synType, true, hl)
    elseif xChanged then
        local deltaX = S.scrollX - S.prevScrollX
        local absX = math.abs(deltaX)
        local right = deltaX > 0
        gpu.copy(nw + 1, 1, tw - absX, S.textH, right and -absX or absX, 0)
        invalidateColorCache()

        local stripFrom = right and (S.scrollX + tw - absX + 1) or (S.scrollX + 1)
        local stripTo = right and (S.scrollX + tw) or (S.scrollX + absX)

        local dirty = {}
        addDirty(dirty, S.cy - S.scrollY)
        if S.prevCy ~= S.cy then addDirty(dirty, S.prevCy - S.scrollY) end
        markBufRows(dirty)
        markVisDirty(dirty)

        if cfg.cfg.relativeNums and S.prevCy ~= S.cy then
            shiftGutter(nw, S.cy - S.prevCy)
        elseif S.prevCy ~= S.cy then
            drawLineNum(S.prevCy - S.scrollY, S.prevCy, nw)
            drawLineNum(S.cy - S.scrollY, S.cy, nw)
        end

        local strip = {}
        for row = 1, S.textH do
            if not dirty[row] then strip[#strip + 1] = row end
        end
        drawRows(rowList(dirty), nw, S.scrollX + 1, S.scrollX + tw, synType, true, hl)
        drawRows(strip, nw, stripFrom, stripTo, synType, false, hl)
    else
        local dirty = {}
        addDirty(dirty, S.cy - S.scrollY)
        if S.prevCy ~= S.cy then addDirty(dirty, S.prevCy - S.scrollY) end
        markBufRows(dirty)
        markVisDirty(dirty)
        moveRows(dirty, nw, tw, synType)

        if cfg.cfg.relativeNums and S.prevCy ~= S.cy then
            shiftGutter(nw, S.cy - S.prevCy)
        elseif S.prevCy ~= S.cy then
            drawLineNum(S.prevCy - S.scrollY, S.prevCy, nw)
            drawLineNum(S.cy - S.scrollY, S.cy, nw)
        end

        drawRows(rowList(dirty), nw, S.scrollX + 1, S.scrollX + tw, synType, true, hl)
    end

    -- Rows that were past the end of the buffer ("~" over the gutter) and hold lines now.
    if not full and #S.buf > S.prevBufLen then
        redrawGutter(
            nw,
            math.max(1, S.prevBufLen + 1 - S.scrollY),
            math.min(S.textH, #S.buf - S.scrollY)
        )
    end

    if full or S.mode == "command" or S.mode == "search" then S.prevStatus = nil end
    if S.mode == "command" then
        setColor(UI.cmdFg, UI.cmdBg)
        gpu.fill(1, S.H, S.W, 1, " ")
        gpu.set(1, S.H, ":" .. S.cmdline)
    elseif S.mode == "search" then
        setColor(UI.cmdFg, UI.cmdBg)
        gpu.fill(1, S.H, S.W, 1, " ")
        gpu.set(1, S.H, S.searchDir .. S.cmdline)
    else
        drawStatusBar(synType)
    end

    if S.mode == "command" or S.mode == "search" then
        term.setCursor(2 + #S.cmdline, S.H)
    else
        term.setCursor(nw + S.cx - S.scrollX, S.cy - S.scrollY)
    end

    S.prevScrollY = S.scrollY
    S.prevScrollX = S.scrollX
    S.prevCy = S.cy
    S.prevNw = nw
    S.prevMode = S.mode
    S.prevBufLen = #S.buf
    S.prevSyn = synType
    S.prevHl = hl
    recordRows()
    S.bufDirty = false
    S.dirtyTo = 0
end

return M
