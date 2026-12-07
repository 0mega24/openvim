# 0001: How openvim is scored

Date: 2026-12-07. Status: accepted.

## Context
openvim is improved by hill climbing: many small changes, each kept only when a score gets better.
That needs a score that a machine computes, that cannot be gamed by editing the test data, and that
matches what a player feels on a real OC computer.

## Decision
- Conformance: each case in `test/cases/` is played in real Neovim (`make oracle`) and in openvim
  (host harness). A case passes when buffer, cursor and mode are equal. Neovim runs with `--clean`,
  its default mappings removed (`mapclear`), and `autoindent expandtab tabstop=2 shiftwidth=2
  softtabstop=2` to match openvim's defaults.
- Render cost: GPU milliseconds per key on a tier 3 machine, from the call costs in ocelot-brain
  (`set` 1/256, `fill` 1/128, `copy` 1/64, fg/bg 1/128; budget 1.5 per tick, 20 ticks/s), over the
  fixed scenarios in `test/main.lua` on a 160x50 screen.
- Also recorded: GPU calls per key, host CPU ms per key (the editor's Lua only: the fake GPU's
  own time is left out since c8c9208), and the memory the editor's state
  holds at the end of a scenario (max over the scenarios). Until 2026-12-07 the last column
  also counted the fake GPU's screen and the loaded modules; values before the commit that
  changed it (perf/test "state KB") do not compare with those after it.
- Gate: no case in `test/baseline.txt` may fail; render cost may not rise without a reason in the commit.

## Consequences
- The oracle settings and the scenarios are part of the score. Changing them resets comparisons:
  record a new baseline line in docs/score.tsv with a note.
- Behaviour where openvim deliberately differs from vim gets no case, or a case file comment.
- The fake GPU must stay faithful: compare with the real emulator (Ocelot, `ocelot` MCP) after a
  change to rendering.
