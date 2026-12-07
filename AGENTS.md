# openvim

A vim-like text editor for OpenComputers (Minecraft), in Lua, about 5,600 lines.
Runs in OpenOS on a real or emulated OC computer (Ocelot Desktop). Status: in use; now hill-climbed
on a measured score (docs/score.tsv).

## Build and test
Dev environment: the Nix flake (`lua5_3`, the Lua OC runs; `neovim`, the oracle; `stylua`, `luacheck`;
`python3` and `ffmpeg` for the demo recorder). The make verbs enter it.

| Verb | Does |
|---|---|
| `make build` | nothing to build (Lua); prints why |
| `make test` | plays every case in `test/cases/` on the host and compares with `test/expected/`; fails if a case in `test/baseline.txt` fails |
| `make lint` | `luac -p` (Lua 5.3 syntax) and `luacheck` (`.luacheckrc`) on every Lua file |
| `make fmt` / `make fmt-check` | StyLua (`stylua.toml`): write / check the format |
| `make quick` | source files must be ASCII (OC fonts and the installer break on other bytes) |
| `make check` | quick, fmt-check, lint, test, build. The merge gate (no CI). |
| `make oracle` | regenerate `test/expected/` with real Neovim |
| `make baseline` | write the cases that pass now to `test/baseline.txt` |
| `make bench` / `make score` | render and CPU cost; `score` also appends a line to `docs/score.tsv` |
| `make clean` | nothing to clean; prints why |

- One case file: `nix develop -c lua test/main.lua test -v` prints each failure with want/got.
- The harness (`test/fake_oc.lua`) fakes component.gpu, term, event, keyboard and unicode, and runs
  `openvim.lua` unchanged. GPU cost uses tier 3 call costs; see spec/decisions/0001-score.md.
- Check on a real OC machine through the `ocelot` MCP (Ocelot Desktop fork). The repo is the only
  source: `make oc-install DRIVE=<drive folder>` copies it onto the OC drive in install.lua's layout.
  Dev workspace: ~/projects/minecraft/ocelot/openvim-dev (tier 3, 160x50, drive 7b6c00ce-...).
  Low-end workspace: ~/projects/minecraft/ocelot/openvim-t2 (tier 2 GPU and screen 80x25, 384 KB,
  drive 77344d34-...). Open one with `ocelot_app` `open`, or
  `ocelot-desktop -w <folder>`. Drive it from the host with `ocelot_app`: `type` (keys, e.g.
  `openvim /home/t.lua\n`), `screen` (`colors: true` for colours), `machine` (memory, crash
  message). These do not use the machine's CPU, memory or GPU. `oc_eval` needs `bridge` typed in
  the OC shell first; use it only to run Lua inside OpenOS.

## Folder map
- `openvim.lua` - entry point and main loop (installed to /usr/bin/openvim).
- `vim/` - editor modules (installed to /usr/lib/vim/); `vim/ftplugin/` the JSON, CSV and Markdown
  plugins; `vim/colors/` colour schemes. docs/architecture.md describes each module.
- `install.lua`, `uninstall.lua`, `vimrc.template` - OC installer, uninstaller and sample config.
  install.lua's file list is the one source: `programs.cfg` (OPPM) is generated from it.
- `tools/` - `package.lua` (package lists), `demo.py` and `demo-files/` (README GIFs).
- `test/` - host harness: `fake_oc.lua`, `keys.lua` (vim key notation), `cases.lua` (file format), `harness.lua`, `main.lua`, `oracle.lua`.
- `test/cases/`, `test/expected/` - cases and their Neovim results (generated: edit cases, then `make oracle`).
- `docs/` - user docs (`keys.md`, `plugins.md`), developer docs (`architecture.md`,
  `development.md`), `media/` (demo GIFs), progress, known issues, model routing, briefs, `score.tsv`.
- `spec/decisions/` - numbered decision records.

## Rules for this repo
- Code must run on Lua 5.3 in OpenOS with no other libraries. Source files stay ASCII.
- Install paths, `/home/.vimrc` and the ex command names in docs/keys.md are user-facing: changing them needs a decision record.
- A change that shows on the screen: record the demos again (`make demos`, docs/development.md).
- A change lands only if `make test` passes (no baseline case fails) and `make score` shows no worse
  render cost, unless the commit message says why the cost is worth it. Run `make baseline` after a
  change that makes more cases pass, in the same commit.
- `test/expected/` is only written by `make oracle`. Never hand-edit it to make a case pass.
- Decision record for: a change to the score or the oracle settings, a new user-facing config format.

## Orchestration (project part)
- Worktree folder: `../openvim-<id>`, branch `<id>`.
- Merge check: `make check` plus `make score` (no CI). Workers can run on the laptop: no compile step.
- Routing overrides: docs/model-routing.md.

## Session start and end
Default. Also read the last lines of docs/score.tsv.
