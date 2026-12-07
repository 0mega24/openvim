-- Key input: turns key_down events into tokens and sends each token to the current mode.
-- A token is one printable character, or a name: <CR> <BS> <Tab> <Esc> <Del> <Up> <Down>
-- <Left> <Right> <Home> <End> <PageUp> <PageDown>, or <C-x> for Ctrl+letter.
-- Macros and dot repeat record tokens and play them back through feed().
local S = require("vim.state")
local keyboard = require("keyboard")

local unicode_ok, unicode = pcall(require, "unicode")

local M = {}

local named -- key code -> token; built on first use, when keyboard.keys is loaded

local function namedKeys()
    if not named then
        local k = keyboard.keys
        named = {
            [k.enter] = "<CR>",
            [k.back] = "<BS>",
            [k.tab] = "<Tab>",
            [k.delete] = "<Del>",
            [k.up] = "<Up>",
            [k.down] = "<Down>",
            [k.left] = "<Left>",
            [k.right] = "<Right>",
            [k.home] = "<Home>",
            [k["end"]] = "<End>",
            [k.pageUp] = "<PageUp>",
            [k.pageDown] = "<PageDown>",
        }
    end
    return named
end

-- Returns the token for a key_down event, or nil for a key openvim does not use.
function M.token(char, code)
    if keyboard.isControlDown() then
        -- Ctrl+[ is Esc: Minecraft takes the Esc key.
        if code == keyboard.keys.lbracket then return "<Esc>" end
        if type(char) == "number" and char >= 1 and char <= 26 then
            return "<C-" .. string.char(char + 96) .. ">"
        end
    end
    local name = namedKeys()[code]
    if name then return name end
    if type(char) ~= "number" or char < 32 then return nil end
    if char > 127 and unicode_ok then return unicode.char(char) end
    if char > 127 then return nil end
    return string.char(char)
end

-- Sends one token to the current mode, with no mapping. The insert part of a dot repeat
-- is captured here, because every key of every mode passes through.
local function dispatch(tok)
    local wasInsert = S.mode == "insert"
    local mode = S.mode
    if mode == "normal" then
        require("vim.normal").key(tok)
    elseif mode == "insert" then
        require("vim.insert").key(tok)
    elseif mode == "visual" then
        require("vim.visual").key(tok)
    elseif mode == "command" then
        require("vim.command").commandKey(tok)
    elseif mode == "search" then
        require("vim.command").searchKey(tok)
    elseif mode == "view" then
        require("vim.view").key(tok)
    end
    -- The keys typed in insert mode belong to the change that started it (for ".").
    if wasInsert and S.dotKeys then
        S.dotKeys[#S.dotKeys + 1] = tok
        if S.mode ~= "insert" then
            S.lastChange.keys = S.dotKeys
            S.dotKeys = nil
        end
    end
end

-- -- Mappings ---------------------------------------------------------------------
-- S.maps[mode][lhs] = { rhs = tokens, noremap = bool, text = "lhs rhs" as typed }, with
-- mode n, v or i and lhs the concatenated tokens. Keys that could start a longer mapping
-- wait in S.mapKeys; the main loop calls M.timeout() when no key comes for 'timeoutlen'.

local MAP_MODE = { normal = "n", visual = "v", insert = "i" }
local MAX_MAP_DEPTH = 50

-- True when normal and visual mode are at the start of a command (only a count and a
-- register typed), where Vim applies normal and visual mappings.
local function atCommandStart()
    local keys, i = S.keys, 1
    if keys[1] == '"' then i = 3 end
    for k = i, #keys do
        if not keys[k]:match("^%d$") then return false end
    end
    return true
end

-- The user's mappings of the mode, and the filetype plugin's ones for this file (they win).
local function currentMaps()
    local m = MAP_MODE[S.mode]
    if not m then return nil end
    local ft = S.ftMaps[S.filetype]
    return S.maps[m], m, ft and ft[m]
end

local function lookup(maps, ftMaps, lhs) return ftMaps and ftMaps[lhs] or maps[lhs] end

local function longer(maps, lhs)
    for key in pairs(maps) do
        if #key > #lhs and key:sub(1, #lhs) == lhs then return true end
    end
    return false
end

local function hasLonger(maps, ftMaps, lhs)
    return longer(maps, lhs) or (ftMaps ~= nil and longer(ftMaps, lhs))
end

local route -- defined below: mapping, then the mode

local function expand(entry)
    if S.mapDepth >= MAX_MAP_DEPTH then error("E223: recursive mapping", 0) end
    S.mapDepth = S.mapDepth + 1
    local ok, err
    if entry.fn then
        ok, err = pcall(entry.fn)
    else
        ok, err = pcall(M.play, entry.rhs, entry.noremap)
    end
    S.mapDepth = S.mapDepth - 1
    if not ok then error(err, 0) end
end

-- Ends a wait: the longest start of the waiting keys that is a mapping runs (or else the
-- first key goes on unmapped), and the keys after it are read again.
local function resolve(maps, ftMaps, waiting)
    local used = 1
    for n = #waiting, 1, -1 do
        local entry = lookup(maps, ftMaps, table.concat(waiting, "", 1, n))
        if entry then
            expand(entry)
            used = n
            break
        end
        if n == 1 then dispatch(waiting[1]) end
    end
    for k = used + 1, #waiting do
        route(waiting[k])
    end
end

-- Applies mappings to tok. Returns true when the mapping layer took the token.
local function mapped(tok)
    local maps, m, ftMaps = currentMaps()
    if not maps or (not next(maps) and not (ftMaps and next(ftMaps))) then return false end
    if #S.mapKeys == 0 and m ~= "i" and not atCommandStart() then return false end
    local waiting = S.mapKeys
    waiting[#waiting + 1] = tok
    local lhs = table.concat(waiting)
    if hasLonger(maps, ftMaps, lhs) then return true end -- wait for more keys or the timeout
    S.mapKeys = {}
    resolve(maps, ftMaps, waiting)
    return true
end

route = function(tok, noremap)
    if noremap or not mapped(tok) then dispatch(tok) end
end

-- No key came for 'timeoutlen' while keys wait for a longer mapping.
function M.timeout()
    local waiting = S.mapKeys
    if #waiting == 0 then return end
    S.mapKeys = {}
    local maps, _, ftMaps = currentMaps()
    resolve(maps or {}, ftMaps, waiting)
end

-- True while keys wait for a longer mapping (the main loop then pulls with a timeout).
function M.waiting() return #S.mapKeys > 0 end

-- Sends one token to the current mode, through the mappings. Macro recording is done
-- here, so a macro holds the keys as typed, before mapping.
function M.feed(tok, noremap)
    if S.recording and S.replay == 0 then
        local rec = S.macroRec
        rec[#rec + 1] = tok
    end
    if S.hooks.key and S.replay == 0 and require("vim.plugin").fire("key", tok, S.mode) then
        return
    end
    route(tok, noremap)
end

-- Plays tokens back (macros, dot repeat, :normal, mappings). Nested plays are not
-- recorded again. noremap: the tokens are not mapped (a :noremap right-hand side).
function M.play(tokens, noremap)
    S.replay = S.replay + 1
    local ok, err = pcall(function()
        for _, tok in ipairs(tokens) do
            M.feed(tok, noremap)
        end
    end)
    S.replay = S.replay - 1
    if not ok then error(err, 0) end
end

-- A paste from the clipboard (Minecraft's clipboard signal). The text goes in as it is, with
-- no autoindent and no mappings, as Neovim's paste does: at the cursor in insert mode, after
-- it in normal mode (one undo step, the cursor on the last character), and the first line
-- into the command line.
function M.paste(text)
    local lines = {}
    text = text:gsub("\r\n?", "\n")
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
    end
    if #lines == 0 then return end
    if S.mode == "command" or S.mode == "search" then
        S.cmdline = S.cmdline .. lines[1]
        return
    end
    if S.mode ~= "insert" and S.mode ~= "normal" then return end
    local edit = require("vim.edit")
    local row, col = S.cy, S.cx
    if S.mode == "normal" then
        S.keys = {}
        edit.snapshot()
        if #S.buf[row] > 0 then col = col + 1 end
    end
    local r, c = edit.insertText(row, col, lines)
    S.cy, S.cx = r, (S.mode == "insert") and c + 1 or math.max(1, c)
    S.modified = true
    require("vim.syntax").markBufDirty(row, #lines == 1 and false or nil)
end

-- Key names in notation, in any case, and the token each one stands for.
local NAMES = {
    cr = "<CR>",
    enter = "<CR>",
    ["return"] = "<CR>",
    esc = "<Esc>",
    bs = "<BS>",
    tab = "<Tab>",
    del = "<Del>",
    up = "<Up>",
    down = "<Down>",
    left = "<Left>",
    right = "<Right>",
    home = "<Home>",
    ["end"] = "<End>",
    pageup = "<PageUp>",
    pagedown = "<PageDown>",
    space = " ",
    lt = "<",
    bar = "|",
    bslash = "\\",
}

-- Splits key notation ("dw", "ifoo<Esc>", "<leader>w", "<c-d>") into tokens, for
-- mappings, :normal and macros kept as text. A <...> that names no key stays as text.
function M.parse(s)
    local out, i = {}, 1
    while i <= #s do
        local name, stop = s:match("^<([%w%-]+)>()", i)
        local lower = name and name:lower()
        if lower and NAMES[lower] then
            out[#out + 1] = NAMES[lower]
            i = stop
        elseif lower and lower:match("^c%-%a$") then
            out[#out + 1] = "<C-" .. lower:sub(3) .. ">"
            i = stop
        elseif lower == "leader" then
            for k = 1, #S.leader do
                out[#out + 1] = S.leader:sub(k, k)
            end
            i = stop
        else
            out[#out + 1] = s:sub(i, i)
            i = i + 1
        end
    end
    return out
end

return M
