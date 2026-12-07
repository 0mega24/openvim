-- A sample openvim plugin (spec/decisions/0004-plugins.md). Put plugins in /home/.vim/plugin/.
local api = ...

-- :Hello [name] shows a greeting.
api.command(
    "Hello",
    function(args) api.message("hello, " .. (args ~= "" and args or "you")) end,
    "greet"
)

-- :[range]Upper makes the lines upper case (one undo step).
api.command("Upper", function(_, line1, line2)
    local lines = api.lines(line1, line2)
    for i, l in ipairs(lines) do
        lines[i] = l:upper()
    end
    api.setLines(line1, line2, lines)
end, "upper-case the lines")

-- <Space>h runs a function.
api.map("n", "<Space>h", function() api.message("hello, mapping") end, "say hello")
