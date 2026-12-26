# openvim

**A Vim-like text editor for [OpenComputers](https://github.com/MightyPirates/OpenComputers).** For players who want Vim keys when
they write code on a computer in Minecraft.

![Search, change a word, repeat it with dot, comment lines with a block insert, undo](docs/media/editing.gif)

**Docs: [docs.omega24.dev/openvim](https://docs.omega24.dev/openvim/)**

## What it does

- **Vim's grammar.** Motions, operators and text objects (`d3w`, `ci(`, `gUiw`), counts, registers, marks,
  macros, dot repeat, undo and redo.
- **Visual mode** for characters, lines and blocks.
- **Search** with highlighted matches, and ex commands with ranges (`:s`, `:g`, `:norm`, `:sort`).
- **Your setup.** Key mappings, `.vimrc`, plugins in Lua.
- **Tools** for JSON, CSV and Markdown files.

## Install

You need OpenOS on Lua 5.3 (not 5.2) and an internet card. Type this in the OpenOS shell:

```sh
wget https://raw.githubusercontent.com/0mega24/openvim/main/install.lua install.lua && lua install.lua
```

`lua install.lua update` updates and keeps your config. `openvim-uninstall` removes openvim.
More in [Install](https://docs.omega24.dev/openvim/install/).

## First use

```sh
openvim file.lua
```

Press `i` to type. Minecraft keeps the real `Esc` key, so **`Ctrl+[` is Esc**. `:wq` saves and
quits, `:q!` quits without saving. `:help` lists the keys, your mappings and the settings.

## Status

The keys are tested outside the game: 214 cases give the expected results of Neovim.

- It is not a full Vim: Lua patterns instead of Vim regular expressions, and no split windows,
  tabs or buffer list.
- `:e {file}` drops unsaved changes without a question.
- A tier 2 machine with 384 KB of memory edits files of up to about 1,000 lines.

## Docs

- [Tour](https://docs.omega24.dev/openvim/tour/): the first edits
- [Keys and commands](https://docs.omega24.dev/openvim/keys/): every one
- [Configuration](https://docs.omega24.dev/openvim/configuration/): settings, mappings and colours
- [Limits](https://docs.omega24.dev/openvim/differences/): what differs from Vim
- [Plugins](https://docs.omega24.dev/openvim/plugins/): commands and hooks in Lua

## Build and contribute

There is nothing to build: openvim is Lua. It is developed outside the game, with a test
harness on a fake OpenComputers machine.

```sh
git clone https://github.com/0mega24/openvim && cd openvim
make check    # ASCII and package lists, format, lint, tests
make score    # GPU and CPU cost per key, appended to docs/score.tsv
```

The `make` targets use the Nix flake of the repo. See [docs/development.md](docs/development.md),
and [docs/architecture.md](docs/architecture.md) for how the editor works.

## License

The repository has no licence file.
