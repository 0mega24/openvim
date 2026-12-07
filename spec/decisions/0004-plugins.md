# 0004: Plugins

Date: 2026-12-07. Status: accepted.

## Context
openvim should get file-type tools (JSON, CSV, Markdown) and let players add their own commands
and keys without changing the editor. OC machines have 192 KB to 2 MB: code that is not used must
not be loaded.

## Decision
- A plugin is a Lua file. It runs once, with the plugin API as its only argument
  (`local api = ...`). Errors show in the status bar; the editor keeps running.
- Where they load from:
  - `/home/.vim/plugin/*.lua`: at start, in name order.
  - `/usr/lib/vim/ftplugin/<ft>.lua` (shipped: json, csv, markdown; a module that returns a
    function taking the API), then `/home/.vim/ftplugin/<ft>.lua`: the first time a file of type
    `<ft>` opens or `:set ft=<ft>` is used. They stay loaded until openvim exits.
- The file type comes from `:set filetype=` (or `syntax=`), else from the extension
  (`api.filetype` adds extensions).
- The API (vim/plugin.lua is the reference):
  - `command(Name, fn(args, line1, line2, bang, hadRange), desc)`: `:Name`; names start with a
    capital letter, as Vim's user commands.
  - `map(modes, lhs, rhs or fn, desc)`: always noremap. A filetype plugin's mappings work only in
    files of its type and win over the user's in those files; they do not replace them.
  - `on("open"|"save"|"key", fn)`: `key` gets each typed key and the mode, and takes the key when
    it returns true.
  - `syntax(ft, tokenizer(line, state) -> segments, state, stateless)`, `filetype(ext, ft)`.
  - Buffer and editor: `lines`, `setLines` (one undo step), `setLine` (part of the change in
    progress, for insert mode), `cursor`, `setCursor`, `message`,
    `view` (a read-only page), `exec` (an ex command), `feed` (keys), `filename`, and `state`,
    `config`, `colors` for anything else.

## Consequences
- `state` exposes the editor's internals: a plugin that uses it can break when they change. The
  named functions are the stable part.
- The JSON, CSV and Markdown tools are written against this API, so it is used and tested.
