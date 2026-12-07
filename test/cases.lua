-- Reads and writes case files. Runs in Lua 5.3 (harness) and in Neovim's LuaJIT (oracle).
--
-- A file is a list of blocks:
--   == <name>          starts a block; names are unique in a file
--   <field>: <value>   keys (cases), cursor and mode (expected results)
--   |<text>            one buffer line
-- Blank lines and lines that start with # are ignored.
local M = {}

function M.read(path)
    local f = assert(io.open(path, "r"))
    local blocks, cur = {}, nil
    for line in f:lines() do
        local name = line:match("^== (.+)$")
        if name then
            cur = { name = name, lines = {} }
            blocks[#blocks + 1] = cur
        elseif line:sub(1, 1) == "|" then
            cur.lines[#cur.lines + 1] = line:sub(2)
        elseif line:match("^%w+:") then
            local key, value = line:match("^(%w+):%s?(.*)$")
            cur[key] = value
        elseif not (line == "" or line:sub(1, 1) == "#") then
            error(path .. ": cannot read line: " .. line)
        end
    end
    f:close()
    return blocks
end

-- Expected-result block text: cursor is "row col" (1-based), mode is n, i, v or c.
function M.result(name, lines, row, col, mode)
    local out = { "== " .. name, "cursor: " .. row .. " " .. col, "mode: " .. mode }
    for _, l in ipairs(lines) do
        out[#out + 1] = "|" .. l
    end
    return table.concat(out, "\n")
end

return M
