# Configuration

Set openvim up the way you like it, in a file of ex commands.

## The config files

At start, openvim runs each line of `/home/.vimrc` as an ex command, then each line of
`/etc/vim/vimrc` if that file exists. A later line wins. A line that starts with `"` is a
comment. Do not put a comment after a command on the same line. A line with an error is
skipped without a message.

`/etc/openvim/vimrc.template` shows what you can set. For example:

```vim
set nornu
set tabstop=4
set sidescroll=1
let mapleader = " "
nnoremap <leader>w :w<CR>
inoremap jk <Esc>
```

## Defaults

| Setting | Default |
|---|---|
| `number` | on |
| `relativenumber` | on |
| `cursorline` | on |
| `colorcolumn` | 80 |
| `tabstop` | 2 |
| `scrolloff` | 5 |
| `sidescroll` | 0 (jump half a screen) |
| `timeoutlen` | 1000 ms |
| `hlsearch` | on |
| `syntax` | from the file name |
| `statusline` | the built-in status bar |

[Keys and commands](keys.md#settings) lists the `:set` forms.

## Other ways to change settings

- `:source {file}` runs another config file.
- `:source pastebin:{id}` gets `https://pastebin.com/raw/{id}` through the internet card and
  shows it first. `y` applies it, and `n` or `q` cancels. Read the config before you apply
  it, because a line can run Lua (`:lua`).
- `vimctl` changes an openvim that is running on the same computer, for example from an event
  handler: `vimctl set tabWidth 4`, `vimctl cmd ':w'`.
