# 0003: The oracle opens each case from a file

Date: 2026-12-07. Status: accepted.

## Context
The oracle filled a new buffer with `nvim_buf_set_lines`. Neovim saves the line that `U` restores
when a line first changes, and the fill counted as that change: `xxU` on `abcd` gave an empty line.
Opened from a file (what a player does, and what the harness does with openvim), `xxU` gives `abcd`.

## Decision
The oracle writes the case lines to a temporary file and opens it with `:edit!`.

## Consequences
- Expected results that depended on the API fill change; `make oracle` shows them in the diff.
- The undo history of a case starts empty, as in openvim.
