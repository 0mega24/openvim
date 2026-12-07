# Progress

- 2026-12-07: score harness (Neovim oracle, 158 cases, colour screen snapshots, GPU-cost bench), repo standard, bd backlog (4 epics). Climbs: syntax memory 6326 -> 1862 KB kept, render 33.6 -> 20.4 GPU ms/key. Conformance 79/158. Branch `score`.
- 2026-12-07 (2): normal mode rewritten as a parser over key tokens (vim/input.lua): operators with every motion and text object, registers, marks, macros, dot repeat, charwise/linewise/block visual, ex ranges (:d :m :t :g :norm :sort), key mappings (:map family, leader, :lua). Conformance 79 -> 168/170 (2 left: U, redo quirk, openvim-3tr.8). Checked on real OC (dev and 384 KB t2 workspaces). Oracle fix: ADR 0002.
- 2026-12-07: mapping timeout (timeoutlen), modules unloaded at start/exit (no reboot after install), fixup squashed; 174/174; demo on openvim-dev OK.
- 2026-12-07: render 20.37 -> 7.97 GPU ms/key (colour layers, gutter copy, row moves, status diff); editor CPU 2.62 -> 0.21 ms/key; undo as diffs; marks move; numbered registers; block I/A/c; visual and search-op dot; paste; hlsearch; Ctrl+L; 214/214.
- 2026-12-07 (3): :source pastebin:id with preview (fake internet in the harness); :set statusline; :colorscheme default|tier2 (lazy); ftplugins load only when they exist; real-Ocelot screen parity 21/21 (text and tier 3 colours); tier 2 memory limit recorded. Checks 26/26, 214/214, 8.055 ms/key. All bd issues closed.
