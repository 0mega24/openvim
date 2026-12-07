-- Syntax highlighting: tokenizers by file type (tokenizers[ft]), the file type of a file
-- name, and the state at the start of each line (S.mlCache).
local S = require("vim.state")
local M = {}

M.SYN = {
    normal = 0xd4d4d4,
    keyword = 0x569cd6,
    string = 0xce9178,
    comment = 0x6a9955,
    number = 0xb5cea8,
    func = 0xdcdcaa,
    builtin = 0x4ec9b0,
    ocapi = 0x4fc1e8,
}

local function mkset(s)
    local t = {}
    for w in s:gmatch("%S+") do
        t[w] = true
    end
    return t
end

local luaKeywords = mkset(
    "and break do else elseif end false for function goto "
        .. "if in local nil not or repeat return then true until while"
)
local luaBuiltins = mkset(
    "print require ipairs pairs type tostring tonumber error assert "
        .. "pcall xpcall select unpack rawget rawset setmetatable getmetatable "
        .. "rawequal rawlen next math string table io os coroutine"
)
local ocApis = mkset(
    "component computer robot sides colors keyboard term event "
        .. "filesystem internet serialization text unicode thread process "
        .. "shell rc uuid buffer gpu screen modem redstone crafting "
        .. "inventory_controller tank_controller navigation geolyzer hologram "
        .. "experience tractor_beam chunkloader data debug leash sign transaction"
)

do
    local ok, comp = pcall(require, "component")
    if ok then
        for name in comp.list() do
            ocApis[name] = true
        end
    end
end

-- File type by extension; plugins add more (api.filetype).
M.EXT =
    { lua = "lua", json = "json", csv = "csv", tsv = "csv", md = "markdown", markdown = "markdown" }

-- Highlighters by file type: tokenizer(line, state) -> segments, next state. Filetype plugins
-- add theirs; stateless ones keep no state from line to line.
M.tokenizers = {}
M.stateless = {}

-- The buffer's file type: :set syntax= (or filetype=) wins, then the extension.
function M.detectSyntax()
    local cfg = require("vim.config").cfg
    local ft = cfg.syntax
    if not ft then
        local ext = S.filename and S.filename:match("%.([%w]+)$")
        ft = ext and M.EXT[ext:lower()] or "text"
    end
    S.filetype = ft
    return ft
end

function M.tokenizeLua(line, ml)
    local segs = {}
    local i, len = 1, #line
    local SYN = M.SYN

    local function push(s, e, color)
        if s <= e then segs[#segs + 1] = { col = s, text = line:sub(s, e), color = color } end
    end

    if ml == "comment" or ml == "string" then
        local color = (ml == "comment") and SYN.comment or SYN.string
        local e = line:find("]]", 1, true)
        if e then
            push(1, e + 1, color)
            i = e + 2
            ml = nil
        else
            push(1, len, color)
            return segs, ml
        end
    end

    -- Only coloured tokens become segments: the renderer draws the line in SYN.normal first.
    local normal = SYN.normal
    while true do
        i = line:find("[%-\"'%[%w_%.]", i) -- the next character a token can start with
        if not i then break end
        local ch = line:sub(i, i)
        if ch == "-" then
            if line:sub(i + 1, i + 1) ~= "-" then
                i = i + 1
            elseif line:sub(i + 2, i + 3) == "[[" then
                local e = line:find("]]", i + 4, true)
                if e then
                    push(i, e + 1, SYN.comment)
                    i = e + 2
                else
                    push(i, len, SYN.comment)
                    return segs, "comment"
                end
            else
                push(i, len, SYN.comment)
                return segs, ml
            end
        elseif ch == '"' or ch == "'" then
            local j, stop = i + 1, "[\\" .. ch .. "]"
            while true do
                local k = line:find(stop, j)
                if not k then
                    j = len + 1
                    break
                end
                if line:sub(k, k) == "\\" then
                    j = k + 2
                else
                    j = k + 1
                    break
                end
            end
            if j > len + 1 then j = len + 1 end
            push(i, j - 1, SYN.string)
            i = j
        elseif ch == "[" then
            if line:sub(i + 1, i + 1) ~= "[" then
                i = i + 1
            else
                local e = line:find("]]", i + 2, true)
                if e then
                    push(i, e + 1, SYN.string)
                    i = e + 2
                else
                    push(i, len, SYN.string)
                    return segs, "string"
                end
            end
        elseif ch:match("%d") or (ch == "." and line:sub(i + 1, i + 1):match("%d")) then
            local j
            if line:sub(i, i + 1):match("^0[xX]") then
                j = (select(2, line:find("^[%da-fA-F_]*", i + 2))) + 1
            else
                j = (select(2, line:find("^[%d%.eE_]*", i))) + 1
                if line:sub(j - 1, j - 1):match("[eE]") and line:sub(j, j):match("[%+%-]") then
                    j = (select(2, line:find("^%d*", j + 1))) + 1
                end
            end
            push(i, j - 1, SYN.number)
            i = j
        elseif ch == "." then
            i = i + 1
        else
            local j = (select(2, line:find("^[%w_]*", i))) + 1
            local word = line:sub(i, j - 1)
            local color = luaKeywords[word] and SYN.keyword
                or luaBuiltins[word] and SYN.builtin
                or ocApis[word] and SYN.ocapi
                or (line:sub(j, j) == "(") and SYN.func
                or normal
            if color ~= normal then push(i, j - 1, color) end
            i = j
        end
    end
    return segs, ml
end

-- toEnd=false means only this line changed (char insert/delete).
-- toEnd=nil/true means lines shifted below (line insert/delete).
function M.markBufDirty(from, toEnd)
    from = from or 1
    if from < S.dirtyFrom then S.dirtyFrom = from end
    if toEnd == false then
        if from > S.dirtyTo then S.dirtyTo = from end
    else
        S.dirtyTo = math.huge
    end
    S.bufDirty = true
end

-- Highlight segments of one line, tokenised when it is drawn: caching them for every line
-- of a file cost megabytes (OC machines have about 2 MB).
function M.segments(row)
    local tok = M.tokenizers[S.filetype]
    if not tok then return {} end
    return (tok(S.buf[row] or "", S.mlCache[row]))
end

-- Keeps mlCache: the multi-line comment/string state at the start of each line.
function M.buildMlCache(syn)
    local tok = M.tokenizers[syn]
    if not tok or M.stateless[syn] then
        S.mlCache = {}
        S.dirtyFrom = 1
        return
    end
    if S.dirtyFrom > #S.buf then return end
    local isLua = syn == "lua"
    local start = S.dirtyFrom
    local ml = start > 1 and S.mlCache[start] or nil
    local lastI = start
    for i = start, #S.buf do
        lastI = i
        S.mlCache[i] = ml
        -- Only [[ starts a multi-line comment or string and only ]] ends one: a line with
        -- neither keeps the state, with no need to tokenise it.
        local line, nextMl = S.buf[i] or "", ml
        if not isLua or line:find(ml and "]]" or "[[", 1, true) then
            nextMl = select(2, tok(line, ml))
        end
        if start > 1 and nextMl == S.mlCache[i + 1] then break end
        ml = nextMl
    end
    if lastI > S.dirtyTo then S.dirtyTo = lastI end
    S.dirtyFrom = #S.buf + 1
end

M.tokenizers.lua = M.tokenizeLua

return M
