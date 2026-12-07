# openvim

A Vim-like text editor for [OpenComputers](https://github.com/MightyPirates/OpenComputers).
It runs in OpenOS on Lua 5.2 or 5.3. On a tier 2 machine with 384 KB of memory it edits files
of up to about 1,000 lines.

![Search, change a word, repeat it with dot, comment lines with a block insert, undo](docs/media/editing.gif)

- **Vim editing:** motions, operators with motions and text objects (`d3w`, `ci(`, `gUiw`),
  counts, registers, marks, macros, dot repeat, and undo/redo.
- **Visual modes:** characters, lines and blocks (`Ctrl+v`, then `I`, `A` or `c` on every line).
- **Search:** `/ ? n N * #`, with every match highlighted. Ex commands take ranges:
  `:s`, `:g`, `:norm`, `:m`, `:t`, `:sort`.
- **Key mappings and a leader key:** `.vimrc`, `:map` family, and Lua in mappings.
- **Built-in help:** `:help`, and hints in the status bar while a command waits for more keys.
- **File-type tools:** JSON (check, format, minify), CSV (align, sort, field motions) and
  Markdown (list continuation, outline, preview).
- **Plugins:** Lua files in `/home/.vim` that add commands, mappings, hooks and highlighting.
- **Light on the machine:** it draws only the cells that changed (on average 6.3 ms of tier 3
  GPU time per key in the bench) and loads tools only when a file needs them.

Its test suite checks openvim against Neovim: 214 cases of keys and their results.

## Install

Type this in the OpenOS shell (you need an internet card):

```
wget https://raw.githubusercontent.com/0mega24/openvim/main/install.lua install.lua && lua install.lua
```

[`programs.cfg`](programs.cfg) is the package definition for
[OPPM](https://ocdoc.cil.li/tutorial:program:oppm).

| Command | Does |
|---|---|
| `lua install.lua update` | Updates the program and keeps your `/home/.vimrc` |
| `lua install.lua <branch>` | Installs from another branch or tag |
| `openvim-uninstall` | Removes openvim (it asks before it removes your `.vimrc`) |

The installer puts the program in `/usr/bin/openvim` and the modules in `/usr/lib/vim/`.

## Start

```
openvim file.lua
openvim --set ts=4 --set nonu --cmd ':42' file.lua
```

| Option | Does |
|---|---|
| `--set {option}` | Runs `:set {option}` before the file opens (you can give it more than once) |
| `--cmd ':{command}'`, `-c` | Runs the ex command after the file opens (you can give it more than once) |
| `--config pastebin:{id}` | Shows a config from pastebin. Then `y` applies it (see [Configuration](#configuration)) |

Minecraft keeps the real `Esc` key, so **`Ctrl+[` is Esc** in openvim.
Type `:help` for a page of all the keys, your mappings and the settings. The full reference
is [docs/keys.md](docs/keys.md).

## Tour

### Help while you type

When a key waits for more keys (`d`, `g`, `"`, ...), the status bar shows what can follow.
`:help` opens a page with all the keys, your mappings, the plugin commands and the settings.

![The hints for d and g in the status bar, then the :help page](docs/media/help.gif)

### JSON

`:JsonFormat [indent]` pretty-prints a file and keeps the key order and the text of each value.
`:JsonMinify` writes it on one line. `:JsonCheck` finds the first error and moves the cursor to it.

![A one-line JSON file formatted, a comma deleted, :JsonCheck goes to the error](docs/media/json.gif)

### CSV

Each column has its own colour. `:CsvAlign` pads the columns and `:CsvShrink` removes the
padding. `:CsvSort {n}` sorts by column n and keeps the header (`!` reverses; numbers sort by
value). `<Tab>`, `]c` and `[c` move by field, and `:CsvColumn` shows the column's name.
openvim finds the delimiter (`,`, `;` or tab) from the first line.

![CSV aligned, sorted by value, field motion and :CsvColumn](docs/media/csv.gif)

### Markdown

When you press Enter on a list item, the next item starts (`-`, `1.`, `- [ ]`). Enter on an
empty item ends the list. `:MdOutline` lists the headings, and Enter goes to the selected one.
`:MdPreview` shows the text as it reads.

![List items continued, the preview, the outline](docs/media/markdown.gif)

### Settings and colours

`:set` alone lists the settings. `:set statusline=` makes your own status bar.
`:colorscheme tier2` uses only the 16 colours that a tier 2 GPU can show.

![Absolute numbers, a custom status line, the tier 2 colours, the settings list](docs/media/settings.gif)

## Configuration

At start, openvim runs each line of `/home/.vimrc` as an ex command.
`/etc/openvim/vimrc.template` shows the settings you can use:

```
set rnu
set tabstop=4
set sidescroll=1
let mapleader = " "
nnoremap <leader>w :w<CR>
inoremap jk <Esc>
```

- `:source {file}` runs another config file.
- `:source pastebin:{id}` gets `https://pastebin.com/raw/{id}` through the internet card and
  shows it first. `y` applies it, and `n` or `q` cancels. Read the config before you apply
  it, because a line can run Lua (`:lua`).
- `vimctl` changes an openvim that is running on the same computer, for example from a script
  or an event handler: `vimctl set tabWidth 4`, `vimctl cmd ':w'`.

## Plugins

A plugin is a Lua file in `/home/.vim/plugin/`, which loads at start. A plugin in
`/home/.vim/ftplugin/<type>.lua` loads the first time that you open a file of that type.
The plugin gets the plugin API as its argument:

```lua
local api = ...
api.command("Upper", function(args, line1, line2) -- :[range]Upper
    local lines = api.lines(line1, line2)
    for i, l in ipairs(lines) do lines[i] = l:upper() end
    api.setLines(line1, line2, lines) -- one undo step
end, "upper-case the lines")
api.map("n", "<Space>h", function() api.message("hello") end)
```

[docs/plugins.md](docs/plugins.md) describes the full API. The JSON, CSV and Markdown tools
are plugins too (`vim/ftplugin/`).

## Differences from Vim

openvim follows Vim's behaviour, and its tests check it against Neovim. It is not a full Vim:

- Patterns are Lua patterns, not Vim regular expressions.
- It has no split windows, tabs or buffer list.
- It has no system clipboard registers. Paste (the Insert key or a middle click in
  Minecraft) types the clipboard text.
- It has no tag text objects (`it`, `at`).
- `sidescroll` is 0 by default (Vim). Neovim uses 1; `:set ss=1` gives that behaviour.

## Development

openvim is developed outside the game. A host test harness runs `openvim.lua` unchanged on a
fake OpenComputers machine. Neovim gives the expected results, and a score measures the GPU
cost of each key. [Ocelot Desktop](https://gitlab.com/cc-ru/ocelot/ocelot-desktop) is the
real-machine check. [docs/development.md](docs/development.md) describes the work loop, and
[docs/architecture.md](docs/architecture.md) describes how the editor works.

```
nix develop      # Lua 5.3, Neovim, StyLua, luacheck, ffmpeg
make check       # format, lint, package lists, tests (the merge gate)
make score       # GPU and CPU cost per key, appended to docs/score.tsv
```
