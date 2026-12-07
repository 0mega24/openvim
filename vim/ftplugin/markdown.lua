-- Markdown tools (a filetype plugin, spec/decisions/0004-plugins.md): highlighting, list
-- continuation on Enter, :MdOutline (headings, Enter jumps) and :MdPreview (the text as it
-- reads, on the OC screen).
return function(api)
    local SYN = api.colors
    local BULLET = "\226\128\162" -- U+2022 in UTF-8; OC fonts have it

    local function isFence(line) return line:match("^%s*```") ~= nil end

    -- -- List continuation --------------------------------------------------------------
    -- indent, marker ("-", "*", "+", "3." or "3)") and the text after it, for a list item.
    local function item(line)
        local indent, marker, rest = line:match("^(%s*)([-*+]) (.*)$")
        if not marker then
            indent, marker, rest = line:match("^(%s*)(%d+[.)]) (.*)$")
        end
        return indent, marker, rest
    end

    local function nextMarker(marker, rest)
        local n, close = marker:match("^(%d+)([.)])$")
        local task = rest:match("^%[.%] ") and "[ ] " or ""
        if n then return (tonumber(n) + 1) .. close .. " " .. task end
        return marker .. " " .. task
    end

    api.map("i", "<CR>", function()
        local row, col = api.cursor()
        local line = api.state.buf[row]
        local _, marker, rest = item(line)
        if not marker or col <= #line - #rest then return api.feed("<CR>") end
        local text = rest:gsub("^%[.%] ", "")
        if text:match("^%s*$") and col > #line then
            api.setLine(row, "") -- Enter on an empty item ends the list
            api.setCursor(row, 1)
            return
        end
        api.feed("<CR>" .. nextMarker(marker, rest))
    end, "continue the list")

    -- -- Headings -------------------------------------------------------------------------
    -- { row, level, text } of each heading outside code fences.
    local function headings()
        local out, code = {}, false
        for row, line in ipairs(api.state.buf) do
            if isFence(line) then
                code = not code
            elseif not code then
                local hashes, text = line:match("^(#+)%s+(.-)%s*#*%s*$")
                if hashes and #hashes <= 6 then out[#out + 1] = { row, #hashes, text } end
            end
        end
        return out
    end

    -- SYN field names, read at each draw so that :colorscheme changes them.
    local LEVEL = { "keyword", "func", "builtin", "number", "string", "normal" }

    api.command("MdOutline", function()
        local hs = headings()
        if #hs == 0 then return api.message("no headings") end
        local lines, sel = {}, 1
        local cur = api.cursor()
        for i, h in ipairs(hs) do
            lines[i] = { { string.rep("  ", h[2] - 1) .. h[3], SYN[LEVEL[h[2]]] } }
            if h[1] <= cur then sel = i end
        end
        api.view({
            title = "outline",
            lines = lines,
            sel = sel,
            onEnter = function(i) api.setCursor(hs[i][1], 1) end,
        })
    end, "headings; Enter jumps to one")

    -- -- Preview ----------------------------------------------------------------------------
    -- Inline markup as it reads: links "text (url)", no ** __ * ` around words.
    local function inline(s)
        s = s:gsub("!%[([^%]]*)%]%(([^%)]*)%)", "[image: %1]")
        s = s:gsub("%[([^%]]*)%]%(([^%)]*)%)", "%1 (%2)")
        s = s:gsub("%*%*(.-)%*%*", "%1"):gsub("__(.-)__", "%1")
        s = s:gsub("%*([^%*%s][^%*]-)%*", "%1")
        s = s:gsub("`([^`]*)`", "%1")
        return s
    end

    -- Splits text into lines of at most width; later lines start with hang.
    local function wrap(text, width, first, hang, color, out)
        local line = first
        for word in text:gmatch("%S+") do
            if #line + #word + 1 > width and #line > #hang then
                out[#out + 1] = { { line, color } }
                line = hang
            end
            line = line .. ((line == first or line == hang) and "" or " ") .. word
        end
        out[#out + 1] = { { line, color } }
    end

    local function preview()
        local width = math.max(20, (api.state.W or 80) - 2)
        local out, para, code = {}, {}, false
        local function flush()
            if #para > 0 then wrap(inline(table.concat(para, " ")), width, "", "", nil, out) end
            para = {}
        end
        for _, line in ipairs(api.state.buf) do
            if isFence(line) then
                flush()
                code = not code
            elseif code then
                out[#out + 1] = { { "    " .. line, SYN.string } }
            else
                local hashes, htext = line:match("^(#+)%s+(.-)%s*#*%s*$")
                local indent, marker, rest = item(line)
                local quote = line:match("^%s*>%s?(.*)$")
                if line:match("^%s*$") then
                    flush()
                    if #out > 0 and out[#out][1][1] ~= "" then out[#out + 1] = { { "" } } end
                elseif hashes then
                    flush()
                    local text = inline(htext)
                    out[#out + 1] = { { text, SYN[LEVEL[math.min(#hashes, 6)]] } }
                    if #hashes <= 2 then
                        out[#out + 1] = {
                            { string.rep(#hashes == 1 and "=" or "-", #text), SYN[LEVEL[#hashes]] },
                        }
                    end
                elseif line:match("^%s*[-*_]%s*[-*_]%s*[-*_][-*_%s]*$") then
                    flush()
                    out[#out + 1] = { { string.rep("-", width), SYN.comment } }
                elseif marker then
                    flush()
                    local mark = marker:match("%d") and (marker .. " ") or (BULLET .. " ")
                    wrap(
                        inline(rest),
                        width,
                        indent .. mark,
                        indent .. string.rep(" ", #marker + 1),
                        nil,
                        out
                    )
                elseif quote then
                    flush()
                    wrap(inline(quote), width, "| ", "| ", SYN.comment, out)
                else
                    para[#para + 1] = line:match("^%s*(.-)%s*$")
                end
            end
        end
        flush()
        return out
    end

    api.command(
        "MdPreview",
        function()
            api.view({ title = "preview: " .. (api.filename() or "[No Name]"), lines = preview() })
        end,
        "the text as it reads"
    )

    -- -- Highlighting ---------------------------------------------------------------------
    -- State: "code" inside a ``` fence.
    api.syntax("markdown", function(line, state)
        if isFence(line) then
            return { { col = 1, text = line, color = SYN.string } },
                (state ~= "code") and "code" or nil
        end
        if state == "code" then return { { col = 1, text = line, color = SYN.string } }, state end
        if line:match("^#+%s") then
            return { { col = 1, text = line, color = SYN.keyword } }, nil
        end
        if line:match("^%s*>") then
            return { { col = 1, text = line, color = SYN.comment } }, nil
        end
        local segs = {}
        local _, mstop = line:find("^%s*[-*+] ")
        if not mstop then
            _, mstop = line:find("^%s*%d+[.)] ")
        end
        if mstop then segs[1] = { col = 1, text = line:sub(1, mstop), color = SYN.number } end
        local i = (mstop or 0) + 1
        while true do
            local s, e, color
            local cs, ce = line:find("`[^`]*`", i)
            local bs, be = line:find("%*%*.-%*%*", i)
            local ls, le = line:find("%[[^%]]*%]%([^%)]*%)", i)
            for _, c in ipairs({
                { cs, ce, SYN.string },
                { bs, be, SYN.func },
                { ls, le, SYN.builtin },
            }) do
                if c[1] and (not s or c[1] < s) then
                    s, e, color = c[1], c[2], c[3]
                end
            end
            if not s then break end
            segs[#segs + 1] = { col = s, text = line:sub(s, e), color = color }
            i = e + 1
        end
        return segs, nil
    end)
end
