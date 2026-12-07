-- Plays every case in real Neovim and writes the expected results (golden files).
-- Usage (from the repo root): nvim --clean --headless -l test/oracle.lua test/cases/*.txt
package.path = "test/?.lua;" .. package.path
local cases = require("cases")
local api = vim.api

-- Match openvim's defaults.
vim.cmd("set autoindent expandtab tabstop=2 shiftwidth=2 softtabstop=2")
local toNormal = api.nvim_replace_termcodes("<C-\\><C-n>", true, false, true)

local function play(case)
    -- Each case starts with no mappings: Neovim's own (Y = y$ and others are not vim's) and
    -- those an earlier case typed (map.txt) are cleared, and the leader is the default.
    vim.cmd("mapclear | mapclear!")
    vim.g.mapleader = nil
    -- The case is opened from a file, as a player opens one: a buffer filled through the
    -- API keeps that fill as the line U restores (see spec/decisions/0003).
    local path = vim.fn.tempname()
    vim.fn.writefile(case.lines, path)
    vim.cmd("edit! " .. vim.fn.fnameescape(path))
    local buf = api.nvim_get_current_buf()
    for reg in ('"0123456789-abcdefghijklmnopqrstuvwxyz'):gmatch(".") do
        vim.fn.setreg(reg, {})
    end
    api.nvim_win_set_cursor(0, { 1, 0 })

    -- The snapshot runs as the last key (<Cmd> keeps the mode), so a case may end in insert,
    -- visual or cmdline mode: feeding with "!" to stay in insert would end the headless run.
    local mode, pos, lines
    _G.snap = function()
        mode = api.nvim_get_mode().mode:sub(1, 1)
        pos = api.nvim_win_get_cursor(0)
        lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    end
    -- <Paste>a<CR>b</Paste> is a paste from the clipboard: Neovim's own paste (vim.paste).
    local keys = case.keys:gsub("<Paste>(.-)</Paste>", function(text)
        local quoted = {}
        for line in (text:gsub("<CR>", "\n") .. "\n"):gmatch("(.-)\n") do
            quoted[#quoted + 1] = ("%q"):format(line)
        end
        return "<Cmd>lua vim.paste({" .. table.concat(quoted, ",") .. "}, -1)<CR>"
    end) .. "<Cmd>lua snap()<CR>"
    -- do_lt: see spec/decisions/0002
    api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, true, true), "xt", false)
    api.nvim_feedkeys(toNormal, "xt", false) -- back to Normal from any mode, for the next case
    vim.cmd("enew!")
    api.nvim_buf_delete(buf, { force = true })
    os.remove(path)
    return cases.result(case.name, lines, pos[1], pos[2] + 1, mode)
end

for _, path in ipairs(_G.arg) do
    local out = {}
    for _, case in ipairs(cases.read(path)) do
        out[#out + 1] = play(case)
    end
    local target = path:gsub("test/cases/", "test/expected/")
    local f = assert(io.open(target, "w"))
    f:write(table.concat(out, "\n\n"), "\n")
    f:close()
    io.stdout:write(("%s: %d cases\n"):format(target, #out))
end
