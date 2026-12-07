-- JSON tools (a filetype plugin, spec/decisions/0004-plugins.md): highlighting, :JsonCheck,
-- :JsonFormat [indent] and :JsonMinify. The parser keeps strings and numbers as written and
-- objects in their key order, so formatting changes only the white space.
return function(api)
    local SYN = api.colors

    -- -- Parser -------------------------------------------------------------------------
    -- A value is { kind = "object", keys, vals } | { kind = "array", items } | { raw = text }.
    -- Errors are { at = offset, msg } thrown with error().

    local function fail(at, msg) error({ at = at, msg = msg }, 0) end

    local function skip(s, i) return s:find("[^ \t\r\n]", i) or #s + 1 end

    local value -- defined below

    local function str(s, i)
        local j = i + 1
        while true do
            local k = s:find('["\\\n]', j)
            if not k or s:sub(k, k) == "\n" then fail(i, "unterminated string") end
            if s:sub(k, k) == '"' then return { raw = s:sub(i, k) }, k + 1 end
            j = k + 2
        end
    end

    local function list(s, i, close, item)
        i = skip(s, i + 1)
        if s:sub(i, i) == close then return i + 1 end
        while true do
            i = item(s, i)
            i = skip(s, i)
            local c = s:sub(i, i)
            if c == close then return i + 1 end
            if c ~= "," then fail(i, "expected ',' or '" .. close .. "'") end
            i = skip(s, i + 1)
        end
    end

    function value(s, i)
        local c = s:sub(i, i)
        if c == "{" then
            local obj = { kind = "object", keys = {}, vals = {} }
            local stop = list(s, i, "}", function(s2, j)
                if s2:sub(j, j) ~= '"' then fail(j, "expected a key") end
                local key, after = str(s2, j)
                after = skip(s2, after)
                if s2:sub(after, after) ~= ":" then fail(after, "expected ':'") end
                local v, next = value(s2, skip(s2, after + 1))
                obj.keys[#obj.keys + 1], obj.vals[#obj.vals + 1] = key.raw, v
                return next
            end)
            return obj, stop
        elseif c == "[" then
            local arr = { kind = "array", items = {} }
            local stop = list(s, i, "]", function(s2, j)
                local v, next = value(s2, j)
                arr.items[#arr.items + 1] = v
                return next
            end)
            return arr, stop
        elseif c == '"' then
            return str(s, i)
        end
        local num = s:match("^-?%d+", i)
        if num then
            local j = i + #num
            local frac = s:match("^%.%d+", j)
            if frac then j = j + #frac end
            local exp = s:match("^[eE][+-]?%d+", j)
            if exp then j = j + #exp end
            return { raw = s:sub(i, j - 1) }, j
        end
        for _, word in ipairs({ "true", "false", "null" }) do
            if s:sub(i, i + #word - 1) == word then return { raw = word }, i + #word end
        end
        fail(i, "expected a value")
    end

    -- Parses the lines; returns the value, or nil, row, col, message.
    local function parse(lines)
        local s = table.concat(lines, "\n")
        local ok, v, stop = pcall(function()
            local val, j = value(s, skip(s, 1))
            j = skip(s, j)
            if j <= #s then fail(j, "text after the end") end
            return val, j
        end)
        if ok then return v end
        if type(v) ~= "table" then error(v, 0) end
        local before = s:sub(1, v.at - 1)
        local row = select(2, before:gsub("\n", "")) + 1
        local col = v.at - (before:match(".*()\n") or 0)
        return nil, row, col, v.msg
    end

    -- -- Writer -----------------------------------------------------------------------

    -- Appends the text of v to out (a list of lines); pad: indent string, nil for one line.
    local function write(v, out, pad, depth)
        local function emit(text) out[#out] = out[#out] .. text end
        if v.raw then return emit(v.raw) end
        local items = v.kind == "array" and v.items or v.vals
        local open, close = v.kind == "array" and "[" or "{", v.kind == "array" and "]" or "}"
        if #items == 0 then return emit(open .. close) end
        emit(open)
        for n, item in ipairs(items) do
            if pad then out[#out + 1] = pad:rep(depth + 1) end
            if v.kind == "object" then emit(v.keys[n] .. (pad and ": " or ":")) end
            write(item, out, pad, depth + 1)
            if n < #items then emit(",") end
        end
        if pad then out[#out + 1] = pad:rep(depth) end
        emit(close)
    end

    -- Parses lines line1..line2, or reports the error and moves to it.
    local function parsed(line1, line2)
        local v, row, col, msg = parse(api.lines(line1, line2))
        if v then return v end
        api.setCursor(line1 + row - 1, col)
        api.message(("JSON error at %d:%d: %s"):format(line1 + row - 1, col, msg), true)
    end

    local function range(line1, line2, hadRange)
        if hadRange then return line1, line2 end
        return 1, #api.state.buf
    end

    api.command("JsonCheck", function(_, l1, l2, _, hadRange)
        l1, l2 = range(l1, l2, hadRange)
        if parsed(l1, l2) then api.message("JSON is valid") end
    end, "check the JSON, go to the first error")

    api.command("JsonFormat", function(args, l1, l2, _, hadRange)
        l1, l2 = range(l1, l2, hadRange)
        local v = parsed(l1, l2)
        if not v then return end
        local out = { "" }
        write(v, out, string.rep(" ", tonumber(args) or api.config.tabWidth), 0)
        api.setLines(l1, l2, out)
        api.message(("%d lines"):format(#out))
    end, "pretty-print the JSON ([indent])")

    api.command("JsonMinify", function(_, l1, l2, _, hadRange)
        l1, l2 = range(l1, l2, hadRange)
        local v = parsed(l1, l2)
        if not v then return end
        local out = { "" }
        write(v, out, nil, 0)
        api.setLines(l1, l2, out)
    end, "write the JSON on one line")

    -- -- Highlighting -----------------------------------------------------------------
    -- Keys, strings, numbers and true/false/null; one line at a time (no state).
    api.syntax("json", function(line)
        local segs, i = {}, 1
        while true do
            i = line:find('[%-%d"tfn]', i)
            if not i then break end
            local c = line:sub(i, i)
            local e, color
            if c == '"' then
                local j = i + 1
                while true do
                    local k = line:find('["\\]', j)
                    if not k then
                        e = #line
                        break
                    end
                    if line:sub(k, k) == '"' then
                        e = k
                        break
                    end
                    j = k + 2
                end
                color = line:find("^%s*:", e + 1) and SYN.keyword or SYN.string
            elseif c:match("[%-%d]") then
                e = (select(2, line:find("^-?[%d%.eE+%-]+", i))) or i
                color = SYN.number
            else
                local word = line:match("^%a+", i)
                e = i + #word - 1
                if word == "true" or word == "false" or word == "null" then color = SYN.builtin end
            end
            if color then segs[#segs + 1] = { col = i, text = line:sub(i, e), color = color } end
            i = e + 1
        end
        return segs, nil
    end, true)
end
