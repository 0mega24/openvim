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
io.open = function(path, mode)
    if path == "/home/.vimrc" or path:match("^/etc/vim/") then return nil, "no vimrc in tests" end
    return realOpen(path, mode)
end

-- Opens `lines` as a file named like `filename`, plays `notation` and returns the final state:
-- { lines, row, col, mode, message }, or nil and the error that ended the editor.
function M.play(lines, notation, filename, w, h)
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
    local ok, err = pcall(main, file)
    debug.sethook()
    fake.onKey = nil
    os.remove(file)
    os.remove(file .. ".bak")
    if not ok then return nil, err end

    -- openvim unloads its modules at exit, so a reinstall needs no reboot (OpenOS caches them).
    assert(not package.loaded["vim.state"], "openvim left its modules loaded")
    local S = fake.finalState
    return { lines = S.buf, row = S.cy, col = S.cx, mode = MODES[S.mode] or S.mode, message = S.message }
end

return M
