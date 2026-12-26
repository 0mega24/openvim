# Install and start

Put openvim on an OpenComputers machine and open a first file.

## What you need

- OpenOS on a CPU that runs Lua 5.3. openvim does not run on Lua 5.2.
- An internet card, for the installer.

## Install

Type this in the OpenOS shell:

```sh
wget https://raw.githubusercontent.com/0mega24/openvim/main/install.lua install.lua && lua install.lua
```

The installer puts the program in `/usr/bin/openvim`, the modules in `/usr/lib/vim/`, the tool
`vimctl` in `/usr/bin/vimctl` and a sample config in `/etc/openvim/vimrc.template`. If there is
no `/home/.vimrc`, it writes one from the sample. All lines of the sample are comments.

| Command | Does |
|---|---|
| `lua install.lua update` | Downloads the program again and keeps your `/home/.vimrc` |
| `lua install.lua replace` | The same, and overwrites `/home/.vimrc` with the sample |
| `lua install.lua <branch>` | Installs from another branch or tag (also after `update` or `replace`) |
| `openvim-uninstall` | Removes openvim. It asks first, and asks again for `/home/.vimrc` |

[`programs.cfg`](../programs.cfg) is the package definition for
[OPPM](https://ocdoc.cil.li/tutorial:program:oppm).

## Start

```sh
openvim file.lua
openvim --set ts=4 --set nonu --cmd ':42' file.lua
```

| Option | Does |
|---|---|
| `--set {option}` | Runs `:set {option}` before the file opens (you can give it more than once) |
| `--cmd ':{command}'`, `-c` | Runs the ex command after the file opens (you can give it more than once) |
| `--config pastebin:{id}` | Shows a config from pastebin. Then `y` applies it (see [Configuration](configuration.md)) |

## First edit

Minecraft keeps the real `Esc` key, so **`Ctrl+[` is Esc** in openvim.

1. Press `i` and type some text.
2. Press `Ctrl+[` to go back to Normal mode.
3. Type `:wq` and press Enter to save and quit. `:q!` quits without saving.

Type `:help` for a page of the keys, your mappings and the settings. All of them are in
[Keys and commands](keys.md).
