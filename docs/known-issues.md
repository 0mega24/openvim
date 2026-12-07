# Known issues

Gotchas an agent must know now. Delete an entry when it is fixed.

- Esc: Minecraft takes the Esc key, so openvim uses Ctrl+[ as Esc. The harness sends <Esc> as Ctrl+[.
- CPU ms/key in docs/score.tsv includes the work of the fake GPU. A harness change (219bcfa: colour
  tracking) moved it from about 2.1 to 2.9 with no openvim change. Compare CPU only on the same harness.
