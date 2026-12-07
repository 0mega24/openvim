-- CSV tools (a filetype plugin, spec/decisions/0004-plugins.md): a colour per column,
-- :CsvAlign and :CsvShrink, :CsvSort, ]c [c <Tab> to move by field, :CsvColumn.
-- The delimiter (, ; or tab) is the one the first line has most of. Quoted fields may hold
-- the delimiter; a quoted field over more than one line is not supported.
return function(api)
    local SYN = api.colors
    -- SYN field names, read at each draw so that :colorscheme changes them.
    local RAINBOW = { "keyword", "string", "number", "func", "builtin", "comment" }

    -- Fields of line: { s, e } columns of each field (without the delimiter after it).
    local function fields(line, delim)
        local out, i = {}, 1
        while true do
            local e
            if line:sub(i, i) == '"' then
                local j = i + 1
                while true do
                    local q = line:find('"', j, true)
                    if not q then
                        e = #line
                        break
                    end
                    if line:sub(q + 1, q + 1) == '"' then
                        j = q + 2
                    else
                        e = (line:find(delim, q + 1, true) or #line + 1) - 1
                        break
                    end
                end
            else
                e = (line:find(delim, i, true) or #line + 1) - 1
            end
            out[#out + 1] = { i, e }
            if e >= #line then break end
            i = e + 2
        end
        return out
    end

    local function delimiter()
        local first, best, most = api.state.buf[1] or "", ",", 0
        for _, d in ipairs({ ",", ";", "\t" }) do
            local n = #fields(first, d)
            if n > most then
                best, most = d, n
            end
        end
        return best
    end

    local delim = delimiter()
    api.on("open", function() delim = delimiter() end)

    local function cells(line)
        local out = {}
        for _, f in ipairs(fields(line, delim)) do
            out[#out + 1] = line:sub(f[1], f[2])
        end
        return out
    end

    local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

    -- :CsvAlign pads each field to the width of its column; :CsvShrink removes the padding.
    local function rewrite(l1, l2, fn)
        local rows = {}
        for _, line in ipairs(api.lines(l1, l2)) do
            local c = cells(line)
            for i, v in ipairs(c) do
                c[i] = trim(v)
            end
            rows[#rows + 1] = c
        end
        local out = fn(rows)
        api.setLines(l1, l2, out)
    end

    local function range(l1, l2, hadRange)
        if hadRange then return l1, l2 end
        return 1, #api.state.buf
    end

    api.command("CsvAlign", function(_, l1, l2, _, hadRange)
        l1, l2 = range(l1, l2, hadRange)
        rewrite(l1, l2, function(rows)
            local width = {}
            for _, r in ipairs(rows) do
                for i, v in ipairs(r) do
                    width[i] = math.max(width[i] or 0, #v)
                end
            end
            local out = {}
            for n, r in ipairs(rows) do
                for i = 1, #r - 1 do
                    r[i] = r[i] .. string.rep(" ", width[i] - #r[i])
                end
                out[n] = table.concat(r, delim)
            end
            return out
        end)
    end, "pad the columns to one width")

    api.command("CsvShrink", function(_, l1, l2, _, hadRange)
        l1, l2 = range(l1, l2, hadRange)
        rewrite(l1, l2, function(rows)
            local out = {}
            for n, r in ipairs(rows) do
                out[n] = table.concat(r, delim)
            end
            return out
        end)
    end, "remove the padding of :CsvAlign")

    -- :[range]CsvSort {column}: lines 2..$ (the header stays) by that column; ! reverses.
    -- Numbers sort by value when both fields are numbers.
    api.command("CsvSort", function(args, l1, l2, bang, hadRange)
        local col = tonumber(args)
        if not col then return api.message("usage: :CsvSort {column}", true) end
        if not hadRange then
            l1, l2 = 2, #api.state.buf
        end
        if l1 > l2 then return end
        local lines = api.lines(l1, l2)
        local keys = {}
        for _, line in ipairs(lines) do
            local v = trim(cells(line)[col] or ""):gsub('^"(.*)"$', "%1")
            keys[line] = tonumber(v) or v
        end
        table.sort(lines, function(a, b)
            local ka, kb = keys[a], keys[b]
            if type(ka) ~= type(kb) then
                ka, kb = tostring(ka), tostring(kb)
            end
            if bang then return ka > kb end
            return ka < kb
        end)
        api.setLines(l1, l2, lines)
    end, "sort by a column ([!] reverse)")

    -- The field under col, as an index.
    local function fieldAt(f, col)
        for i, fld in ipairs(f) do
            if col <= fld[2] + 1 then return i end
        end
        return #f
    end

    local function moveField(dir)
        local row, col = api.cursor()
        local f = fields(api.state.buf[row], delim)
        local i = math.max(1, math.min(#f, fieldAt(f, col) + dir))
        api.setCursor(row, f[i][1])
    end

    api.map("n", "]c", function() moveField(1) end, "next field")
    api.map("n", "<Tab>", function() moveField(1) end, "next field")
    api.map("n", "[c", function() moveField(-1) end, "previous field")

    api.command("CsvColumn", function()
        local row, col = api.cursor()
        local i = fieldAt(fields(api.state.buf[row], delim), col)
        local head = cells(api.state.buf[1])[i] or ""
        api.message(("column %d: %s"):format(i, trim(head)))
    end, "the column under the cursor and its header")

    -- A colour for each column, in turn; the delimiters stay in the normal colour.
    api.syntax("csv", function(line)
        local segs = {}
        for i, f in ipairs(fields(line, delim)) do
            if f[2] >= f[1] then
                segs[#segs + 1] = {
                    col = f[1],
                    text = line:sub(f[1], f[2]),
                    color = SYN[RAINBOW[(i - 1) % #RAINBOW + 1]],
                }
            end
        end
        return segs, nil
    end, true)
end
