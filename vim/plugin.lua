-- Plugins (spec/decisions/0004-plugins.md). A plugin is a Lua file that gets the plugin API
-- as its argument (local api = ...). It runs once:
--   /home/.vim/plugin/*.lua           at start
--   /usr/lib/vim/ftplugin/<ft>.lua    the first time a file of type ft opens (shipped ones:
--   /home/.vim/ftplugin/<ft>.lua      json, csv, markdown), then the user's own
-- Filetype plugins load late so that a small machine only holds the code it uses.
local S = require("vim.state")
local syn = require("vim.syntax")

local M = {}

M.USER_DIR = "/home/.vim"

-- The filetype plugins in vim/ftplugin/; a require of a missing one costs a path search.
local SHIPPED = { json = true, csv = true, markdown = true }

local function report(where, err)
    S.message = "plugin " .. where .. ": " .. tostring(err)
    S.messageErr = true
end

-- Runs the handlers of event (open, save, key) with the arguments. A key handler that
-- returns true takes the key.
function M.fire(event, ...)
    local list = S.hooks[event]
    if not list then return false end
    for _, h in ipairs(list) do
        local ok, taken = pcall(h.fn, ...)
        if not ok then
            report(h.where, taken)
        elseif taken == true then
            return true
        end
    end
    return false
end

-- The API a plugin gets. ft: the file type of a filetype plugin (its mappings work only in
-- files of that type), nil for a plugin of /home/.vim/plugin.
function M.api(ft, where)
    local input = require("vim.input")
    local edit = require("vim.edit")
    local api = { state = S, config = require("vim.config").cfg, colors = syn.SYN, filetype = ft }

    -- :Name [args]; fn(args, line1, line2, bang, hadRange). Names start with a capital.
    function api.command(name, fn, desc)
        assert(
            type(name) == "string" and name:match("^%u%w*$"),
            "command names start with a capital"
        )
        S.userCommands[name] = { fn = fn, desc = desc }
    end

    -- mode: "n", "v", "i" or several ("nv"); rhs: keys (as :noremap) or a function.
    function api.map(mode, lhs, rhs, desc)
        local key = table.concat(input.parse(lhs))
        local entry = { noremap = true, desc = desc, text = lhs }
        if type(rhs) == "function" then
            entry.fn = rhs
        else
            entry.rhs = input.parse(rhs)
        end
        for m in mode:gmatch(".") do
            local maps = S.maps[m]
            if ft then
                S.ftMaps[ft] = S.ftMaps[ft] or { n = {}, v = {}, i = {} }
                maps = S.ftMaps[ft][m]
                entry.ft = ft
            end
            maps[key] = entry
        end
    end

    function api.on(event, fn)
        S.hooks[event] = S.hooks[event] or {}
        table.insert(S.hooks[event], { fn = fn, where = where })
    end

    -- tokenizer(line, state) -> segments { {col, text, color}, ... }, next state. stateless:
    -- no state carries from line to line (no cache is kept for the file).
    function api.syntax(name, tokenizer, stateless)
        syn.tokenizers[name] = tokenizer
        syn.stateless[name] = stateless or nil
        S.mlCache = {}
        syn.markBufDirty(1)
    end

    function api.filetype(ext, name) syn.EXT[ext] = name end

    function api.lines(r1, r2)
        local out = {}
        for r = r1 or 1, r2 or #S.buf do
            out[#out + 1] = S.buf[r]
        end
        return out
    end

    -- Replaces lines r1..r2 (r2 = r1 - 1 inserts before r1) as one undo step.
    function api.setLines(r1, r2, lines)
        edit.snapshot()
        local out = {}
        for r = 1, r1 - 1 do
            out[#out + 1] = S.buf[r]
        end
        for _, l in ipairs(lines) do
            out[#out + 1] = l
        end
        for r = r2 + 1, #S.buf do
            out[#out + 1] = S.buf[r]
        end
        if #out == 0 then out[1] = "" end
        S.buf = out
        S.modified = true
        syn.markBufDirty(math.max(1, r1))
        edit.clampCursor()
    end

    -- Replaces one line as part of the change in progress (no undo step of its own: for
    -- use while inserting).
    function api.setLine(row, text)
        S.buf[row] = text
        S.modified = true
        syn.markBufDirty(row, false)
    end

    function api.cursor() return S.cy, S.cx end
    function api.setCursor(row, col)
        S.cy = math.max(1, math.min(row, #S.buf))
        S.cx = math.max(1, col or 1)
        edit.clampCursor()
    end

    function api.message(text, isError)
        S.message = text
        S.messageErr = isError or false
    end

    function api.view(v) require("vim.view").open(v) end
    function api.exec(cmd) require("vim.command").execCommand(cmd) end
    function api.feed(keys) input.play(input.parse(keys), true) end
    function api.filename() return S.filename end
    return api
end

local function exists(path)
    local ok, fs = pcall(require, "filesystem")
    if ok and fs.exists then return fs.exists(path) end
    local f = io.open(path)
    if f then f:close() end
    return f ~= nil
end

-- Runs one plugin file with the API.
local function run(path, ft)
    if not exists(path) then return end
    local f, err = loadfile(path)
    if not f then return report(path, err) end
    local ok, perr = pcall(f, M.api(ft, path))
    if not ok then report(path, perr) end
end

-- At start: every /home/.vim/plugin/*.lua, in name order.
function M.startup()
    local ok, fs = pcall(require, "filesystem")
    if not ok or not fs.list then return end
    local dir = M.USER_DIR .. "/plugin"
    if not fs.isDirectory(dir) then return end
    local names = {}
    for name in fs.list(dir) do
        if name:match("%.lua$") then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        run(dir .. "/" .. name, nil)
    end
end

-- The first time a file of type ft opens: the shipped filetype plugin, then the user's.
function M.loadFiletype(ft)
    if not ft or S.ftLoaded[ft] then return end
    S.ftLoaded[ft] = true
    if SHIPPED[ft] then
        local name = "vim.ftplugin." .. ft
        local ok, mod = pcall(require, name)
        if ok then
            ok, mod = pcall(mod, M.api(ft, name))
        end
        if not ok then report(name, mod) end
    end
    run(M.USER_DIR .. "/ftplugin/" .. ft .. ".lua", ft)
end

return M
