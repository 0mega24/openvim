# How openvim works

Find your way in the code before you change it. openvim is about 5,600 lines of Lua in `openvim.lua` (the entry point) and `vim/` (modules).
Most design choices come from two limits of an OpenComputers machine:

- **GPU calls cost time.** Each `set`, `fill`, `copy` and colour change uses part of a call
  budget for each game tick. A program that draws too much waits for the next tick.
- **Memory is small.** A tier 2 machine has 384 KB for OpenOS, openvim and the file.

## Modules

| Module | Does |
|---|---|
| `openvim.lua` | Reads the arguments and `.vimrc`, runs the event loop (keys, clipboard, `vimctl` signals), and gives the shell its screen back at exit |
| `state.lua` | All editor state in one table `S`: buffer, cursor, mode, registers, marks, undo, render memory |
| `config.lua` | The settings (`:set`) and `.vimrc` loading |
| `input.lua` | Turns key events into key tokens, resolves mappings (with `timeoutlen`), and sends each key to the mode |
| `normal.lua` | Normal mode as a parser: count, register, operator, motion or text object |
| `motion.lua` | Motions, text objects and search |
| `edit.lua` | Buffer changes, undo and redo, registers, marks and scrolling |
| `insert.lua`, `visual.lua` | Insert/replace mode, and visual mode (characters, lines, block) |
| `command.lua` | Ex commands with ranges, `:set`, `:map`, `:source` |
| `render.lua` | Draws the frame (see below) |
| `syntax.lua` | Tokenizers by file type and the state at the start of each line |
| `fileio.lua` | Open and save |
| `view.lua` | Full-screen pages (`:help`, previews, outlines) |
| `help.lua` | Key help and the hints for keys that wait for more |
| `plugin.lua` | The plugin API and plugin loading |
| `colors.lua`, `colors/*.lua` | The interface colours and the colour schemes |
| `ftplugin/*.lua` | The JSON, CSV and Markdown tools (plugins) |

openvim loads `normal`, `visual`, `insert`, `help`, `view`, the colour schemes and
the filetype plugins only when it needs them. At start and at exit it removes its modules
from `package.loaded`, because OpenOS keeps loaded modules until a reboot.

## A key, from event to screen

1. `openvim.lua` gets a `key_down` event. `input.token` turns it into a key token in Vim
   notation (`x`, `<C-d>`, `<CR>`).
2. `input.feed` gives the token to plugin `key` hooks, then to the mapping layer. When the keys
   can still become a longer mapping, the layer waits `timeoutlen` ms for the next key.
3. The mode's handler gets the keys. Normal mode collects keys in `S.keys` until they make a
   complete command, then runs it. Changes go through `edit.lua`, which records undo.
4. `render.render` draws what changed, then the loop waits for the next event.

## Rendering

The renderer remembers what is on the screen (`S.prev*`, `S.rowText`) and draws only the
difference:

- **Layers by colour.** Rows draw in layers: base text, syntax tokens, search matches, colour
  column, then the selection and cursor. Each layer draws all cells of one colour together,
  so a frame sets each colour one time, not one time for each row.
- **Copy instead of draw.** A scroll moves the text with `gpu.copy` and draws only the rows
  that the copy did not fill. Relative line numbers move with the cursor in the same way.
  When lines are added or removed, rows that only moved are copied.
- **Merged cells.** One-character cells in one column draw as one vertical `set`. Blank cells
  of one width in rows that follow each other draw as one `fill`. Blank cells keep the current
  foreground colour.
- **Status bar.** When only the position changes, only the position is drawn.

`make bench` measures the GPU time of each key with the tier 3 call costs.
[spec/decisions/0001-score.md](../spec/decisions/0001-score.md) explains the measure.

## Undo

An undo step is a diff: the first changed line, the old lines and the number of new lines,
and the cursor. A change keeps a copy of the buffer only until the change ends. Then the copy
becomes a diff, so the undo history uses memory in proportion to the change, not to the file.
Marks move when lines are added or removed above them.

## Syntax

`syntax.tokenizers[type]` is a function `(line, state) -> segments, next state`. openvim keeps
the state at the start of each line (`S.mlCache`), so it can tokenize one line alone. For
Lua, only `[[` and `]]` change the state, so a line without them is not tokenized to find the
state. Plugins add tokenizers through `api.syntax`.
