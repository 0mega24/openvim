-- Key help: the lists :help, :map and :set show in a view, and the hint for a key that waits
-- for more keys (the status bar shows it). Loaded only when one of them is asked for.
local S = require("vim.state")
local cfg = require("vim.config")

local M = {}

local SYN = require("vim.syntax").SYN

-- Built-in keys, by section: { keys, what they do }. docs/keys.md has the full tables.
local KEYS = {
    {
        "Move",
        {
            { "h j k l", "left, down, up, right" },
            { "w b e  W B E  ge", "words and WORDS" },
            { "0 ^ $", "line start, first non-blank, line end" },
            { "gg G  {n}G", "first, last, line n" },
            { "f t F T {c}  ; ,", "to a character on the line, repeat" },
            { "%", "matching bracket" },
            { "{ }", "paragraph" },
            { "H M L", "top, middle, bottom of the screen" },
            { "Ctrl+d Ctrl+u  Ctrl+f Ctrl+b", "half page, page" },
            { "zt zz zb", "scroll the line to top, middle, bottom" },
        },
    },
    {
        "Edit",
        {
            { "i a I A o O", "insert before, after, line start, line end, new line" },
            { "x X  s S  r{c}  R", "delete char, substitute, replace" },
            { "d c y {motion}", "delete, change, yank (dd cc yy: lines)" },
            { "> < {motion}", "indent, dedent" },
            { "g~ gu gU {motion}  ~", "case" },
            { "p P", "put after, before" },
            { "J gJ", "join lines" },
            { "Ctrl+a Ctrl+x", "add to number" },
            { "u Ctrl+r U", "undo, redo, undo line" },
            { ".", "repeat the last change" },
        },
    },
    {
        "Text objects (after d c y v)",
        {
            { "iw aw iW aW", "word, WORD" },
            { "i\" a\" i' a'", "quoted string" },
            { "i( a( i{ a{ i[ a[ i< a<", "brackets" },
            { "ip ap", "paragraph" },
        },
    },
    {
        "Visual",
        {
            { "v V Ctrl+v", "characters, lines, block" },
            { "gv  o", "reselect, other end" },
            { "I A (block)", "insert or append on every line" },
        },
    },
    {
        "Search, marks, registers, macros",
        {
            { "/ ? n N * #", "search; :noh hides the highlight" },
            { "m{a-z}  '{a-z}  `{a-z}", "set mark, jump" },
            { '"{a-z}  "0 "1-9 "- "_', "registers" },
            { "q{a-z} ... q  @{a-z} @@", "record, play a macro" },
        },
    },
    {
        "Commands",
        {
            { ":w :q :wq :x :q! :e {file}", "write, quit, edit" },
            { ":s/a/b/g  :%s  :g/pat/cmd", "substitute, global" },
            { ":d :y :m :t :j :> :< :sort :norm", "line commands with ranges" },
            { ":map :noremap :unmap (n v i)", "mappings; :map alone lists them" },
            { ":set {option}  :set alone", "settings; :set alone lists them" },
            { ":help", "this page" },
            { "Ctrl+l", "redraw" },
        },
    },
}

local function pad(s, n) return s .. string.rep(" ", math.max(1, n - #s)) end

local function section(lines, title)
    if #lines > 0 then lines[#lines + 1] = "" end
    lines[#lines + 1] = { { title, SYN.keyword } }
end

local function mappingLines(lines)
    local any = false
    for _, mode in ipairs({ "n", "v", "i" }) do
        local names = {}
        for lhs, entry in pairs(S.maps[mode]) do
            if not entry.ft or entry.ft == S.filetype then names[#names + 1] = lhs end
        end
        table.sort(names)
        for _, lhs in ipairs(names) do
            local e = S.maps[mode][lhs]
            local rhs = e.fn and ("(" .. (e.desc or "plugin") .. ")") or table.concat(e.rhs)
            lines[#lines + 1] = {
                { "  " .. mode .. " " },
                { pad(lhs, 14), SYN.func },
                { (e.noremap and "* " or "  ") .. rhs .. (e.ft and ("  [" .. e.ft .. "]") or "") },
            }
            any = true
        end
    end
    if not any then
        lines[#lines + 1] = "  (none: add them in /home/.vimrc, e.g. nnoremap <leader>w :w<CR>)"
    end
end

local function settingLines(lines)
    local names = {}
    for k in pairs(cfg.cfg) do
        names[#names + 1] = k
    end
    table.sort(names)
    for _, k in ipairs(names) do
        lines[#lines + 1] = { { "  " }, { pad(k, 14), SYN.func }, { tostring(cfg.cfg[k]) } }
    end
    lines[#lines + 1] =
        "  :set {name}={value} changes one (also the Vim names: nu rnu cul hls tm ts...)"
end

local function commandLines(lines)
    local names = {}
    for name in pairs(S.userCommands) do
        names[#names + 1] = name
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local c = S.userCommands[name]
        lines[#lines + 1] = { { "  " }, { pad(":" .. name, 16), SYN.func }, { c.desc or "" } }
    end
end

-- :help: keys, then the mappings, plugin commands and settings of this editor.
function M.keys()
    local lines = {}
    for _, sec in ipairs(KEYS) do
        section(lines, sec[1])
        for _, k in ipairs(sec[2]) do
            lines[#lines + 1] = { { "  " }, { pad(k[1], 32), SYN.func }, { k[2] } }
        end
    end
    section(lines, "Mappings (leader: " .. (S.leader == " " and "space" or S.leader) .. ")")
    mappingLines(lines)
    if next(S.userCommands) then
        section(lines, "Plugin commands")
        commandLines(lines)
    end
    section(lines, "Settings")
    settingLines(lines)
    require("vim.view").open({ title = "openvim keys", lines = lines })
end

function M.mappings()
    local lines = {}
    section(lines, "Mappings (* noremap)")
    mappingLines(lines)
    require("vim.view").open({ title = "mappings", lines = lines })
end

function M.settings()
    local lines = {}
    section(lines, "Settings")
    settingLines(lines)
    require("vim.view").open({ title = "settings", lines = lines })
end

-- What may follow a key that waits for more (which-key), for the status bar.
local NEXT = {
    g = "gg top  gJ join  gv reselect  gI insert col 1  g~ gu gU case  ge back to word end",
    z = "zt top  zz middle  zb bottom",
    d = "{motion} or d (line), i/a + object",
    c = "{motion} or c (line), i/a + object",
    y = "{motion} or y (line), i/a + object",
    [">"] = "{motion} or > (line)",
    ["<"] = "{motion} or < (line)",
    ['"'] = 'register: a-z A-Z (append) 0-9 - _ "',
    m = "mark name a-z",
    ["'"] = "mark: a-z < >",
    ["`"] = "mark: a-z < >",
    q = "register to record into a-z",
    ["@"] = "register to play a-z, @ last",
    f = "character to find",
    t = "character to stop before",
    F = "character to find back",
    T = "character to stop after",
    r = "replacing character",
    i = "object: w W \" ' ( { [ < p",
    a = "object: w W \" ' ( { [ < p",
    Z = "ZZ write and quit  ZQ quit",
}

function M.hint(keys)
    local last = keys[#keys]
    if not last then return nil end
    local before = keys[#keys - 1]
    if before == "i" or before == "a" or before == '"' then return nil end
    return NEXT[last]
end

return M
