# Known issues

Gotchas an agent must know now. Delete an entry when it is fixed.

- Esc: Minecraft takes the Esc key, so openvim uses Ctrl+[ as Esc. The harness sends <Esc> as Ctrl+[.
- GPU ms/key is the GPU part only. On real Ocelot (2026-12-07) time per key = model GPU ms + an
  overhead the model does not count (about 20 ms per j, 55 ms per C-d; likely Lua CPU in the
  emulator). Savings matched the model (j 7.0 real vs 5.5 model, C-d 45 vs 48). See openvim-xui.5.
- CPU ms/key in docs/score.tsv includes the work of the fake GPU. A harness change (219bcfa: colour
  tracking) moved it from about 2.1 to 2.9 with no openvim change. Compare CPU only on the same harness.
- OpenOS keeps required modules (/usr/lib/vim/*) loaded until reboot. After `make oc-install`, power
  cycle the OC machine (`ocelot_app` power off/on), or openvim runs the old code.
