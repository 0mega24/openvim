# 0002: The oracle reads <lt> like the harness

Date: 2026-12-07. Status: accepted.

## Context
Cases for mappings type a `:map` command whose right-hand side holds key names, for example
`:inoremap jk <lt>Esc><CR>`. The harness (`test/keys.lua`) turns `<lt>` into `<`. The oracle called
`nvim_replace_termcodes(keys, true, false, true)`: with `do_lt` false Neovim kept `<lt>` as text, so
the two sides typed different keys and the cases could not agree.

## Decision
- The oracle converts `<lt>` (`do_lt` true). A case writes `<lt>` where the typed text needs a `<`,
  for example `<lt>leader>`, since Neovim expands a bare `<leader>` in the keys before the case runs.
- The oracle clears all mappings and the leader before each case, not once at start: a mapping
  that one case types must not change the cases after it (all files run in one Neovim).

- 2026-12-07: `<Paste>text</Paste>` is a paste from the clipboard (`<CR>` in it is a line
  break). The harness sends a `clipboard` signal; the oracle runs `vim.paste` at the same point
  with `<Cmd>`. A paste into the command line is not compared: `vim.paste` from `<Cmd>` in
  cmdline mode does not run in key order.

## Consequences
- No earlier case used `<lt>` or made a mapping, so the expected results of the other files do not
  change and the score stays comparable (checked: `make oracle` changes only test/expected/map.txt).
