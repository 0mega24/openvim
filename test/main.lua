-- Test and score entry point. Run from the repo root with Lua 5.3:
--   lua test/main.lua test [-v]   cases vs. expected; fails if a case in test/baseline.txt fails
--   lua test/main.lua baseline    write the passing cases to test/baseline.txt
--   lua test/main.lua screens     write the screen snapshots to test/screens/ (intended change)
--   lua test/main.lua bench       render and CPU cost of the fixed scenarios
--   lua test/main.lua score       both, and one line appended to docs/score.tsv
package.path = "test/?.lua;" .. package.path
local cases = require("cases")
local harness = require("harness")
local fake = require("fake_oc")

local function listCases()
    local files = {}
    local p = assert(io.popen("ls test/cases/*.txt"))
    for path in p:lines() do
        files[#files + 1] = path
    end
    p:close()
    return files
end

local function readSet(path)
    local set, f = {}, io.open(path, "r")
    if not f then return set end
    for line in f:lines() do
        set[line] = true
    end
    f:close()
    return set
end

-- Plays every case; returns pass count, total, and the failures as text.
local function conformance(verbose)
    local pass, total, failed, passed = 0, 0, {}, {}
    for _, path in ipairs(listCases()) do
        local expectedPath = path:gsub("test/cases/", "test/expected/")
        local expected = {}
        for _, e in ipairs(cases.read(expectedPath)) do
            expected[e.name] = e
        end
        local filePass, fileTotal = 0, 0
        for _, case in ipairs(cases.read(path)) do
            local id = path:match("([%w_-]+)%.txt$") .. ": " .. case.name
            local want = expected[case.name]
            assert(want, id .. " has no expected result: run make oracle")
            local row, col = want.cursor:match("(%d+) (%d+)")
            want = cases.result(want.name, want.lines, row, col, want.mode)
            local st, err = harness.play(case.lines, case.keys, "case.txt")
            local got = st and cases.result(case.name, st.lines, st.row, st.col, st.mode)
                or ("crash: " .. err)
            total, fileTotal = total + 1, fileTotal + 1
            if got == want then
                pass, filePass = pass + 1, filePass + 1
                passed[#passed + 1] = id
            else
                failed[#failed + 1] = id
                if verbose then
                    print(
                        ("FAIL %s  keys: %s%s\n--- want\n%s\n--- got\n%s\n"):format(
                            id,
                            case.keys,
                            st and st.message ~= "" and ("  message: " .. st.message) or "",
                            want,
                            got
                        )
                    )
                end
            end
        end
        print(("%-28s %3d/%d"):format(path:match("[%w_-]+%.txt$"), filePass, fileTotal))
    end
    print(("conformance %d/%d"):format(pass, total))
    return pass, total, failed, passed
end

-- ---- benchmark ----

-- A deterministic 2000-line Lua file, like a real program.
local function sampleLua()
    local lines = {}
    for i = 1, 2000 do
        local n = i % 7
        if n == 0 then
            lines[i] = "-- section " .. i .. ": helpers for the storage schema"
        elseif n == 1 then
            lines[i] = "local function item_" .. i .. "(inv, slot, count)"
        elseif n == 2 then
            lines[i] = "  local stack = inv.getStackInSlot(slot) or { size = 0 }"
        elseif n == 3 then
            lines[i] = '  if stack.size < count then return nil, "not enough" end'
        elseif n == 4 then
            lines[i] = "  return stack.size - count -- foo"
        elseif n == 5 then
            lines[i] = "end"
        else
            lines[i] = ""
        end
    end
    return lines
end

local paragraph = ("the quick brown fox jumps over the lazy dog "):rep(7)

local SCENARIOS = {
    { "scroll j", ("j"):rep(500) },
    { "half pages", ("<C-d>"):rep(20) .. ("<C-u>"):rep(20) },
    { "jump G gg", ("Ggg"):rep(10) },
    { "type paragraph", "50Go" .. paragraph .. "<Esc>" },
    { "search n", "/foo<CR>" .. ("n"):rep(50) },
    { "substitute", ":%s/local/LOCAL/g<CR>" },
    { "delete undo", ("dd"):rep(50) .. ("u"):rep(50) },
}

-- Memory the editor's state holds at the end of a scenario (buffer, undo, caches): the
-- difference when the harness lets go of it. The fake GPU's own screen is not counted.
local function stateKb()
    fake.finalScreen, fake.fullScreen = nil, nil
    collectgarbage("collect")
    local with = collectgarbage("count")
    fake.finalState = nil
    collectgarbage("collect")
    return with - collectgarbage("count")
end

local function bench()
    harness.userPlugins = false
    local lines = sampleLua()
    local tot = { keys = 0, ms = 0, calls = 0, cpu = 0, retained = 0 }
    local row = "%-16s %6d %10.3f %10.2f %10.3f %8.0f"
    print(
        ("%-16s %6s %10s %10s %10s %8s"):format(
            "scenario",
            "keys",
            "gpu ms/key",
            "calls/key",
            "cpu ms/key",
            "state KB"
        )
    )
    for _, sc in ipairs(SCENARIOS) do
        local nkeys = #require("keys")(sc[2])
        fake.unloadEditor()
        local t0 = os.clock()
        local st, err = harness.play(lines, sc[2], "bench.lua", 160, 50)
        local cpu = (os.clock() - t0 - fake.fakeCpu) * 1000 -- the editor's Lua only
        assert(st, sc[1] .. ": " .. tostring(err))
        local calls = 0
        for _, n in pairs(fake.calls) do
            calls = calls + n
        end
        st = nil -- luacheck: ignore 311 (frees the buffer before stateKb)
        local kept = stateKb()
        print(row:format(sc[1], nkeys, fake.gpuMs() / nkeys, calls / nkeys, cpu / nkeys, kept))
        tot.keys, tot.ms, tot.calls, tot.cpu =
            tot.keys + nkeys, tot.ms + fake.gpuMs(), tot.calls + calls, tot.cpu + cpu
        tot.retained = math.max(tot.retained, kept)
    end
    local r = {
        gpuMs = tot.ms / tot.keys,
        calls = tot.calls / tot.keys,
        cpuMs = tot.cpu / tot.keys,
        retainedKb = tot.retained,
    }
    print(row:format("all (KB = max)", tot.keys, r.gpuMs, r.calls, r.cpuMs, r.retainedKb))
    return r
end

-- ---- screen snapshots: text and colours must not change when rendering is optimised ----

local SCREENS = {
    { "open", "" },
    { "move", "jjjjlll" },
    { "jump", "50G" },
    { "type", "5GAhello world<Esc>" },
    { "insert", "5GAabc" },
    { "visual", "3Gvjj" },
    { "half-page", "<C-d>" },
    { "scroll-back", "<C-d><C-u>k" },
    { "hscroll", "3GA" .. ("x"):rep(100) .. "<Esc>" },
    { "hscroll-back", "3GA" .. ("x"):rep(100) .. "<Esc>0" },
    { "search", "/foo<CR>" },
    { "search-noh", "/foo<CR>:noh<CR>" },
    { "substitute", ":%s/end/END/g<CR>" },
    { "delete-undo", "5Gdddddu" },
    { "undo-at-end", "Gkdddduu" },
    { "open-line", "10Goabc<Esc>" },
    { "put-lines", "5Gyjjp" },
    { "comment-open", "5GO--[[<Esc>" },
    { "comment-close", "5GO--[[<Esc>12GO]]<Esc>" },
    { "comment-undo", "5GO--[[<Esc>u" },
    { "delete-count", "4G3dd" },
}

-- Compares each screen with test/screens/<name>.txt (or writes them all with update=true).
-- Returns the names that differ.
local function screens(update)
    local lines, differ = sampleLua(), {}
    for _, sc in ipairs(SCREENS) do
        local st, err = harness.play(lines, sc[2], "screen.lua", 80, 25)
        assert(st, sc[1] .. ": " .. tostring(err))
        local got = fake.finalScreen .. "\n"
        local path = "test/screens/" .. sc[1] .. ".txt"
        if update then
            local f = assert(io.open(path, "w"))
            f:write(got)
            f:close()
        else
            local f = io.open(path, "r")
            local want = f and f:read("a")
            if f then f:close() end
            if got ~= want then differ[#differ + 1] = sc[1] end
            if fake.finalScreen ~= fake.fullScreen then
                differ[#differ + 1] = sc[1] .. " (stale)"
            end
        end
    end
    print(("screens %d/%d same"):format(#SCREENS - #differ, #SCREENS))
    for _, name in ipairs(differ) do
        print("  differs: " .. name)
    end
    return differ
end

local function commit()
    local p = io.popen(
        "git rev-parse --short HEAD 2>/dev/null; git status --porcelain 2>/dev/null | head -n 1"
    )
    local sha, dirty = p:read("l"), p:read("l")
    p:close()
    return (sha or "none") .. (dirty and "+dirty" or "")
end

-- Runs test/checks.lua; returns the names that failed.
local function checks()
    local failed = {}
    local list = require("checks")
    for _, c in ipairs(list) do
        local ok, err = pcall(c.fn)
        if not ok then
            failed[#failed + 1] = c.name
            print("CHECK FAILED: " .. c.name .. "\n  " .. tostring(err))
        end
    end
    print(("checks %d/%d"):format(#list - #failed, #list))
    return failed
end

local cmd, flag = ...
if cmd == "test" then
    local _, _, failed = conformance(flag == "-v")
    local checkFailed = checks()
    local baseline, regressed = readSet("test/baseline.txt"), {}
    for _, id in ipairs(failed) do
        if baseline[id] then regressed[#regressed + 1] = id end
    end
    local differ = screens(false)
    if #regressed > 0 then
        print(
            "REGRESSED (in test/baseline.txt, now failing):\n  " .. table.concat(regressed, "\n  ")
        )
    end
    if #differ > 0 then
        print(
            "SCREENS CHANGED (diff with test/screens/<name>.txt; make screens if intended):\n  "
                .. table.concat(differ, "\n  ")
        )
    end
    if #regressed > 0 or #differ > 0 or #checkFailed > 0 then os.exit(1) end
elseif cmd == "screens" then
    screens(true)
    print("wrote test/screens/")
elseif cmd == "baseline" then
    local _, _, _, passed = conformance(false)
    local f = assert(io.open("test/baseline.txt", "w"))
    f:write(table.concat(passed, "\n"), "\n")
    f:close()
    print("wrote test/baseline.txt")
elseif cmd == "bench" then
    bench()
elseif cmd == "score" then
    local pass, total = conformance(false)
    local r = bench()
    local f = assert(io.open("docs/score.tsv", "a"))
    f:write(
        ("%s\t%s\t%d/%d\t%.3f\t%.2f\t%.3f\t%.0f\n"):format(
            os.date("%Y-%m-%d %H:%M"),
            commit(),
            pass,
            total,
            r.gpuMs,
            r.calls,
            r.cpuMs,
            r.retainedKb
        )
    )
    f:close()
    print("appended to docs/score.tsv")
else
    print("usage: lua test/main.lua test [-v] | baseline | bench | score")
    os.exit(2)
end
