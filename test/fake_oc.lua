-- Fake OpenComputers APIs, so openvim runs unchanged on the host (Lua 5.3).
-- The GPU keeps a character grid and the call budget openvim spends; term.pull and
-- event.pull hand out scripted key events and stop the editor when the script ends.
local M = {}

-- Tier 3 GPU costs per call and the tier 3 call budget per tick (ocelot-brain GenericGPU).
M.COSTS = { set = 1/256, copy = 1/64, fill = 1/128, setForeground = 1/128, setBackground = 1/128 }
M.BUDGET_PER_TICK = 1.5
M.TICK_MS = 50

-- OC key codes (LWJGL) for the keys openvim checks.
M.keys = {
    a=0x1E, b=0x30, c=0x2E, d=0x20, e=0x12, f=0x21, g=0x22, h=0x23, i=0x17, j=0x24, k=0x25, l=0x26,
    m=0x32, n=0x31, o=0x18, p=0x19, q=0x10, r=0x13, s=0x1F, t=0x14, u=0x16, v=0x2F, w=0x11, x=0x2D,
    y=0x15, z=0x2C, lbracket=0x1A, enter=0x1C, back=0x0E, tab=0x0F, space=0x39, delete=0xD3,
    up=0xC8, down=0xD0, left=0xCB, right=0xCD, home=0xC7, ["end"]=0xCF, pageUp=0xC9, pageDown=0xD1,
}

local grid, queue, ctrl = {}, {}, false

local function blank(w, h)
    grid = {}
    for y = 1, h do
        local row = {}
        for x = 1, w do row[x] = " " end
        grid[y] = row
    end
end

-- Starts a run: screen size, the key events to play, and fresh counters.
function M.start(w, h, events)
    M.W, M.H = w, h
    M.calls, M.cost, M.chars = {}, 0, 0
    queue, ctrl = events, false
    blank(w, h)
end

local function spend(name)
    M.calls[name] = (M.calls[name] or 0) + 1
    M.cost = M.cost + (M.COSTS[name] or 0)
end

-- GPU milliseconds the counted calls take on a tier 3 machine.
function M.gpuMs()
    return M.cost / M.BUDGET_PER_TICK * M.TICK_MS
end

function M.screen()
    local lines = {}
    for y = 1, M.H do lines[y] = (table.concat(grid[y]):gsub("%s+$", "")) end
    return table.concat(lines, "\n")
end

local function put(x, y, ch)
    if y >= 1 and y <= M.H and x >= 1 and x <= M.W then grid[y][x] = ch end
end

local gpu = {}

function gpu.getResolution() spend("getResolution"); return M.W, M.H end
function gpu.setForeground() spend("setForeground") end
function gpu.setBackground() spend("setBackground") end
function gpu.get(x, y) return grid[y][x] end

function gpu.set(x, y, s, vertical)
    spend("set")
    for ch in s:gmatch(utf8.charpattern) do
        put(x, y, ch)
        M.chars = M.chars + 1
        if vertical then y = y + 1 else x = x + 1 end
    end
    return true
end

function gpu.fill(x, y, w, h, ch)
    spend("fill")
    for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do put(xx, yy, ch) end
    end
    M.chars = M.chars + w * h
    return true
end

function gpu.copy(x, y, w, h, tx, ty)
    spend("copy")
    local saved = {}
    for yy = y, y + h - 1 do
        saved[yy] = {}
        for xx = x, x + w - 1 do saved[yy][xx] = grid[yy] and grid[yy][xx] end
    end
    for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do
            if saved[yy][xx] then put(xx + tx, yy + ty, saved[yy][xx]) end
        end
    end
    return true
end

-- Next scripted event as OC's ("key_down", keyboardAddress, char, code); nil stops the editor.
local function nextEvent()
    if M.onKey then M.onKey() end
    local ev = table.remove(queue, 1)
    if not ev then
        package.loaded["vim.state"].running = false
        return nil
    end
    ctrl = ev.ctrl
    return "key_down", "keyboard", ev.char, ev.code
end

-- Installs the fake modules for require(); openvim's own modules load from `root`.
function M.install(root)
    package.path = root .. "/?.lua;" .. package.path
    package.loaded.component = {
        gpu = gpu,
        list = function() return next, { ["gpu-0"] = "gpu", ["kbd-0"] = "keyboard" } end,
    }
    package.loaded.term = {
        pull = nextEvent,
        clear = function() spend("fill"); blank(M.W, M.H) end,
        setCursor = function() end,
    }
    package.loaded.event = { pull = function() return nextEvent() end }
    package.loaded.keyboard = { keys = M.keys, isControlDown = function() return ctrl end }
    package.loaded.unicode = { char = utf8.char }
end

-- Drops openvim's cached modules so the next run starts clean.
function M.unloadEditor()
    for name in pairs(package.loaded) do
        if name:match("^vim%.") then package.loaded[name] = nil end
    end
end

return M
