# openvim

A Vim-like text editor for [OpenComputers](https://github.com/MightyPirates/OpenComputers),
for players who want Vim keys when they write code on a computer in Minecraft.

![Search, change a word, repeat it with dot, comment lines with a block insert, undo](docs/media/editing.gif)

- Motions, operators and text objects (`d3w`, `ci(`, `gUiw`), counts, registers, marks,
  macros, dot repeat, undo and redo.
- Visual mode for characters, lines and blocks.
- Search with highlighted matches, and ex commands with ranges (`:s`, `:g`, `:norm`, `:sort`).
- Key mappings, `.vimrc`, plugins in Lua.
- Tools for JSON, CSV and Markdown files.

Docs: <https://docs.omega24.dev/openvim/>

## Install

You need OpenOS on Lua 5.3 (not 5.2) and an internet card. Type this in the OpenOS shell:

```sh
wget https://raw.githubusercontent.com/0mega24/openvim/main/install.lua install.lua && lua install.lua
```

`lua install.lua update` updates and keeps your config. `openvim-uninstall` removes openvim.

## First use

```sh
openvim file.lua
```

Press `i` to type. Minecraft keeps the real `Esc` key, so **`Ctrl+[` is Esc**. `:wq` saves and
quits, `:q!` quits without saving. `:help` lists the keys, your mappings and the settings.

## Limits

- It is not a full Vim: Lua patterns instead of Vim regular expressions, and no split windows,
  tabs or buffer list.
- `:e {file}` drops unsaved changes without a question.
- A tier 2 machine with 384 KB of memory edits files of up to about 1,000 lines.

## Documentation

- [Install and start](https://docs.omega24.dev/openvim/install/)
- [Tour](https://docs.omega24.dev/openvim/tour/)
- [Keys and commands](https://docs.omega24.dev/openvim/keys/)
- [Configuration](https://docs.omega24.dev/openvim/configuration/)
- [Limits and differences from Vim](https://docs.omega24.dev/openvim/differences/)
- [Plugins](https://docs.omega24.dev/openvim/plugins/)

## Development

There is nothing to build: openvim is Lua. It is developed outside the game, with a test
harness on a fake OpenComputers machine. 214 cases of keys give the expected results of Neovim.

```sh
git clone https://github.com/0mega24/openvim && cd openvim
make check    # ASCII and package lists, format, lint, tests
make score    # GPU and CPU cost per key, appended to docs/score.tsv
```

The `make` targets use the Nix flake of the repo. See [docs/development.md](docs/development.md),
and [docs/architecture.md](docs/architecture.md) for how the editor works.

## Licence

The repository has no licence file.
