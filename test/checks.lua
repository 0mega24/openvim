-- Checks for what Neovim cannot be the oracle of: openvim's own pages, plugins, file-type
-- tools, IPC. Each check plays keys in the harness and asserts on the result.
-- check(name, function(t) ... end); t.play(lines, keys, filename) returns the harness result
-- (lines, row, col, mode, message, state, screen); t.eq(got, want, what); t.has(screen, text).
local harness = require("harness")

local list = {}
local function check(name, fn) list[#list + 1] = { name = name, fn = fn } end

local t = {}
function t.play(lines, keys, filename, args)
    local st, err = harness.play(lines, keys, filename or "check.txt", nil, nil, args)
    assert(st, "editor crashed: " .. tostring(err))
    return st
end
function t.eq(got, want, what)
    if got ~= want then
        error(("%s: want %q, got %q"):format(what or "value", tostring(want), tostring(got)), 2)
    end
end
function t.has(screen, text, what)
    for _, line in ipairs(screen) do
        if line:find(text, 1, true) then return end
    end
    error(
        ("%s: no %q on the screen:\n%s"):format(what or "screen", text, table.concat(screen, "\n")),
        2
    )
end

-- -- Key help (openvim-61v.2) ---------------------------------------------------

check(":help opens the key page, q closes it", function()
    local st = t.play({ "abc" }, ":help<CR>")
    t.eq(st.mode, "view", "mode")
    t.has(st.screen, "openvim keys")
    t.has(st.screen, "dd cc yy")
    st = t.play({ "abc" }, ":help<CR>G")
    t.has(st.screen, "Settings")
    st = t.play({ "abc" }, ":help<CR>q")
    t.eq(st.mode, "n", "mode after q")
    t.has(st.screen, "abc")
end)

check(":help lists the user's mappings", function()
    local st = t.play({ "abc" }, ":nnoremap Q dd<CR>:help<CR>G")
    t.has(st.screen, "* dd")
end)

check(":set alone lists the settings", function()
    local st = t.play({ "abc" }, ":set<CR>")
    t.has(st.screen, "tabWidth")
end)

check("a waiting key shows in the status bar with its hint", function()
    local st = t.play({ "abc" }, "2d")
    t.has(st.screen, "2d  text")
    t.has(st.screen, "(line), i/a + object")
    st = t.play({ "abc" }, "g")
    t.has(st.screen, "gg top")
end)

-- -- :set (openvim-61v.3) ------------------------------------------------------------

check(":set takes Vim and config names, no, ! and =", function()
    local st =
        t.play({ "abc" }, ":set nonu<CR>:set ts=4<CR>:set hls!<CR>:set scrollOff=2 cc=100<CR>")
    t.eq(st.cfg.showNumbers, false, "nonu")
    t.eq(st.cfg.tabWidth, 4, "ts=4")
    t.eq(st.cfg.hlSearch, false, "hls!")
    t.eq(st.cfg.scrollOff, 2, "scrollOff=2")
    t.eq(st.cfg.colorColumn, 100, "cc=100")
    st = t.play({ "abc" }, ":set nosuch<CR>")
    t.eq(st.message, "E518: Unknown option: nosuch", "unknown")
    st = t.play({ "abc" }, ":set ts?<CR>")
    t.eq(st.message, "ts=2", "query")
end)

check("openvim --set and --cmd apply on start", function()
    local st = t.play({ "a", "b" }, "", nil, { "--set", "ts=4", "--set", "nonu", "--cmd", ":2" })
    t.eq(st.cfg.tabWidth, 4, "--set ts=4")
    t.eq(st.cfg.showNumbers, false, "--set nonu")
    t.eq(st.row, 2, "--cmd :2 after the file opened")
end)

check("vimctl set and cmd change a running editor", function()
    local st = t.play({ "a", "b" }, "<Signal>openvim_ctl vimctl set tabWidth 4</Signal>")
    t.eq(st.cfg.tabWidth, 4, "set tabWidth 4")
    st = t.play(
        { "a", "b" },
        "<Signal>openvim_ctl vimctl set cc=100</Signal><Signal>openvim_ctl vimctl cmd :2d</Signal>"
    )
    t.eq(st.cfg.colorColumn, 100, "set cc=100")
    t.eq(#st.lines, 1, "cmd :2d")
    st = t.play({ "a" }, "<Signal>openvim_ctl vimctl set nosuch</Signal>")
    t.eq(st.message, "vimctl: E518: Unknown option: nosuch", "error shows")
end)

-- -- Configs from pastebin (openvim-61v.4) -------------------------------------------

local fake = require("fake_oc")
fake.http["https://pastebin.com/raw/abc123"] = '" a shared config\r\nset ts=4\r\nnnoremap Q dd\r\n'

check(":source pastebin:id previews the config and applies it on y", function()
    local st = t.play({ "a", "b" }, ":source pastebin:abc123<CR>")
    t.eq(st.mode, "view", "preview open")
    t.has(st.screen, "nnoremap Q dd")
    t.has(st.screen, "y apply")
    st = t.play({ "a", "b" }, ":source pastebin:abc123<CR>yQ")
    t.eq(st.cfg.tabWidth, 4, "set ts=4 applied")
    t.eq(table.concat(st.lines, "|"), "b", "mapping applied")
    st = t.play({ "a", "b" }, ":source pastebin:abc123<CR>nQ")
    t.eq(st.cfg.tabWidth, 2, "n: not applied")
    t.eq(st.message, "", "Q unmapped")
end)

check("openvim --config pastebin:id previews on start; a missing paste is an error", function()
    local st = t.play({ "a" }, "y", nil, { "--config", "pastebin:abc123" })
    t.eq(st.cfg.tabWidth, 4, "applied")
    st = t.play({ "a" }, ":source pastebin:nope<CR>")
    t.eq(st.message, "pastebin:nope: HTTP 404 https://pastebin.com/raw/nope", "error")
end)

-- -- Status line and colours (openvim-61v.5) -----------------------------------------

check(":set statusline= formats the status bar; %= splits left and right", function()
    local st = t.play({ "a", "b", "c" }, [[j:set stl=%f\ %m%y%=%l/%L\ %c<CR>x]])
    local bar = st.screen[#st.screen]
    t.eq(bar:match("(check.txt %S+)"), "check.txt [+][text]", "left part")
    t.eq(bar:match("(%S+ %S+) $"), "2/3 1", "right part")
end)

check(":colorscheme tier2 uses only the tier 2 palette; unknown names are errors", function()
    local TIER2 = {}
    for _, c in ipairs({
        0xffffff,
        0xffcc33,
        0xcc66cc,
        0x6699ff,
        0xffff33,
        0x33cc33,
        0xff6699,
        0x333333,
        0xcccccc,
        0x336699,
        0x9933cc,
        0x333399,
        0x663300,
        0x336600,
        0xff3333,
        0x000000,
    }) do
        TIER2[("%x"):format(c)] = true
    end
    local st = t.play({ "local x = 1 -- y", "b" }, ":colo tier2<CR>vj", "c.lua")
    for f, b in st.colors:gmatch("%d+:(%x+)/(%x+)") do
        t.eq(TIER2[f] and TIER2[b], true, "colour " .. f .. "/" .. b)
    end
    st = t.play({ "a" }, ":colorscheme nope<CR>")
    t.eq(st.message, "E185: Cannot find color scheme 'nope'", "error")
    st = t.play({ "a" }, ":colo<CR>")
    t.eq(st.message, "default", "current name")
end)

-- -- Side scroll (openvim-xui.2) -------------------------------------------------------

check(
    "sidescroll=0 (default) jumps half a screen; sidescroll=1 moves one column (Neovim)",
    function()
        local long = ("x"):rep(200)
        local st = t.play({ long }, ("l"):rep(77))
        t.eq(st.state.scrollX, 0, "on screen: no scroll")
        local tw = st.state.W - 2 -- a 1-line file has a gutter of 2 columns
        st = t.play({ long }, ("l"):rep(tw))
        t.eq(st.state.scrollX, tw + 1 - math.ceil(tw / 2), "cursor in the middle")
        st = t.play({ long }, ":set ss=1<CR>" .. ("l"):rep(tw))
        t.eq(st.state.scrollX, 1, "one column")
        st = t.play({ long }, "$0")
        t.eq(st.state.scrollX, 0, "back to the start")
    end
)

-- -- Plugins (openvim-flo.1) ---------------------------------------------------------

check("a plugin in /home/.vim/plugin adds an ex command", function()
    local st = t.play({ "one", "two" }, ":Hello world<CR>")
    t.eq(st.message, "hello, world", "message")
    st = t.play({ "one", "two" }, ":%Upper<CR>")
    t.eq(st.lines[1] .. st.lines[2], "ONETWO", "lines")
    st = t.play({ "one", "two" }, ":%Upper<CR>u")
    t.eq(st.lines[1] .. st.lines[2], "onetwo", "undo")
end)

check("a plugin maps a key to a function", function()
    local st = t.play({ "one" }, "<Space>h")
    t.eq(st.message, "hello, mapping", "message")
end)

check("an unknown capital command is an error", function()
    local st = t.play({ "one" }, ":Nope<CR>")
    t.eq(st.message, "E492: Not an editor command: Nope", "message")
end)

-- -- JSON (openvim-flo.2) ------------------------------------------------------------

check(":JsonFormat pretty-prints and keeps key order and text", function()
    local st = t.play(
        { '{"b":1,"a":[true,null,"x\\"y"],"c":{},"d":[] ,"e":-1.5e3}' },
        ":JsonFormat<CR>",
        "f.json"
    )
    t.eq(
        table.concat(st.lines, "\n"),
        table.concat({
            "{",
            '  "b": 1,',
            '  "a": [',
            "    true,",
            "    null,",
            '    "x\\"y"',
            "  ],",
            '  "c": {},',
            '  "d": [],',
            '  "e": -1.5e3',
            "}",
        }, "\n"),
        "formatted"
    )
    st = t.play({ '{"a":[1,2]}' }, ":JsonFormat 4<CR>", "f.json")
    t.eq(st.lines[2], '    "a": [', "indent 4")
end)

check(":JsonMinify writes one line", function()
    local st = t.play({ "{", '  "a": [ 1, 2 ],', '  "b": "x y"', "}" }, ":JsonMinify<CR>", "f.json")
    t.eq(table.concat(st.lines, "|"), '{"a":[1,2],"b":"x y"}', "minified")
end)

check(":JsonCheck finds the error and moves there", function()
    local st = t.play({ "{", '  "a": 1,', '  "b" 2', "}" }, ":JsonCheck<CR>", "f.json")
    t.eq(st.message, "JSON error at 3:7: expected ':'", "message")
    t.eq(st.row .. ":" .. st.col, "3:7", "cursor")
    st = t.play({ '{"a": [1, 2,]}' }, ":JsonCheck<CR>", "f.json")
    t.eq(st.message, "JSON error at 1:13: expected a value", "trailing comma")
    st = t.play({ '{"a": "x' }, ":JsonCheck<CR>", "f.json")
    t.eq(st.message, "JSON error at 1:7: unterminated string", "string")
    st = t.play({ '{"a": 1}' }, ":JsonCheck<CR>", "f.json")
    t.eq(st.message, "JSON is valid", "valid")
    st = t.play({ '{"a": 1} x' }, ":JsonCheck<CR>", "f.json")
    t.eq(st.message, "JSON error at 1:10: text after the end", "trailing text")
end)

check("JSON is highlighted: keys, strings, numbers, literals", function()
    local st = t.play({ '{"key": "val", "n": 12, "t": true}' }, "", "f.json")
    local runs = st.colors:match("\n ([^\n]*)")
    for _, want in ipairs({ "569cd6", "ce9178", "b5cea8", "4ec9b0" }) do
        assert(runs:find(want, 1, true), "colour " .. want .. " missing in " .. runs)
    end
end)

-- -- CSV (openvim-flo.3) -------------------------------------------------------------

check(":CsvAlign pads the columns, :CsvShrink takes it back", function()
    local rows = { "name,qty,price", "apple,3,1.5", '"b, c",12,0.25' }
    local st = t.play(rows, ":CsvAlign<CR>", "f.csv")
    t.eq(table.concat(st.lines, "|"), 'name  ,qty,price|apple ,3  ,1.5|"b, c",12 ,0.25', "aligned")
    st = t.play(rows, ":CsvAlign<CR>:CsvShrink<CR>", "f.csv")
    t.eq(table.concat(st.lines, "|"), table.concat(rows, "|"), "shrunk")
end)

check(":CsvSort sorts by a column below the header, numbers by value", function()
    local rows = { "name,qty", "a,10", "b,9", "c,100" }
    local st = t.play(rows, ":CsvSort 2<CR>", "f.csv")
    t.eq(table.concat(st.lines, "|"), "name,qty|b,9|a,10|c,100", "numeric")
    st = t.play(rows, ":CsvSort! 1<CR>", "f.csv")
    t.eq(table.concat(st.lines, "|"), "name,qty|c,100|b,9|a,10", "reverse")
end)

check("]c and [c move by field, :CsvColumn names it", function()
    local st = t.play({ "id;name;city", '1;"x;y";Oslo' }, "j]c]c", "f.csv")
    t.eq(st.col, 9, "two fields on, past the quoted ;")
    st = t.play({ "id;name;city", '1;"x;y";Oslo' }, "j$[c:CsvColumn<CR>", "f.csv")
    t.eq(st.col, 3, "back one field")
    t.eq(st.message, "column 2: name", "column name")
end)

check("CSV columns are highlighted in turn", function()
    local st = t.play({ "a,b,c" }, "", "f.csv")
    local runs = st.colors:match("\n ([^\n]*)")
    local n = 0
    for _ in runs:gmatch("%d+:%x+/%x+") do
        n = n + 1
    end
    assert(n >= 4, "want a colour per column: " .. runs)
end)

-- -- Markdown (openvim-flo.4) --------------------------------------------------------

check("Enter continues a Markdown list and ends it on an empty item", function()
    local st = t.play({ "" }, "i- one<CR>two<Esc>", "f.md")
    t.eq(table.concat(st.lines, "|"), "- one|- two", "bullets")
    st = t.play({ "" }, "i  9. a<CR>b<Esc>", "f.md")
    t.eq(table.concat(st.lines, "|"), "  9. a|  10. b", "numbers and indent")
    st = t.play({ "" }, "i- [x] c<CR>d<Esc>", "f.md")
    t.eq(table.concat(st.lines, "|"), "- [x] c|- [ ] d", "tasks")
    st = t.play({ "" }, "i- a<CR><CR>text<Esc>", "f.md")
    t.eq(table.concat(st.lines, "|"), "- a|text", "empty item ends the list")
    st = t.play({ "" }, "iplain<CR>x<Esc>", "f.md")
    t.eq(table.concat(st.lines, "|"), "plain|x", "not a list")
end)

check(":MdOutline lists the headings and Enter jumps", function()
    local doc = { "# Title", "text", "```", "# not a heading", "```", "## Part two", "more" }
    local st = t.play(doc, ":MdOutline<CR>", "f.md")
    t.eq(st.mode, "view", "mode")
    t.has(st.screen, "Title")
    t.has(st.screen, "  Part two")
    for _, line in ipairs(st.screen) do
        assert(not line:find("not a heading"), "code fence heading listed")
    end
    st = t.play(doc, ":MdOutline<CR>j<CR>", "f.md")
    t.eq(st.mode, "n", "back")
    t.eq(st.row, 6, "jumped to Part two")
end)

check(":MdPreview renders headings, lists, code and wrapped text", function()
    local doc = {
        "# Big title",
        "",
        "Some **bold** and `code` with a [link](http://x).",
        "",
        "- item one",
        "1. first",
        "",
        "```",
        "local x = 1",
        "```",
        "> quoted",
    }
    local st = t.play(doc, ":MdPreview<CR>", "f.md")
    t.eq(st.mode, "view", "mode")
    t.has(st.screen, "Big title")
    t.has(st.screen, "Some bold and code with a link (http://x).")
    t.has(st.screen, "\226\128\162 item one")
    t.has(st.screen, "1. first")
    t.has(st.screen, "    local x = 1")
    t.has(st.screen, "| quoted")
end)

check("Markdown headings and code are highlighted, fences carry over lines", function()
    local st = t.play({ "# Head", "```", "-- in code", "```" }, "j", "f.md")
    local rows = {}
    for runs in st.colors:gmatch("\n ([^\n]*)") do
        rows[#rows + 1] = runs
    end
    assert(rows[1]:find("569cd6", 1, true), "heading colour: " .. rows[1])
    assert(rows[3]:find("ce9178", 1, true), "code colour: " .. rows[3])
end)

return list
