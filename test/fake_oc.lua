-- Fake OpenComputers APIs, so openvim runs unchanged on the host (Lua 5.3).
-- The GPU keeps a character grid and the call budget openvim spends; term.pull and
-- event.pull hand out scripted key events and stop the editor when the script ends.
local M = {}

-- Tier 3 GPU costs per call and the tier 3 call budget per tick (ocelot-brain GenericGPU).
M.COSTS = {
    set = 1 / 256,
    copy = 1 / 64,
    fill = 1 / 128,
    setForeground = 1 / 128,
    setBackground = 1 / 128,
}
M.BUDGET_PER_TICK = 1.5
M.TICK_MS = 50

-- OC key codes (LWJGL) for the keys openvim checks.
M.keys = {
    a = 0x1E,
    b = 0x30,
    c = 0x2E,
    d = 0x20,
    e = 0x12,
    f = 0x21,
    g = 0x22,
    h = 0x23,
    i = 0x17,
    j = 0x24,
    k = 0x25,
    l = 0x26,
    m = 0x32,
    n = 0x31,
    o = 0x18,
    p = 0x19,
    q = 0x10,
    r = 0x13,
    s = 0x1F,
    t = 0x14,
    u = 0x16,
    v = 0x2F,
    w = 0x11,
    x = 0x2D,
    y = 0x15,
    z = 0x2C,
    lbracket = 0x1A,
    enter = 0x1C,
    back = 0x0E,
    tab = 0x0F,
    space = 0x39,
    delete = 0xD3,
    up = 0xC8,
    down = 0xD0,
    left = 0xCB,
    right = 0xCD,
    home = 0xC7,
    ["end"] = 0xCF,
    pageUp = 0xC9,
    pageDown = 0xD1,
}

-- The screen: a character, foreground and background colour per cell.
local chars, fgs, bgs = {}, {}, {}
local fg, bg = 0xffffff, 0x000000
local queue, ctrl = {}, false

local function blank(w, h)
    chars, fgs, bgs = {}, {}, {}
    for y = 1, h do
        local c, f, b = {}, {}, {}
        for x = 1, w do
            c[x], f[x], b[x] = " ", fg, bg
        end
        chars[y], fgs[y], bgs[y] = c, f, b
    end
end

-- Starts a run: screen size, the key events to play, and fresh counters.
function M.start(w, h, events)
    M.W, M.H = w, h
    M.calls, M.cost, M.chars, M.fakeCpu = {}, 0, 0, 0
    queue, ctrl = events, false
    fg, bg = 0xffffff, 0x000000
    blank(w, h)
end

local function spend(name)
    M.calls[name] = (M.calls[name] or 0) + 1
    M.cost = M.cost + (M.COSTS[name] or 0)
end

-- GPU milliseconds the counted calls take on a tier 3 machine.
function M.gpuMs() return M.cost / M.BUDGET_PER_TICK * M.TICK_MS end

function M.screen()
    local lines = {}
    for y = 1, M.H do
        lines[y] = (table.concat(chars[y]):gsub("%s+$", ""))
    end
    return table.concat(lines, "\n")
end

-- The screen with colours: each row's text, then its colour runs as "col:fg/bg" (hex).
-- A space's foreground is not visible, so it does not start a run.
function M.colorScreen()
    local out = {}
    for y = 1, M.H do
        local runs, last = {}, nil
        for x = 1, M.W do
            local f = chars[y][x] == " " and (last and last.f) or fgs[y][x]
            if not last or f ~= last.f or bgs[y][x] ~= last.b then
                last = { f = f, b = bgs[y][x] }
                runs[#runs + 1] = ("%d:%x/%x"):format(x, f or 0, bgs[y][x])
            end
        end
        out[#out + 1] = "|" .. table.concat(chars[y])
        out[#out + 1] = " " .. table.concat(runs, " ")
    end
    return table.concat(out, "\n")
end

local function put(x, y, ch)
    if y >= 1 and y <= M.H and x >= 1 and x <= M.W then
        chars[y][x], fgs[y][x], bgs[y][x] = ch, fg, bg
    end
end

local gpu = {}

function gpu.getResolution()
    spend("getResolution")
    return M.W, M.H
end
function gpu.setForeground(c)
    spend("setForeground")
    fg = c
end
function gpu.setBackground(c)
    spend("setBackground")
    bg = c
end
function gpu.getForeground() return fg end
function gpu.getBackground() return bg end
function gpu.get(x, y) return chars[y][x] end

function gpu.set(x, y, s, vertical)
    spend("set")
    for ch in s:gmatch(utf8.charpattern) do
        put(x, y, ch)
        M.chars = M.chars + 1
        if vertical then
            y = y + 1
        else
            x = x + 1
        end
    end
    return true
end

function gpu.fill(x, y, w, h, ch)
    spend("fill")
    for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do
            put(xx, yy, ch)
        end
    end
    M.chars = M.chars + w * h
    return true
end

function gpu.copy(x, y, w, h, tx, ty)
    spend("copy")
    local saved = {}
    for yy = math.max(1, y), math.min(M.H, y + h - 1) do
        for xx = math.max(1, x), math.min(M.W, x + w - 1) do
            saved[#saved + 1] = { xx + tx, yy + ty, chars[yy][xx], fgs[yy][xx], bgs[yy][xx] }
        end
    end
    for _, c in ipairs(saved) do
        local cx, cy = c[1], c[2]
        if cy >= 1 and cy <= M.H and cx >= 1 and cx <= M.W then
            chars[cy][cx], fgs[cy][cx], bgs[cy][cx] = c[3], c[4], c[5]
        end
    end
    return true
end

-- Seconds of host CPU the fake GPU itself uses, so the bench can leave them out: drawing the
-- fake screen is not work the editor does on a real machine.
for name, f in pairs(gpu) do
    gpu[name] = function(...)
        local t0 = os.clock()
        local a, b = f(...)
        M.fakeCpu = M.fakeCpu + os.clock() - t0
        return a, b
    end
end

-- Next scripted event as OC's ("key_down", keyboardAddress, char, code); nil stops the editor.
-- A pull with a timeout when no scripted key is left times out (returns nothing) instead:
-- the keys were typed, then the player waited.
local function nextEvent(timeout)
    if M.onKey then M.onKey() end
    if timeout and #queue == 0 then return nil end
    local ev = table.remove(queue, 1)
    if not ev then
        M.finalScreen = M.colorScreen() -- the editor clears the screen when it exits
        M.finalState = package.loaded["vim.state"]
        M.finalCfg = package.loaded["vim.config"].cfg
        -- The same state drawn from scratch: an incremental redraw must give the same screen.
        -- Not counted: the bench measures the editor's own frames.
        local calls, cost = M.calls, M.cost
        M.calls = {}
        M.finalState.prevScrollY = -1
        package.loaded["vim.render"].render()
        M.fullScreen = M.colorScreen()
        M.calls, M.cost = calls, cost
        M.finalState.running = false
        return nil
    end
    if ev.clip then return "clipboard", "keyboard", ev.clip end
    if ev.signal then return table.unpack(ev.signal) end
    ctrl = ev.ctrl
    return "key_down", "keyboard", ev.char, ev.code
end

M.http = {} -- url -> response body, for the fake internet library

-- Installs the fake modules for require(); openvim's own modules load from `root`.
function M.install(root)
    package.path = root .. "/?.lua;" .. package.path
    package.loaded.component = {
        gpu = gpu,
        list = function() return next, { ["gpu-0"] = "gpu", ["kbd-0"] = "keyboard" } end,
    }
    package.loaded.term = {
        pull = nextEvent,
        clear = function()
            spend("fill")
            blank(M.W, M.H)
        end,
        setCursor = function() end,
    }
    package.loaded.event = { pull = function() return nextEvent() end }
    package.loaded.keyboard = { keys = M.keys, isControlDown = function() return ctrl end }
    package.loaded.unicode = { char = utf8.char }
    -- OpenOS's internet library: request(url) gives the body in chunks; M.http[url] is the body.
    package.loaded.internet = {
        request = function(url)
            local body = M.http[url]
            if not body then error("HTTP 404 " .. url, 0) end
            local done = false
            return function()
                if done then return nil end
                done = true
                return body
            end
        end,
    }
end

-- Drops openvim's cached modules so the next run starts clean.
function M.unloadEditor()
    for name in pairs(package.loaded) do
        if name:match("^vim%.") then package.loaded[name] = nil end
    end
end

return M
