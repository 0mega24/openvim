# Plugins

Add your own commands, mappings and highlighting. A plugin is a Lua file that gets the plugin
API as its argument (`local api = ...`). It runs one time:

| File | Loads |
|---|---|
| `/home/.vim/plugin/*.lua` | At start, in name order |
| `/usr/lib/vim/ftplugin/<type>.lua` | The first time that a file of that type opens (openvim ships `json`, `csv` and `markdown`) |
| `/home/.vim/ftplugin/<type>.lua` | After the shipped plugin of that type |

Filetype plugins load late, so a small machine holds only the code that it uses. If a plugin
fails, the status bar shows the error and openvim continues.
[spec/decisions/0004-plugins.md](../spec/decisions/0004-plugins.md) records the design.
[test/home/.vim/plugin/hello.lua](../test/home/.vim/plugin/hello.lua) is a complete example.

A short plugin:

```lua
local api = ...
api.command("Upper", function(args, line1, line2) -- :[range]Upper
    local lines = api.lines(line1, line2)
    for i, l in ipairs(lines) do lines[i] = l:upper() end
    api.setLines(line1, line2, lines) -- one undo step
end, "upper-case the lines")
api.map("n", "<Space>h", function() api.message("hello") end)
```

## Commands and mappings

| Function | Does |
|---|---|
| `api.command(name, fn, desc)` | Adds `:Name`. Names start with a capital letter. `fn(args, line1, line2, bang, hadRange)`: `args` is the text after the name; without a range, `line1` and `line2` are the cursor line. `:help` shows `desc`. |
| `api.map(mode, lhs, rhs, desc)` | Maps keys. `mode` is `"n"`, `"v"`, `"i"` or more than one (`"nv"`). `rhs` is keys (as `:noremap`) or a function. In a filetype plugin, the mapping works only in files of that type. |
| `api.on(event, fn)` | Runs `fn` on an event: `"open"` (`fn(path)`), `"save"` (`fn(path)`), or `"key"` (`fn(key, mode)`; when it returns true, the key is used and the editor does not get it) |
| `api.exec(cmd)` | Runs an ex command (without the `:`) |
| `api.feed(keys)` | Types keys, in key notation (`"<CR>- "`). Mappings do not apply. |

## Text and cursor

| Function | Does |
|---|---|
| `api.lines(r1, r2)` | A copy of lines `r1` to `r2` (the default is all lines) |
| `api.setLines(r1, r2, lines)` | Replaces lines `r1` to `r2` with `lines`, as one undo step. `r2 = r1 - 1` inserts before `r1`. |
| `api.setLine(row, text)` | Replaces one line as part of the change in progress (no undo step of its own: use it in insert mode) |
| `api.cursor()` | The cursor: `row, col` |
| `api.setCursor(row, col)` | Moves the cursor (openvim keeps it in the text) |
| `api.filename()` | The path of the file, or nil |

## Screen

| Function | Does |
|---|---|
| `api.message(text, isError)` | Shows `text` in the status bar (in red when `isError` is true) |
| `api.view(v)` | Opens a full-screen page, as `:help` does (see below) |
| `api.syntax(type, tokenizer, stateless)` | Adds highlighting for a file type (see below) |
| `api.filetype(ext, type)` | Files that end in `.ext` have the file type `type` |

A page (`api.view`) is a table:

- `title`: the text in the bottom bar.
- `lines`: a list. Each line is a string or a list of runs `{ text, fg, bg }` (colours as
  `0xRRGGBB`; `bg` is optional).
- `sel` (optional): the selected line. With `sel`, `j` and `k` move the selection and Enter
  calls `onEnter(index)`.
- `onKey(key)` (optional): it gets each key first. When it returns true, the page does not use
  the key.

`q` and `Ctrl+[` close the page.

A tokenizer is `function(line, state)`. It returns a list of segments `{ col = n, text = s,
color = c }` and the state at the end of the line (for example, inside a multi-line comment).
openvim keeps the state at the start of each line, so it draws a line without the lines
before it. For a type that has no state across lines, give `stateless = true`: openvim then
keeps no state.

## Values

| Field | Is |
|---|---|
| `api.state` | The editor state (`vim/state.lua`): `buf`, `cy`, `cx`, `mode`, ... Read it; change it only through the functions above. |
| `api.config` | The settings that `:set` changes (`tabWidth`, `showNumbers`, ...) |
| `api.colors` | The syntax colours: `normal`, `keyword`, `string`, `comment`, `number`, `func`, `builtin`, `ocapi`. `:colorscheme` changes them, so read them when you draw. |

## Example: a word count

```lua
-- /home/.vim/plugin/count.lua
local api = ...
api.command("Count", function(_, line1, line2)
    local words = 0
    for _, line in ipairs(api.lines(line1, line2)) do
        for _ in line:gmatch("%S+") do words = words + 1 end
    end
    api.message(words .. " words")
end, "count the words (in a range)")
```

`:Count` counts the words on the cursor line, and `:%Count` counts the words in the file.
