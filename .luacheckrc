-- Lua 5.3 as OpenComputers runs it.
std = "lua53"
max_line_length = 100
-- The harness and the oracle script run on the host with their own globals.
files["test/oracle.lua"] = { globals = { "vim" } }
-- OpenOS adds os.sleep.
read_globals = { os = { fields = { "sleep" } } }
