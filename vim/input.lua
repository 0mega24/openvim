-- Key input: turns key_down events into tokens and sends each token to the current mode.
-- A token is one printable character, or a name: <CR> <BS> <Tab> <Esc> <Del> <Up> <Down>
-- <Left> <Right> <Home> <End> <PageUp> <PageDown>, or <C-x> for Ctrl+letter.
-- Macros and dot repeat record tokens and play them back through feed().
local S        = require("vim.state")
local keyboard = require("keyboard")

local unicode_ok, unicode = pcall(require, "unicode")

local M = {}

local named -- key code -> token; built on first use, when keyboard.keys is loaded

local function namedKeys()
    if not named then
        local k = keyboard.keys
        named = {
            [k.enter] = "<CR>", [k.back] = "<BS>", [k.tab] = "<Tab>", [k.delete] = "<Del>",
            [k.up] = "<Up>", [k.down] = "<Down>", [k.left] = "<Left>", [k.right] = "<Right>",
            [k.home] = "<Home>", [k["end"]] = "<End>",
            [k.pageUp] = "<PageUp>", [k.pageDown] = "<PageDown>",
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

-- Sends one token to the current mode. Macro recording and the insert part of a dot
-- repeat are captured here, because every key of every mode passes through.
function M.feed(tok)
    if S.recording and S.replay == 0 then
        local rec = S.macroRec
        rec[#rec + 1] = tok
    end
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

-- Plays tokens back (macros, dot repeat, :normal). Nested plays are not recorded again.
function M.play(tokens)
    S.replay = S.replay + 1
    local ok, err = pcall(function()
        for _, tok in ipairs(tokens) do M.feed(tok) end
    end)
    S.replay = S.replay - 1
    if not ok then error(err, 0) end
end

-- Splits key notation ("dw", "ifoo<Esc>") into tokens, for :normal and macros typed as text.
function M.parse(s)
    local out, i = {}, 1
    while i <= #s do
        local name, stop = s:match("^(<[%w%-]+>)()", i)
        if name then
            out[#out + 1] = name
            i = stop
        else
            out[#out + 1] = s:sub(i, i)
            i = i + 1
        end
    end
    return out
end

return M
