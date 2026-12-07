-- Runs openvim.lua unchanged on the host with the fake OC, for the tests and the benchmark.
local fake = require("fake_oc")
local keys = require("keys")

local M = {}

-- openvim modes as the expected files write them (vim's mode() first letter).
local MODES = { normal = "n", insert = "i", visual = "v", command = "c", search = "c" }

-- Stops runaway loops: each key handler runs inside openvim's pcall, so the error lands in
-- S.message and the next scripted key still plays.
local STEP_LIMIT = 10000000

os.execute("mkdir -p test/.run") -- scratch files for the runs
local realOpen = io.open
fake.install(".")
-- The user's folder /home/.vim (plugins) is test/home/.vim on the host.
-- The bench sets M.userPlugins = false: it measures the editor without them.
M.userPlugins = true
local function hostPath(path)
    return (
        path:gsub("^/home/%.vim/", M.userPlugins and "test/home/.vim/" or "test/.run/no-plugins/")
    )
end
-- luacheck: push ignore 121 122 (the harness replaces io.open and loadfile on purpose)
io.open = function(path, mode)
    if path == "/home/.vimrc" or path:match("^/etc/vim/") then return nil, "no vimrc in tests" end
    return realOpen(hostPath(path), mode)
end
local realLoadfile = loadfile
loadfile = function(path, ...) return realLoadfile(hostPath(path), ...) end
-- luacheck: pop
package.loaded.filesystem = {
    isDirectory = function(path)
        local ok = os.execute("test -d '" .. hostPath(path) .. "'")
        return ok == true or ok == 0
    end,
    list = function(path)
        local p = io.popen("ls '" .. hostPath(path) .. "' 2>/dev/null")
        local names = {}
        for name in p:lines() do
            names[#names + 1] = name
        end
        p:close()
        local i = 0
        return function()
            i = i + 1
            return names[i]
        end
    end,
}

-- Opens `lines` as a file named like `filename` (after the command-line arguments args), plays
-- `notation` and returns the final state:
-- { lines, row, col, mode, message }, or nil and the error that ended the editor.
function M.play(lines, notation, filename, w, h, args)
    -- A fixed path: the status bar shows it, and screen snapshots must not change between runs.
    local file = "test/.run/" .. filename
    local f = assert(realOpen(file, "w"))
    f:write(table.concat(lines, "\n"), "\n")
    f:close()

    fake.unloadEditor()
    fake.start(w or 80, h or 25, keys(notation))
    local main = assert(loadfile("openvim.lua"))
    local function limit() error("step limit reached") end
    fake.onKey = function() debug.sethook(limit, "", STEP_LIMIT) end -- the limit is per key
    fake.onKey()
    args = args or {}
    args[#args + 1] = file
    local ok, err = pcall(main, table.unpack(args))
    debug.sethook()
    fake.onKey = nil
    os.remove(file)
    os.remove(file .. ".bak")
    if not ok then return nil, err end

    -- openvim unloads its modules at exit, so a reinstall needs no reboot (OpenOS caches them).
    assert(not package.loaded["vim.state"], "openvim left its modules loaded")
    local S = fake.finalState
    local screen = {}
    for line in fake.finalScreen:gmatch("[^\n]+") do
        if line:sub(1, 1) == "|" then screen[#screen + 1] = line:sub(2) end
    end
    return {
        lines = S.buf,
        row = S.cy,
        col = S.cx,
        mode = MODES[S.mode] or S.mode,
        message = S.message,
        state = S,
        cfg = fake.finalCfg,
        screen = screen,
        colors = fake.finalScreen,
    }
end

return M
