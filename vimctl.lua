-- vimctl: changes a running openvim on this computer (installed to /usr/bin/vimctl).
--   vimctl set <option> [value]   vimctl set tabWidth 4 | vimctl set nonu | vimctl set ts=4
--   vimctl cmd <ex command>       vimctl cmd ':w'
-- It sends the signal openvim_ctl; openvim reads it between keys.
local computer = require("computer")

local args = { ... }
local verb = args[1]
if verb == "set" and args[2] then
    computer.pushSignal("openvim_ctl", "vimctl", "set", args[2], args[3])
elseif verb == "cmd" and args[2] then
    computer.pushSignal("openvim_ctl", "vimctl", "cmd", table.concat(args, " ", 2))
else
    io.stderr:write("usage: vimctl set <option> [value] | vimctl cmd <ex command>\n")
    return 1
end
