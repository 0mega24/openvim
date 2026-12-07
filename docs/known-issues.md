# Known issues

Gotchas an agent must know now. Delete an entry when it is fixed.

- Esc: Minecraft takes the Esc key, so openvim uses Ctrl+[ as Esc. The harness sends <Esc> as Ctrl+[.
- GPU ms/key is the GPU part only. On real Ocelot (2026-12-07) time per key = model GPU ms + an
  overhead the model does not count (about 20 ms per j, 55 ms per C-d; likely Lua CPU in the
  emulator). Savings matched the model (j 7.0 real vs 5.5 model, C-d 45 vs 48). See openvim-xui.5.
- Tier 2 memory (384 KB, openvim-t2, 2026-12-07): a 1000-line Lua file works (4 KB free after
  normal and visual mode load); the 2000-line screen file runs out of memory on the first key
  (normal.lua, 34 KB, loads on the first key). Keep start-up modules small; load the rest late.
- Real Ocelot screens (openvim-xui.5): all 21 goldens match at 80x25 in text and in colour after
  the tier 3 palette rounds the colours. The only other difference: the cursor cell shows its
  colours swapped when OpenOS's blinking term cursor is on. The status bar shows the real path.
