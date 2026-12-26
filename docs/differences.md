# Limits and differences from Vim

Know what your fingers will miss before you trust openvim with a file. openvim follows Vim's
behaviour, and its tests compare it with Neovim. It is not a full Vim.

## Take care

- `:e {file}` opens the other file even if the current one has unsaved changes. The changes
  are lost without a question. Save first.
- `:w` writes no newline after the last line.

## Not there

- Patterns are Lua patterns, not Vim regular expressions. In `:s`, the replacement refers to
  captures as `%1`. The only flag of `:s` is `g`.
- No split windows, tabs or buffer list.
- No system clipboard registers. Paste (the Insert key or a middle click in Minecraft) types
  the clipboard text.
- No tag text objects (`it`, `at`).

## Different

- `sidescroll` is 0 by default, as in Vim. Neovim uses 1; `:set ss=1` gives that behaviour.
- `:set syntax=auto`, which the sample config mentions, turns highlighting off. Leave `syntax`
  unset to get the type from the file name.

## Memory

A tier 2 machine with 384 KB edits files of up to about 1,000 lines. A file of 2,000 lines ran
out of memory there on the first key.
