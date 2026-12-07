-- Checks for what Neovim cannot be the oracle of: openvim's own pages, plugins, file-type
-- tools, IPC. Each check plays keys in the harness and asserts on the result.
-- check(name, function(t) ... end); t.play(lines, keys, filename) returns the harness result
-- (lines, row, col, mode, message, state, screen); t.eq(got, want, what); t.has(screen, text).
local harness = require("harness")

local list = {}
local function check(name, fn) list[#list + 1] = { name = name, fn = fn } end

local t = {}
function t.play(lines, keys, filename)
    local st, err = harness.play(lines, keys, filename or "check.txt")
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
    error(("%s: no %q on the screen:\n%s"):format(what or "screen", text, table.concat(screen, "\n")), 2)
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
    local st = t.play({ "abc" }, ":set nonu<CR>:set ts=4<CR>:set hls!<CR>:set scrollOff=2 cc=100<CR>")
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

return list
