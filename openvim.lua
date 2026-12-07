-- openvim: a vim-like text editor for OpenComputers (Lua 5.2)
-- Entry point. Libraries live in vim/ (installed to /usr/lib/vim/ on OC).

local term = require("term")

-- OpenOS keeps required modules until reboot. Drop openvim's own, so a reinstalled copy loads
-- on the next start and the memory comes back when the editor exits.
local function unloadModules()
    for name in pairs(package.loaded) do
        if name:match("^vim%.") then package.loaded[name] = nil end
    end
end
unloadModules()

local S      = require("vim.state")
local cfg    = require("vim.config")
local render = require("vim.render")
local fio    = require("vim.fileio")
local input  = require("vim.input")
local edit   = require("vim.edit")

local function main(args)
    -- Reset all state so reopening in the same OC session works correctly.
    -- OC caches require() results, so without this S.running stays false
    -- after the first run and the editor soft-locks on every reopen.
    S.reset()

    -- Try to load user vimrc on startup.
    pcall(cfg.loadVimrc, "/home/.vimrc")
    pcall(cfg.loadVimrc, "/etc/vim/vimrc")
    require("vim.plugin").startup()

    if args and args[1] then
        fio.cmdOpen(args[1])
    else
        S.message = "openvim  :e <file> open  :q quit  /pat search  Ctrl+[ normal"
    end

    -- The shell's colours, given back at exit: the renderer leaves the GPU in its own.
    local gpu = require("component").gpu
    local fg0, bg0 = gpu.getForeground(), gpu.getBackground()
    term.clear()

    while S.running do
        render.render()

        -- Keys that may start a longer mapping wait 'timeoutlen' for the next key.
        local evType, _, a1, a2, a3
        if input.waiting() then
            evType, _, a1, a2, a3 = term.pull(cfg.cfg.timeoutLen / 1000)
        else
            evType, _, a1, a2, a3 = term.pull()
        end

        if evType == nil and input.waiting() then
            local ok, err = pcall(input.timeout)
            if not ok then S.message = tostring(err) end
            edit.clampCursor()
        elseif evType == "key_down" then
            S.message, S.messageErr = "", false
            local tok = input.token(a1, a2)
            if tok then
                local ok, err = pcall(function()
                    input.feed(tok)
                    edit.clampCursor()
                end)
                if not ok then S.message = tostring(err) end
            end

        elseif evType == "clipboard" then
            local ok, err = pcall(function()
                input.paste(a1)
                edit.clampCursor()
            end)
            if not ok then S.message = tostring(err) end

        elseif evType == "touch" then
            -- a1 = screen x, a2 = screen y, a3 = mouse button (0 = left)
            -- Only move cursor on left-click; right-click is ignored.
            if a3 == 0 then
                local nw   = cfg.numWidth()
                local newY = a2 + S.scrollY
                local newX = a1 - nw + S.scrollX

                if newY >= 1 and newY <= #S.buf then
                    S.cy = newY
                    local lineLen = #S.buf[S.cy]
                    if S.mode == "insert" then
                        S.cx = math.max(1, math.min(newX, lineLen + 1))
                    else
                        S.cx = math.max(1, math.min(newX, math.max(1, lineLen)))
                    end
                    -- Clicking outside the gutter area moves cursor;
                    -- clicking on the gutter itself just moves the line.
                    if a1 <= nw then S.cx = 1 end
                end

                -- A click in visual mode extends the selection.
                -- In other modes it just repositions.
                if S.mode ~= "visual" then
                    S.message = ""
                end
            end

        elseif evType == "scroll" then
            -- a3: +1 scroll up (cursor up), -1 scroll down (cursor down)
            S.cy = math.max(1, math.min(#S.buf, S.cy - a3 * 3))
            edit.clampCursor()
        end
    end

    gpu.setForeground(fg0)
    gpu.setBackground(bg0)
    term.clear()
    term.setCursor(1, 1)
end

local args = { ... }
local ok, err = xpcall(main, debug.traceback, args) -- keep the traceback for the shell
unloadModules()
if not ok then error(err, 0) end
