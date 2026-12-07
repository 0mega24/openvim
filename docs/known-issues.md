# Known issues

Gotchas an agent must know now. Delete an entry when it is fixed.

- Esc: Minecraft takes the Esc key, so openvim uses Ctrl+[ as Esc. The harness sends <Esc> as Ctrl+[.
- GPU ms/key is the GPU part only. On real Ocelot (2026-12-07) time per key = model GPU ms + an
  overhead the model does not count (about 20 ms per j, 55 ms per C-d; likely Lua CPU in the
  emulator). Savings matched the model (j 7.0 real vs 5.5 model, C-d 45 vs 48). See openvim-xui.5.
