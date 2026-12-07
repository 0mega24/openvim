-- Copies this checkout onto an OC hard drive folder on the host, in install.lua's layout.
-- Usage: lua test/oc_install.lua <drive folder>   (Ocelot keeps each drive as a host folder)
-- The file list is read from install.lua, so both installers stay the same.
local drive = assert(arg[1], "usage: lua test/oc_install.lua <drive folder>")
assert(io.open(drive .. "/init.lua"), drive .. " is not an OpenOS drive (no init.lua)"):close()

local function read(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("a")
    f:close()
    return s
end

local function write(path, s)
    assert(os.execute(("mkdir -p '%s'"):format(path:match("^(.*)/"))))
    local f = assert(io.open(path, "wb"))
    f:write(s)
    f:close()
end

local n = 0
for src, dst in read("install.lua"):gmatch('{%s*"([^"]+)",%s*"(/[^"]+)"%s*}') do
    write(drive .. dst, read(src))
    n = n + 1
end
assert(n > 0, "no file list found in install.lua")

-- Like install.lua's fresh install: seed the config, but never overwrite one that exists.
local vimrc = drive .. "/home/.vimrc"
local f = io.open(vimrc)
if f then
    f:close()
else
    write(vimrc, read("vimrc.template"))
end
print(("installed %d files to %s"):format(n, drive))
