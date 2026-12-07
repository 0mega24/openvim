local S = require("vim.state")
local M = {}

M.cfg = {
    showNumbers  = true,
    relativeNums = true,
    cursorLine   = true,
    colorColumn  = 80,
    tabWidth     = 2,
    scrollOff    = 5,
    timeoutLen   = 1000,  -- ms a key that may start a longer mapping waits for the next
    hlSearch     = true,  -- highlight every match of the last search (Neovim's default)
    syntax       = nil,   -- nil = auto-detect, "lua", or "text"
}

function M.numWidth()
    if not M.cfg.showNumbers then return 0 end
    return #tostring(#S.buf) + 1
end

-- Load a vimrc-style file: execute each non-comment line as an ex command.
-- Runs each line of a vimrc text as an ex command; blank lines and " comments are skipped.
function M.applyText(text)
    local cmd = require("vim.command") -- late: command requires this module
    for rawline in text:gmatch("[^\r\n]+") do
        local line = rawline:match("^%s*(.-)%s*$")
        if line ~= "" and not line:match('^"') then
            pcall(cmd.execCommand, line)
        end
    end
end

function M.loadVimrc(path)
    local f = io.open(path, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    M.applyText(text)
end

return M
