-- Turns vim key notation ("dw", "ciwfoo<Esc>", "<C-d>") into OC key_down events.
-- <Esc> becomes Ctrl+[ because Minecraft takes the Esc key; openvim reads Ctrl+[ as Esc.
local K = require("fake_oc").keys

local named = {
    Esc = { ctrl = true, char = 27, code = K.lbracket },
    CR = { char = 13, code = K.enter },
    BS = { char = 8, code = K.back },
    Tab = { char = 9, code = K.tab },
    Space = { char = 32, code = K.space },
    Del = { char = 0, code = K.delete },
    Up = { char = 0, code = K.up },
    Down = { char = 0, code = K.down },
    Left = { char = 0, code = K.left },
    Right = { char = 0, code = K.right },
    Home = { char = 0, code = K.home },
    End = { char = 0, code = K["end"] },
    PageUp = { char = 0, code = K.pageUp },
    PageDown = { char = 0, code = K.pageDown },
    lt = { char = 60, code = 0 },
}

local function plain(ch) return { char = ch:byte(), code = K[ch:lower()] or 0 } end

-- Returns a list of {char, code, ctrl} events, {clip = text} for <Paste>text</Paste> (a
-- clipboard signal; <CR> in it is a line break) and {signal = {name, args...}} for
-- <Signal>name arg ...</Signal> (computer.pushSignal; arguments split at spaces).
return function(notation)
    local events, i = {}, 1
    while i <= #notation do
        local clip, after = notation:match("^<Paste>(.-)</Paste>()", i)
        local signal, sigAfter = notation:match("^<Signal>(.-)</Signal>()", i)
        local name, stop = notation:match("^<([%w%-]+)>()", i)
        local ev
        if signal then
            local parts = {}
            for w in signal:gmatch("%S+") do
                parts[#parts + 1] = w
            end
            ev, stop = { signal = parts }, sigAfter
        elseif clip then
            ev, stop = { clip = clip:gsub("<CR>", "\n") }, after
        elseif name and named[name] then
            ev = named[name]
        elseif name and name:match("^C%-%a$") then
            local letter = name:sub(3):lower()
            ev = { ctrl = true, char = letter:byte() - 96, code = K[letter] }
        else
            ev, stop = plain(notation:sub(i, i)), i + 1
        end
        events[#events + 1] = {
            char = ev.char,
            code = ev.code,
            ctrl = ev.ctrl or false,
            clip = ev.clip,
            signal = ev.signal,
        }
        i = stop
    end
    return events
end
