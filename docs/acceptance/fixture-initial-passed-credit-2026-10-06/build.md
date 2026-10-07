# Committed passed-credit manual product

Source17124a1ef33050e31eb83c206b269681ea4e602a, branch
fix/fixture-account-review-coherence. Session53147 exited0; root observed
completion at22:00UTC on October6,2026. Complete quiet output was zero bytes;
the [retained file](committed-build.log) matches the original exactly. Command
completion, not log silence, establishes build success.

Debug app dylib SHA256:
5e1dfc31e6eafe9c68ed5f85ffa3f1c158209616ea347b1d364a77759fab6278.
No manual or installed-product verification follows from this build alone.

```sh
xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani -configuration Debug -destination 'platform=iOS Simulator,id=6477733E-EFE8-47A0-B003-E122FE2F4E22' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -quiet build > .local/project-ops/initial-passed-credit-committed-build-20261006.log 2>&1
```

## Committed fixture facts for the separate manual lease

These expectations come from source, not new manual observations. Ordinary
emptyQueues uses seed revision2, January15,2025 16:00UTC clock and Gregorian UTC
study calendar. Fresh Guru-or-higher markers are15:00UTC /10AM New York that day;
unlocked Jan13 16:00UTC, started Jan14 16:00UTC. Full sync15:55UTC.

- Level4: radicals8/17, kanji3/8, vocabulary0/0. Guru’d kanji14 Think,
  15 Give,16 Torture; Apprentice13 Copy. Passed radical IDs24,25,26,28,29,32,33,35;
  non-passed22,23,27,30,31,34. Future radicals are explicitly synthetic.
- Representative prior Level1: radicals0/6, kanji3/13, vocabulary0/4.
  Assigned Guru kanji17 Two,18 Above,19 Below; Apprentice10 Part,11 Roof,12 Metropolis.
  Browser-only duplicates lack assignments and remain locked. Prior-level banner
  means incomplete items remain, not universal completion. Source templates20/21
  retain Level15; do not count them at Level1/4.
- Assigned Guru14 Think is stage5, passed15:00UTC, next review18:00UTC /1PM.
  ID317 is the distinct browser-only Think, not assigned14. Confirm identity.
- Queue0/0; next1hour. Hourly incoming3/12/2/3, priority2/4/0/1,
  cumulative3/15/17/20. Five days incoming20/0/4/0/2,
  priority7/0/2/0/1, cumulative20/20/24/24/26.
- SRS10 Apprentice/12 Guru/3 Master/1 Enlightened/0 Burned;
  Review Activity18 current/14 previous, correctness91%/95%, Days Studied2;
  all-time32 is not necessarily exposed by the default screen.
  Extra hub Recent Lessons10, Recent Mistakes3, Burned0. Do not start a mode.

Fresh namespaceinitial-passed-credit-manual-20261006, no old namespace execution
or reset. Follow the separate [manual plan](../fixture-passed-credit-manual-2026-10-06/plan.md)
and verify each actual PID and only the three approved fixture guards before input.
The52a backup and old namespace remain preserved. This is an incremental
slice build, not the final clean completion build/full suite.
