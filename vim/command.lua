-- Ex commands (:w, :s, :g, :set, :map, :source, ...): ranges, the command line and the
-- search line. Plugin commands (capitalized names) run from S.userCommands.
local S = require("vim.state")
local syn = require("vim.syntax")

local M = {}

-- -- Ranges --------------------------------------------------------------------

-- Reads one line address at s[i]: . $ N 'x, then +N / -N offsets ("+" alone is +1).
-- Returns the row (nil when s[i] has no address) and the next position.
local function readAddress(s, i)
    local row
    local c = s:sub(i, i)
    if c == "." then
        row, i = S.cy, i + 1
    elseif c == "$" then
        row, i = #S.buf, i + 1
    elseif c:match("%d") then
        local digits = s:match("^%d+", i)
        row, i = tonumber(digits), i + #digits
    elseif c == "'" then
        require("vim.edit").syncMarks()
        local mark = S.marks[s:sub(i + 1, i + 1)]
        if not mark then error("E20: Mark not set", 0) end
        row, i = mark[1], i + 2
    end
    while true do
        local sign, num = s:match("^([%+%-])(%d*)", i)
        if not sign then break end
        row = (row or S.cy) + (sign == "+" and 1 or -1) * (tonumber(num) or 1)
        i = i + 1 + #num
    end
    return row, i
end

-- Reads a range at the start of s: %, a,b or a. Returns r1, r2 (nil if none) and the rest.
local function readRange(s)
    if s:sub(1, 1) == "%" then return 1, #S.buf, s:sub(2) end
    local a, i = readAddress(s, 1)
    if not a then return nil, nil, s end
    if s:sub(i, i) == "," then
        local b
        b, i = readAddress(s, i + 1)
        return a, b or a, s:sub(i)
    end
    return a, a, s:sub(i)
end

-- Runs f(row) on each row of r1..r2 while f may add or remove lines at the row it is on.
local function eachRow(r1, r2, f)
    local shift = 0
    for row = r1, r2 do
        local before = #S.buf
        if row + shift >= 1 and row + shift <= #S.buf then f(row + shift) end
        shift = shift + #S.buf - before
    end
end

-- Runs body as one undo step (:g and :normal run many commands).
local function batch(body)
    require("vim.edit").snapshot()
    S.batchUndo = true
    local ok, err = pcall(body)
    S.batchUndo = false
    if not ok then error(err, 0) end
end

local function substitute(r1, r2, rest)
    -- Split on unescaped delimiters: s/pat/repl/flags
    local delim = rest:sub(1, 1)
    local parts, cur, i = {}, {}, 2
    while i <= #rest do
        local ch = rest:sub(i, i)
        if ch == "\\" and i < #rest then
            cur[#cur + 1] = rest:sub(i + 1, i + 1)
            i = i + 2
        elseif ch == delim then
            parts[#parts + 1] = table.concat(cur)
            cur = {}
            i = i + 1
        else
            cur[#cur + 1] = ch
            i = i + 1
        end
    end
    if #cur > 0 then parts[#parts + 1] = table.concat(cur) end
    local pat, repl = parts[1] or "", parts[2] or ""
    local all = (parts[3] or ""):find("g") ~= nil
    local count, last = 0, nil
    require("vim.edit").snapshot()
    for row = r1, r2 do
        local new, n = S.buf[row]:gsub(pat, repl, not all and 1 or nil)
        if n > 0 then
            S.buf[row] = new
            count, last = count + n, row
            syn.markBufDirty(row)
        end
    end
    if last then
        S.modified = true
        S.cy, S.cx = last, require("vim.edit").firstNonBlank(last)
    end
    S.message = count .. " substitution(s)"
end

-- Commands that take a range: name -> function(r1, r2, arg, hasRange, bang).
local RANGED = {}

local function linewise(op)
    return function(r1, r2) require("vim.normal").applyOp(op, r1, 1, r2, #S.buf[r2], "line") end
end
RANGED.d, RANGED.de, RANGED.del, RANGED.delete =
    linewise("d"), linewise("d"), linewise("d"), linewise("d")
RANGED.y, RANGED.ya, RANGED.yank = linewise("y"), linewise("y"), linewise("y")

RANGED.j = function(r1, r2)
    S.cy = r1
    require("vim.normal").join(math.max(2, r2 - r1 + 1), true)
end
RANGED.join = RANGED.j

-- Moves or copies rows r1..r2 to below row dest (0 = above the first row).
local function transfer(r1, r2, arg, move)
    local dest = readAddress(arg, 1)
    if not dest or dest < 0 or dest > #S.buf then error("E14: Invalid address", 0) end
    if move and dest >= r1 and dest < r2 then
        error("E134: Cannot move a range of lines into itself", 0)
    end
    require("vim.edit").snapshot()
    local lines = {}
    for r = r1, r2 do
        lines[#lines + 1] = S.buf[r]
    end
    if move then
        for _ = r1, r2 do
            table.remove(S.buf, r1)
        end
        if dest >= r2 then dest = dest - #lines end
    end
    for k, l in ipairs(lines) do
        table.insert(S.buf, dest + k, l)
    end
    S.cy = dest + #lines
    S.cx = require("vim.edit").firstNonBlank(S.cy)
    S.modified = true
    syn.markBufDirty()
end
RANGED.m = function(r1, r2, arg) transfer(r1, r2, arg, true) end
RANGED.mo, RANGED.move = RANGED.m, RANGED.m
RANGED.t = function(r1, r2, arg) transfer(r1, r2, arg, false) end
RANGED.co, RANGED.copy = RANGED.t, RANGED.t

-- :g/pat/cmd runs cmd on each line that matches (:v and :g! on each that does not).
local function global(r1, r2, arg, hasRange, bang, invert)
    if not hasRange then
        r1, r2 = 1, #S.buf
    end
    local delim = arg:sub(1, 1)
    local pat, cmd =
        arg:match("^" .. delim:gsub("%p", "%%%0") .. "(.-)" .. delim:gsub("%p", "%%%0") .. "(.*)$")
    if not pat then error("E476: Invalid command", 0) end
    if bang then invert = not invert end
    local plain = not pat:match("[%(%)%.%%%+%-%*%?%[%^%$]")
    local rowsToRun = {}
    for row = r1, r2 do
        local ok, found = pcall(string.find, S.buf[row], pat, 1, plain)
        if (ok and found ~= nil) ~= invert then rowsToRun[#rowsToRun + 1] = row end
    end
    if cmd == "" or #rowsToRun == 0 then return end
    batch(function()
        local shift = 0
        for _, row in ipairs(rowsToRun) do
            local before = #S.buf
            S.cy = math.max(1, math.min(#S.buf, row + shift))
            M.execCommand(cmd)
            shift = shift + #S.buf - before
        end
    end)
end
RANGED.g = function(r1, r2, arg, hasRange, bang) global(r1, r2, arg, hasRange, bang, false) end
RANGED.global = RANGED.g
RANGED.v = function(r1, r2, arg, hasRange) global(r1, r2, arg, hasRange, false, true) end
RANGED.vglobal = RANGED.v

-- :normal keys runs the keys in normal mode on each line; an unfinished command ends.
RANGED.norm = function(r1, r2, arg)
    local input = require("vim.input")
    local keys = input.parse(arg)
    batch(function()
        eachRow(r1, r2, function(row)
            S.cy, S.cx, S.mode, S.keys = row, 1, "normal", {}
            input.play(keys)
            if S.mode ~= "normal" then input.play({ "<Esc>" }) end
            S.keys = {}
        end)
    end)
end
RANGED.normal = RANGED.norm

RANGED.sor = function(r1, r2, _, hasRange, bang)
    if not hasRange then
        r1, r2 = 1, #S.buf
    end
    require("vim.edit").snapshot()
    local lines = {}
    for r = r1, r2 do
        lines[#lines + 1] = S.buf[r]
    end
    table.sort(lines, function(a, b)
        if bang then return a > b end
        return a < b
    end)
    for k, l in ipairs(lines) do
        S.buf[r1 + k - 1] = l
    end
    S.cy, S.cx = r1, 1
    S.modified = true
    syn.markBufDirty(r1)
end
RANGED.sort = RANGED.sor

RANGED.s = function(r1, r2, arg) substitute(r1, r2, arg) end
RANGED.substitute = RANGED.s

-- -- Mappings --------------------------------------------------------------------

-- :map family: name -> modes and whether the right-hand side is mapped again.
local MAP_CMDS = {
    map = { "nv", false },
    noremap = { "nv", true },
    no = { "nv", true },
    nmap = { "n", false },
    nnoremap = { "n", true },
    nn = { "n", true },
    vmap = { "v", false },
    vnoremap = { "v", true },
    vn = { "v", true },
    xmap = { "v", false },
    xnoremap = { "v", true },
    imap = { "i", false },
    inoremap = { "i", true },
    ino = { "i", true },
}
local UNMAP_CMDS = { unmap = "nv", nunmap = "n", vunmap = "v", xunmap = "v", iunmap = "i" }

local function mapCommand(name, arg)
    local input = require("vim.input")
    local spec = MAP_CMDS[name]
    if spec then
        local lhs, rhs = arg:match("^(%S+)%s+(.-)%s*$")
        if not lhs then return require("vim.help").mappings() end
        local key = table.concat(input.parse(lhs))
        local entry = { rhs = input.parse(rhs), noremap = spec[2], text = lhs .. " " .. rhs }
        for m in spec[1]:gmatch(".") do
            S.maps[m][key] = entry
        end
        return
    end
    local key = table.concat(input.parse(arg:match("^%s*(%S+)") or ""))
    local found = false
    for m in UNMAP_CMDS[name]:gmatch(".") do
        if S.maps[m][key] then
            S.maps[m][key] = nil
            found = true
        end
    end
    if not found then S.message = "E31: No such mapping" end
end

-- :lua runs a chunk of Lua; S (the editor state) is in scope. Mappings use it to call
-- functions: :nnoremap <leader>t :lua S.message = os.date()<CR>
local function luaCommand(code)
    local env = setmetatable({ S = S }, { __index = _ENV })
    local f, err = load(code, "=:lua", "t", env)
    if not f then error(err, 0) end
    f()
end

-- -- Options ---------------------------------------------------------------------
-- :set names (Vim's long and short ones, and the config names) and the config field each
-- sets. The type comes from the field's value: boolean (name, noname, name!), number or
-- string (name=value). after runs once the value changed.
local function redraw() S.prevScrollY = -1 end
local OPTIONS = {
    number = { "showNumbers", redraw },
    nu = { "showNumbers", redraw },
    relativenumber = { "relativeNums", redraw },
    rnu = { "relativeNums", redraw },
    cursorline = { "cursorLine", redraw },
    cul = { "cursorLine", redraw },
    hlsearch = { "hlSearch", function() S.hlHidden = false end },
    hls = { "hlSearch", function() S.hlHidden = false end },
    colorcolumn = { "colorColumn", redraw },
    cc = { "colorColumn", redraw },
    tabstop = { "tabWidth" },
    ts = { "tabWidth" },
    shiftwidth = { "tabWidth" },
    sw = { "tabWidth" },
    timeoutlen = { "timeoutLen" },
    tm = { "timeoutLen" },
    scrolloff = { "scrollOff" },
    so = { "scrollOff" },
    sidescroll = { "sideScroll", redraw },
    ss = { "sideScroll", redraw },
    syntax = { "syntax" },
    syn = { "syntax" },
    filetype = { "syntax" },
    ft = { "syntax" },
    statusline = { "statusLine" },
    stl = { "statusLine" },
}
-- Kinds of value for the fields that start as nil.
local STRINGS = { syntax = true, statusLine = true }

local function afterSyntax()
    syn.markBufDirty(1)
    S.mlCache = {}
    redraw()
    require("vim.plugin").loadFiletype(syn.detectSyntax())
end

-- Sets one option from "name", "noname", "name!", "name?" or "name=value".
local function setOne(item, cfg)
    local name, op, value = item:match("^(%w+)([=!?]?)(.*)$")
    if not name then error("E518: Unknown option: " .. item, 0) end
    local off = false
    local spec = OPTIONS[name]
    if not spec and cfg.cfg[name] == nil and not STRINGS[name] then
        if name:sub(1, 2) == "no" and (OPTIONS[name:sub(3)] or cfg.cfg[name:sub(3)] ~= nil) then
            name, off = name:sub(3), true
            spec = OPTIONS[name]
        end
    end
    local key = spec and spec[1] or name
    if cfg.cfg[key] == nil and not STRINGS[key] then error("E518: Unknown option: " .. item, 0) end
    local old = cfg.cfg[key]
    local kind = STRINGS[key] and "string" or type(old)
    if op == "?" or (op == "" and kind ~= "boolean" and not off) then
        S.message = name .. "=" .. tostring(old)
        return
    end
    if kind == "boolean" then
        if op == "=" then error("E474: Invalid argument: " .. item, 0) end
        if op == "!" then
            cfg.cfg[key] = not old
        else
            cfg.cfg[key] = not off
        end
    elseif kind == "number" then
        local n = tonumber(value)
        if op ~= "=" or not n then error("E521: Number required after =: " .. item, 0) end
        cfg.cfg[key] = n
    else
        if op ~= "=" then error("E474: Invalid argument: " .. item, 0) end
        cfg.cfg[key] = value ~= "" and value or nil
    end
    if key == "syntax" then
        afterSyntax()
    elseif spec and spec[2] then
        spec[2]()
    end
    S.message = name .. "=" .. tostring(cfg.cfg[key])
end

-- :set with no argument (or "all") lists the settings; else each item in turn.
function M.set(args)
    local cfg = require("vim.config")
    if args == "" or args == "all" then return require("vim.help").settings() end
    -- "\ " is a space inside a value (Vim's rule), as in :set stl=%f\ %m
    for item in args:gsub("\\ ", "\0"):gmatch("%S+") do
        setOne(item:gsub("\0", " "), cfg)
    end
end

-- -- Ex command execution ------------------------------------------------------

-- Fetches https://pastebin.com/raw/<id> through the internet card.
local function fetchPaste(id)
    local ok, internet = pcall(require, "internet")
    if not ok then error("no internet card", 0) end
    local parts = {}
    for chunk in internet.request("https://pastebin.com/raw/" .. id) do
        parts[#parts + 1] = chunk
    end
    return table.concat(parts)
end

-- :source {file} runs a vimrc; :source pastebin:{id} shows the paste first, y applies it.
function M.source(arg)
    local cfg = require("vim.config")
    local UI = require("vim.colors").UI
    local id = arg:match("^pastebin:(%w+)$")
    if not id then return cfg.loadVimrc(arg) end
    local ok, text = pcall(fetchPaste, id)
    if not ok then
        S.message, S.messageErr = arg .. ": " .. tostring(text), true
        return
    end
    local lines = { { { "y apply   n or q cancel", UI.foundFg, UI.foundBg } }, "" }
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = (line:gsub("\r$", ""))
    end
    local view = require("vim.view")
    view.open({
        title = arg,
        lines = lines,
        onKey = function(tok)
            if tok == "y" then
                view.close()
                cfg.applyText(text)
                S.message = arg .. ": applied"
                return true
            elseif tok == "n" then
                view.close()
                return true
            end
        end,
    })
end

function M.execCommand(cmd)
    cmd = cmd:match("^%s*(.-)%s*$")
    local fio = require("vim.fileio")

    local r1, r2, rest = readRange(cmd)
    local hasRange = r1 ~= nil
    if hasRange then
        if r1 > r2 then
            r1, r2 = r2, r1
        end
        if r1 < 1 or r2 > #S.buf then
            S.message = "E16: Invalid range"
            return
        end
    else
        r1, r2 = S.cy, S.cy
    end
    rest = rest:match("^%s*(.-)$")
    if rest == "" then -- :N goes to line N
        if hasRange then
            S.cy, S.cx = r2, require("vim.edit").firstNonBlank(r2)
        end
        return
    end
    local shift = rest:match("^[<>]+")
    if shift then
        for _ = 1, #shift do
            require("vim.normal").applyOp(shift:sub(1, 1), r1, 1, r2, #S.buf[r2], "line")
        end
        return
    end
    local name, bang, arg = rest:match("^(%a[%w]*)(!?)%s*(.*)$")
    local user = name and name:match("^%u") and S.userCommands[name]
    if user then return user.fn(arg, r1, r2, bang == "!", hasRange) end
    if name and name:match("^%u") then
        S.message = "E492: Not an editor command: " .. name
        return
    end
    local f = name and RANGED[name]
    if f then return f(r1, r2, arg, hasRange, bang == "!") end
    if hasRange then
        S.message = "E481: No range allowed"
        return
    end
    if name and (MAP_CMDS[name] or UNMAP_CMDS[name]) then return mapCommand(name, arg) end
    if name == "lua" then return luaCommand(arg) end
    local leader = rest:match("^let%s+mapleader%s*=%s*[\"'](.-)[\"']$")
    if leader then
        S.leader = (leader == "\\<Space>" or leader == "<Space>") and " " or leader
        return
    end
    cmd = rest

    if cmd == "w" then
        fio.cmdSave()
    elseif cmd:match("^w%s") then
        fio.cmdSave(cmd:match("^w%s+(.+)"))
    elseif cmd == "q" then
        if S.modified then
            S.message = "Unsaved changes -- use :q! to force quit"
        else
            S.running = false
        end
    elseif cmd == "q!" then
        S.running = false
    elseif cmd == "wq" or cmd == "x" then
        if fio.cmdSave() then S.running = false end
    elseif cmd:match("^e%s") then
        fio.cmdOpen(cmd:match("^e%s+(.+)"))
    elseif cmd == "e" then
        if S.filename then
            fio.cmdOpen(S.filename)
        else
            S.message = "No filename"
        end
    elseif cmd:match("^so%s") or cmd:match("^source%s") then
        M.source(cmd:match("%s+(.+)$"))
    elseif cmd == "noh" or cmd == "nohlsearch" then
        S.hlHidden = true
    elseif cmd:match("^colo%a*$") or cmd:match("^colo%a*%s") then
        local colors = require("vim.colors")
        local scheme = cmd:match("%s+(%S+)")
        if not scheme then
            S.message = colors.name
            return
        end
        colors.apply(scheme)
        S.mlCache = {}
        syn.markBufDirty(1)
        redraw()
    elseif cmd == "help" or cmd == "h" then
        require("vim.help").keys()
    elseif cmd == "set" or cmd:match("^set%s") then
        M.set(cmd:match("^set%s*(.*)$"))
    else
        S.message = "Unknown command: " .. cmd
    end
end

-- -- Command line keys -----------------------------------------------------------

-- Edits S.cmdline; returns "enter", "cancel" or nil.
local function lineKey(tok)
    if tok == "<Esc>" then return "cancel" end
    if tok == "<CR>" then return "enter" end
    if tok == "<BS>" then
        if #S.cmdline == 0 then return "cancel" end
        S.cmdline = S.cmdline:sub(1, -2)
    elseif #tok == 1 then
        S.cmdline = S.cmdline .. tok
    end
end

function M.commandKey(tok)
    local act = lineKey(tok)
    if not act then return end
    local cmd = S.cmdline
    S.mode, S.cmdline = "normal", ""
    if act == "enter" then M.execCommand(cmd) end
end

function M.searchKey(tok)
    local act = lineKey(tok)
    if not act then return end
    local pat = S.cmdline
    S.mode, S.cmdline = "normal", ""
    local found = false
    if act == "enter" and pat ~= "" then
        S.lastSearch = pat
        S.lastSearchDir = S.searchDir
        found = require("vim.motion").searchNext(S.searchDir)
    end
    require("vim.normal").searchDone(found)
end

return M
