# Development

openvim is developed on a normal computer, not in the game. Three checks keep it correct and
fast: the host harness with Neovim as the oracle, the score, and a real OpenComputers machine
in Ocelot Desktop.

## Set up

```
nix develop      # Lua 5.3 (as OC), Neovim (the oracle), StyLua, luacheck, Python, ffmpeg
make check       # the merge gate: ASCII and package lists, format, lint, tests
```

Every `make` target enters the dev shell by itself.

## Tests

`make test` runs four kinds of test on the host:

| Kind | Where | Checks |
|---|---|---|
| Conformance | `test/cases/*.txt`, `test/expected/` | Keys on a buffer give the same text, cursor and mode as in Neovim |
| Checks | `test/checks.lua` | What Neovim cannot judge: `:help`, plugins, JSON/CSV/Markdown tools, `vimctl`, pastebin, colours |
| Screens | `test/screens/*.txt` | The screen after some keys, in text and colours. Each screen must also equal a full redraw of the same state, so a missed redraw fails. |
| Package | `tools/package.lua --check` (in `make quick`) | `install.lua`, `uninstall.lua` and `programs.cfg` list the same files |

The harness (`test/harness.lua`, `test/fake_oc.lua`) fakes the GPU, `term`, `event`,
`keyboard`, `filesystem` and `internet`, and runs `openvim.lua` without changes.

### A conformance case

```
== dw deletes a word
keys: dw
|one two
```

`keys:` uses Vim key notation (`<Esc>`, `<C-v>`, `<CR>`). `<Paste>text</Paste>` is a paste
from the clipboard ([spec/decisions/0002](../spec/decisions/0002-oracle-key-notation.md)).
After you add or change a case, run `make oracle` to get Neovim's result in
`test/expected/`. Never edit `test/expected/` by hand. `make baseline` records the cases that
pass now. After that, a case in `test/baseline.txt` that fails stops `make test`.

### Red, then green

Write the case or check first and see it fail (`lua test/main.lua test -v` shows want and
got). Then change the code.

## Score

`make bench` plays scenarios (scroll, half pages, jumps, typing, search, substitute,
delete and undo) and prints the GPU time and calls for each key, the editor's CPU time,
and the memory of the editor state. `make score` also appends a line to `docs/score.tsv`.
A change must not make the score worse unless its commit message says why.
[spec/decisions/0001-score.md](../spec/decisions/0001-score.md) defines the measure.

## On a real machine (Ocelot Desktop)

The repo is the only source: copy it to an OC drive, never edit files on the drive.

```
make oc-install DRIVE=<workspace>/<drive address>
```

Ocelot keeps each drive as a host folder named after its address. A fork of
Ocelot Desktop with a control port (127.0.0.1:7791; not public yet) runs the checks. It types
keys and reads the screen and the machine state from the host, and does not use the machine's
CPU or memory. `tools/demo.py` shows how to use it from a script.

Things that only a real machine shows: memory (a tier 2 machine has 384 KB), the tier 2 and
tier 3 colour palettes, and the speed of the real GPU.

## Demos

The GIFs in the README and the tour come from a real machine:

```
make demos DRIVE=<workspace>/<drive address>             # all demos
make demos DRIVE=<workspace>/<drive address> DEMOS=csv   # one demo
```

`tools/demo.py` copies `tools/demo-files/` to `/home/demo`, types the keys of each demo, reads
the screen and its colours after each step, and draws the frames with OpenComputers' font
(from the Ocelot jar; set `OCELOT_JAR` if it is not in `~/.local/share/ocelot-dev/`). A demo
is a file and a list of steps in `DEMOS` at the top of the script. Record the demos again
when a change shows on the screen.

## Style

- Lua 5.3 with no libraries other than OpenOS. Source files are ASCII only (OC fonts and the
  installer break on other bytes).
- `make fmt` formats with StyLua (`stylua.toml`). `make lint` runs `luac -p` and luacheck
  (`.luacheckrc`).
- Comments say why, not what. Each module starts with a comment that says what it does.
- Modules that are not needed at start load late (`require` in the function that uses them).
- A new installed file goes in `install.lua`'s list. `uninstall.lua` must remove it, and
  `make package` writes `programs.cfg` again.

## Decisions

`spec/decisions/` holds the records of choices that are hard to change: the score, the
oracle's key notation and file handling, and the plugin design. A change to a user-facing
format (install paths, `.vimrc`, ex command names) needs a new record.
