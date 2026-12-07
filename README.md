# openvim

A Vim-like text editor for [OpenComputers](https://github.com/MightyPirates/OpenComputers), written in Lua (OpenOS, Lua 5.2 or 5.3).

## Install

Paste this into your OC shell (requires an internet card):

```
wget https://raw.githubusercontent.com/0mega24/openvim/main/install.lua install.lua && lua install.lua
```

To install a specific branch or tag:

```
lua install.lua dev
```

Files are installed to `/usr/bin/openvim` and `/usr/lib/vim/`.

## Usage

```
openvim <file>
openvim newfile.lua
openvim --set ts=4 --set nonu --cmd ':42' file.lua
```

| Option | Does |
|--------|------|
| `--set {option}` | `:set {option}` before the file opens (any number of times) |
| `--cmd ':{command}'` / `-c` | Runs the ex command after the file opened (any number of times) |
| `--config pastebin:{id}` | Loads a config from pastebin (see Configuration) |

`vimctl` changes a running openvim on the same computer, for scripts and other programs (an rc
service, an event handler): `vimctl set tabWidth 4`, `vimctl set nonu`, `vimctl cmd ':w'`. It sends
the signal `openvim_ctl`, which openvim reads between keys.

---

## Modes

openvim is modal, like Vim. The current mode is shown in the status bar at the bottom of the screen.

| Mode | How to enter |
|------|-------------|
| **Normal** | Default mode. `Ctrl+[` from any other mode (Minecraft keeps the real `Esc` key) |
| **Insert** | `i`, `a`, `I`, `A`, `o`, `O`, `gI`, `s`, `S`, `C`, `c{motion}` |
| **Replace** | `R`: typed characters overwrite the text |
| **Visual** | `v` (characters), `V` (lines), `Ctrl+v` (block); `gv` selects the last selection again |
| **Command** | `:` |
| **Search** | `/` or `?` |

Commands take a count (`3w`, `2dd`, `d3w`, `3iab<Ctrl+[>`, `5.`) and a register (`"ayy`, `"ap`).

---

## Normal Mode

### Motions

| Key | Action |
|-----|--------|
| `h` `j` `k` `l`, arrow keys | Left, down, up, right (`j`/`k` keep the column) |
| `w` `W` / `b` `B` | Next / previous word (`W`, `B`: whitespace-delimited WORD) |
| `e` `E` / `ge` `gE` | End of next / previous word |
| `0` `Home`, `^`, `$` `End` | Start of line, first non-blank, end of line |
| `+` `Enter` / `-` / `_` | First non-blank of next / previous / current line |
| `gg` `G`, `{n}G`, `{n}gg` | First line, last line, line n |
| `H` `M` `L` | Top, middle, bottom line of the screen |
| `{` `}` | Previous / next blank line (paragraph) |
| `f{c}` `F{c}` `t{c}` `T{c}` | To / till character `c` on the line; `;` `,` repeat |
| `%` | Matching bracket (`(` `)` `[` `]` `{` `}`) |
| `n` `N` `*` `#` | Next / previous match, word under cursor forward / backward |
| `` `{a-z} `` `'{a-z}` | Jump to mark (exact position / its line) |
| `Ctrl+f` `Ctrl+b`, `PageDown` `PageUp` | Page down / up |
| `Ctrl+d` `Ctrl+u` | Half page down / up |
| `zz` `zt` `zb` | Scroll so the line is in the centre / at the top / at the bottom |

### Operators

An operator works on the text of any motion or text object: `d3w`, `ci(`, `y}`, `gUiw`, `>ip`, `d/end<Enter>`.
Doubled, it works on lines: `dd`, `3yy`, `cc`, `>>`, `g~~`.

| Operator | Action |
|----------|--------|
| `d` | Delete |
| `c` | Change (delete, then insert) |
| `y` | Yank (copy) |
| `>` `<` | Indent / dedent lines |
| `g~` `gu` `gU` | Toggle case / lowercase / uppercase |

Text objects (after an operator or in visual mode; `i` is inside, `a` includes the delimiters or blanks):

| Object | Selects |
|--------|---------|
| `iw` `aw`, `iW` `aW` | word, WORD |
| `i"` `a"`, `i'` `a'`, `` i` `` `` a` `` | quoted string on the line |
| `i(` `a(` (`ib` `ab`), `i{` `a{` (`iB` `aB`), `i[` `a[`, `i<` `a<` | bracket block (nested blocks count) |
| `ip` `ap` | paragraph (lines) |

### Editing

| Key | Action |
|-----|--------|
| `x` `X` | Delete character under / before cursor |
| `D` `C` `Y` `S` `s` | `d$`, `c$`, `yy`, `cc`, `cl` |
| `r{c}` | Replace character(s) under cursor with `c` (`3rx` replaces three) |
| `~` | Toggle case of character(s) under cursor |
| `J` / `gJ` | Join lines with one space / as they are |
| `p` `P` | Put after / before the cursor (below / above for lines) |
| `Ctrl+a` `Ctrl+x` | Add / subtract the count to the number at or after the cursor |
| `.` | Repeat the last change (a count replaces its count); after a visual change, the same change on as much text from the cursor |
| `u` / `Ctrl+r` | Undo / redo |
| `Ctrl+l` | Redraw the screen |
| Paste (Insert key or middle click in Minecraft) | The clipboard text goes in as it is: at the cursor in insert mode, after it in normal mode, into the command line |
| `ZZ` / `ZQ` | Save and quit / quit without saving |

### Registers, marks and macros

| Key | Action |
|-----|--------|
| `"{a-z}` before a yank, delete or put | Use register a-z (`"ayy`, `"ap`) |
| `"{A-Z}` | Append to register a-z |
| `"_` | Black hole: delete without changing any register |
| `"0` | The last yank |
| `"1`-`"9` | The last nine deletes of a line or more (`"1` is the newest) |
| `"-` | The last delete within one line |
| `m{a-z}` | Set a mark |
| `q{a-z}` ... `q` | Record a macro into a register |
| `@{a-z}`, `@@` | Play a macro (with a count: `3@a`), play the last one again |

### Search

| Key | Action |
|-----|--------|
| `/` `?` | Search forward / backward |
| `n` `N` | Next match in the same / opposite direction |
| `*` `#` | Whole word under cursor, forward / backward |
| `:noh` | Hide the match highlight until the next search |

Every match of the last search is highlighted (`:set nohls` turns this off).
Patterns are Lua patterns (e.g. `/func` finds "func", `/[%d]+` finds numbers).

---

## Visual Mode

Motions and text objects extend the selection; `o` moves to its other end. Then:

| Key | Action |
|-----|--------|
| `d` `x` / `y` / `c` `s` | Delete / yank / change the selection |
| `D` `X` / `Y` / `C` `S` `R` | The same on whole lines |
| `~` `u` `U` | Toggle case / lowercase / uppercase |
| `>` `<` | Indent / dedent lines (a count shifts more) |
| `J` / `gJ` | Join the lines |
| `r{c}` | Replace every selected character with `c` |
| `I` / `A` (block) | Insert before / append after the block on every line (`$A`: at each line end); `c` on a block also changes every line |
| `:` | Command line for the selected lines (`:'<,'>`) |
| `v` `V` `Ctrl+v` | Change the kind of selection (the same key leaves visual mode) |

---

## Insert Mode

| Key | Action |
|-----|--------|
| `Ctrl+[` | Return to Normal mode (a count repeats the text: `3ia<Ctrl+[>`) |
| `Backspace` / `Delete` | Delete character before / under cursor |
| `Enter` | New line (keeps the indent) |
| `Tab` | Insert spaces (width set by `tabwidth`) |
| `Ctrl+w` / `Ctrl+u` | Delete word before cursor / to the start of the line |
| arrow keys, `Home`, `End` | Move cursor |

---

## Command Mode (`:`)

Enter with `:` from Normal mode. Confirm with `Enter`, cancel with `Ctrl+[`.

### Ranges

Commands that work on lines take a range before the name: `:%d`, `:2,5y`, `:.,$s/a/b/`, `:'a,'b>`.
An address is `.` (current line), `$` (last line), a number, or a mark `'a`, with optional `+n` / `-n`.
`%` is the whole file. Without a range a command works on the current line (`:g` and `:sort` on the whole file).

### File Commands

| Command | Action |
|---------|--------|
| `:w` | Save current file |
| `:w <file>` | Save to a different file |
| `:e <file>` | Open file (creates it if it doesn't exist) |
| `:e` | Reload current file from disk |
| `:q` | Quit (refuses if there are unsaved changes) |
| `:q!` | Quit without saving |
| `:wq` or `:x` | Save and quit |
| `:source <file>` | Load a vimrc-style config file |

### Line Commands

| Command | Action |
|---------|--------|
| `:{n}`, `:+{n}`, `:-{n}` | Go to line n, n lines down, n lines up |
| `:d` / `:y` | Delete / yank the lines |
| `:m {address}` / `:t {address}` | Move / copy the lines to below the address (`:m0`, `:t.`, `:m+1`) |
| `:j` | Join the lines |
| `:>` / `:<` | Indent / dedent the lines |
| `:s/pat/repl/` | Replace the first match on each line (`g` flag: every match) |
| `:g/pat/cmd` / `:v/pat/cmd` | Run `cmd` on each line that matches / does not match (`:g/TODO/d`) |
| `:norm {keys}` | Type keys in Normal mode on each line (`:%norm A;`) |
| `:sort`, `:sort!` | Sort the lines, reverse with `!` |

Patterns are Lua patterns. `:g` and `:norm` over many lines undo as one change.

### Settings

| Command | Action |
|---------|--------|
| `:set number` / `:set nu` | Show line numbers |
| `:set nonumber` / `:set nonu` | Hide line numbers |
| `:set rnu` | Use relative line numbers |
| `:set nornu` | Use absolute line numbers |
| `:set cursorline` / `:set cul` | Highlight current line |
| `:set hlsearch` / `:set hls` | Highlight the matches of the last search (on; `nohls` off) |
| `:set nocursorline` / `:set nocul` | Remove current-line highlight |
| `:set syntax=lua` | Force Lua syntax highlighting |
| `:set syntax=text` | Disable syntax highlighting |
| `:set colorcolumn={n}` | Show a ruler at column n |
| `:set tabstop={n}` / `:set ts={n}` | Set tab/indent width |
| `:set scrolloff={n}` / `:set so={n}` | Lines to keep above/below cursor |
| `:set sidescroll={n}` / `:set ss={n}` | Columns to scroll when the cursor leaves the side: 0 (default, Vim) jumps half a screen, 1 scrolls one column (Neovim) |
| `:set timeoutlen={n}` / `:set tm={n}` | Milliseconds to wait for the rest of a mapping |
| `:set filetype={ft}` / `:set ft={ft}` | Set the file type (`lua`, `json`, `csv`, `markdown`, `text`) |
| `:set statusline={fmt}` / `:set stl={fmt}` | Your own status bar (see Status Bar) |
| `:colorscheme {name}` / `:colo {name}` | Colours: `default`, or `tier2` (only the 16 colours of a tier 2 GPU) |
| `:set {option}!` / `:set {option}?` | Toggle / show an option |
| `:set` | List every setting |

`:set` also takes the config names that `:set` alone lists (`:set tabWidth=4`), and several
options at once (`:set nonu ts=4`).

---

## Key Help

| Command | Action |
|---------|--------|
| `:help` / `:h` | A page with the keys, your mappings, plugin commands and settings |
| `:map` / `:nmap` ... with no keys | The mappings |
| `:set` | The settings |

On the page, `j` `k` `Ctrl+d` `Ctrl+u` `g` `G` scroll and `q` closes it. While a command waits for
more keys, the status bar shows the keys typed so far and what may follow (after `g`:
`gg top  gJ join ...`).

---

## Key Mappings

| Command | Mode |
|---------|------|
| `:nnoremap {lhs} {rhs}` / `:nmap` | Normal |
| `:vnoremap {lhs} {rhs}` / `:vmap` (`:xnoremap`) | Visual |
| `:inoremap {lhs} {rhs}` / `:imap` | Insert |
| `:noremap {lhs} {rhs}` / `:map` | Normal and visual |
| `:nunmap {lhs}`, `:vunmap`, `:iunmap`, `:unmap` | Remove a mapping |

`{lhs}` and `{rhs}` use key names: `<CR>` `<Esc>` `<BS>` `<Tab>` `<Space>` `<Up>` `<C-x>` `<lt>` and
`<leader>` (set with `:let mapleader = " "`, default `\`). The `nore` forms do not map their result again.
A mapping can run an ex command or Lua (`S` is the editor state):

```
let mapleader = " "
nnoremap <leader>w :w<CR>
inoremap jk <Esc>
nnoremap <leader>t :lua S.message = os.date()<CR>
```

When the typed keys can still become a longer mapping, openvim waits for the next key, as Vim
does. After `timeoutlen` ms (default 1000) with no key, the longest mapping that matches runs.
Macros record the keys as typed, and `.` repeats the change the mapping made.

---

## Configuration (`.vimrc`)

openvim loads `/home/.vimrc` on startup if it exists. Every line runs as an ex command (`:set`, mappings, `:let mapleader`); `/etc/openvim/vimrc.template` shows them all:

```
set rnu
set tabstop=4
set colorcolumn=100
set syntax=lua
```

`:source {file}` runs another config file. `:source pastebin:{id}` (or `openvim --config
pastebin:{id}`) gets `https://pastebin.com/raw/{id}` through the internet card and shows it:
`y` applies it, `n` or `q` cancels. Read the config before you apply it: a line can run Lua (`:lua`).

---

## Plugins

A plugin is a Lua file in `/home/.vim/plugin/` (loaded at start) or `/home/.vim/ftplugin/<type>.lua`
(loaded the first time a file of that type opens). It gets the plugin API as its argument:

```lua
local api = ...
api.command("Upper", function(args, line1, line2)          -- :[range]Upper
    local lines = api.lines(line1, line2)
    for i, l in ipairs(lines) do lines[i] = l:upper() end
    api.setLines(line1, line2, lines)                       -- one undo step
end, "upper-case the lines")
api.map("n", "<Space>h", function() api.message("hello") end)
api.on("save", function(path) end)                          -- also "open" and "key"
```

The API also has `syntax` and `filetype` (highlighting for a new file type), `cursor`, `setCursor`,
`view` (a page like `:help`), `exec` (an ex command) and `feed` (keys).
`test/home/.vim/plugin/hello.lua` is a complete example; spec/decisions/0004-plugins.md has the rules.

---

## File-type Tools

Loaded the first time a file of the type opens (by extension, or `:set ft=`).

| Type | Commands and keys |
|------|-------------------|
| JSON (`.json`) | `:JsonCheck` checks the file and moves to the first error; `:JsonFormat [indent]` pretty-prints (key order and text kept); `:JsonMinify` writes one line. All take a range. Keys, strings, numbers and literals are highlighted. |
| CSV (`.csv`, `.tsv`; `,` `;` or tab) | `:CsvAlign` pads the columns, `:CsvShrink` removes it; `:CsvSort {n}` sorts by column n below the header (numbers by value, `!` reverses, a range sorts those lines); `]c` / `<Tab>` and `[c` move by field; `:CsvColumn` names the column. Each column has its own colour. |
| Markdown (`.md`) | Enter on a list item starts the next one (`-`, `1.`, `- [ ]`; Enter on an empty item ends the list); `:MdOutline` lists the headings (Enter jumps); `:MdPreview` shows the text as it reads (wrapped, bullets, code blocks, quotes). Headings, lists, code, bold and links are highlighted. |

---

## Status Bar

```
 NORMAL  myfile.lua [+]           lua  42:17
 ╰─ mode ─╯ ╰─ filename ─╯  ╰─ syntax ─╯  ╰─ line:col ─╯
```

`[+]` appears when there are unsaved changes. Errors show in red.

`:set statusline={fmt}` replaces it. Items: `%f` file, `%m` `[+]`, `%y` `[type]`, `%M` mode,
`%l` line, `%c` column, `%L` lines, `%p` percent, `%%` a `%`; `%=` splits the left and right
parts. Write a space as `\ `: `:set stl=%M\ %f%m%=%l/%L\ %p%%`.

---

## Syntax Highlighting

Lua syntax is detected automatically for `.lua` files and includes:

- Keywords (`if`, `while`, `function`, …)
- Built-ins (`print`, `require`, `pairs`, …)
- OpenComputers API names (`component`, `gpu`, `term`, `event`, …) — plus any hardware attached at runtime
- Function calls
- Strings, numbers, and comments (including multi-line `--[[ ]]`)

---

## Differences from Vim

openvim follows Vim (checked against Neovim by its test suite), but it is not a full Vim:

- Patterns are Lua patterns, not Vim regular expressions
- No split windows, tabs or buffers list
- No system clipboard
- No tag objects (`it`, `at`)
