# Extra-only namespace compatibility

October 6, 2026. Source-only audit at `21adc7c7`; relevant AppContainer and Extra
Study ViewModel files are unchanged through `3dcd8ca6`. Fully inspected source
plans/helper: `f720ae2d`, `dc7c2f5c`, and failing integration packet `1c6abbbb`.
No code edits, tests, Xcode, Simulator, browser, network, namespace modification,
or parity promotion. Existing worker branches are preserved.

## Finding: admission is possible, not proof of data loss

`AppContainer.swift:5579–5589` checks Lesson/Review legacy keys before creating a
new profiled account envelope. It does not check Extra Study's separate
`WaniKani.Fixture.ExtraStudy.Session.v1` family (`546`, `2591–2606`). Therefore an
Extra-only namespace without that envelope or Lesson/Review evidence can adopt
the new profile. Keeping a diagnostic selector excludes ordinary admission;
reusing the namespace without that selector can admit it. No claim is made that
every historical UI launch produced an Extra-only namespace: old Lesson factory
construction could also leave `LessonSession.seedDayAnchor`, which already blocks
admission.

An intact embedded practice cursor is deliberately compatible local state, not
account corruption. `ExtraStudySessionSnapshot` (`Models/ExtraStudySavedSessionProjection.swift:137–148`)
contains mode, embedded subjects, cursor, question side, feedback, draft, counts
and pronunciation/rollover state, but no study date or API acceptance record.
It must not be imported into account assignments, Reviews or recent-mistake
history. Old practice subject 301 need not qualify for a newly started session.

## Preservation boundaries in the current source

- `ExtraStudyViewModel.swift:876` restores before eligibility fetch; `1510–1515`
  resolves embedded subjects directly, independent of new membership. Lines
  `1462–1471` restore cursor, side, feedback, draft and counters. An intact
  snapshot with embedded subjects and pronunciation seed has no restoration-save
  call. Fresh account eligibility may differ without replacing this saved queue.
- IDs-only unresolved queues remain protected (`1517–1532`, `1444–1449`). Prefix
  301 absent from the new mode cannot be invented from unrelated catalog data.
  Discard requires explicit confirmation (`1347–1355`); mode start respects the
  protected/resumable session first (`1065–1073`).
- Existing pending-write snapshots return `.writeFailed` (`183–196`), and existing
  quarantine/corruption markers return `.corrupt` without clearing them (`184`,
  `270–272`). Do not consume these recovery states during profile adoption.
- Important limit: missing embedded subjects or pronunciation seed can trigger
  the existing compatibility save at `1493–1494`. Malformed raw values are moved
  into quarantine (`275–281`). Those are not silent deletion, but they are writes;
  do not extend an intact-snapshot byte-preservation claim to these older formats.
- Rollover starts from refreshed eligibility (`1249–1276`), not the old completed
  queue. That deliberate new-session behavior must remain distinct from resume.

No blanket rejection or clearing based only on Extra bytes or subject 301 is
recommended. The helper should stay gated by both admitted profile and account
projection, and it must not validate a saved practice queue against fresh account
eligibility. Use new namespaces for new manual baselines; preserve old ones.

## Missing focused contract and next seam

Existing `FixtureExtraStudyAccountTests` admits the account envelope before
practice is saved (`ordinaryExtraStudyReadsSharedEligibilityAndKeepsPracticeLocal:36–40`).
Existing root legacy tests (around `RootFactoryScenarioIsolationTests.swift:162–278`)
exercise diagnostic reseeding, unresolved queues and recovery preservation, not
Extra-only → ordinary-profile adoption. Neither covers this transition.

Propose one bounded actual-root compatibility contract after helper integration:
seed a new synthetic namespace with a complete embedded prefix-301 practice
snapshot (fixed pronunciation seed, reading/feedback draft and exact counters),
but no account envelope. Then construct ordinary active root, load both Today
and Extra Study, and require fresh canonical eligibility alongside the unchanged
saved subject/cursor/feedback/denominator. Capture namespace bytes after root
construction and before reads; only creation of the account envelope may differ.
Account data must equal the canonical seed, mutation/outbound recorders stay
empty, and same-namespace reconstruction preserves the exact session again.

Use pending-write and existing-quarantine as narrow parameter cases only if the
ordinary-adoption path lacks equivalent coverage at integration; require the
same pending snapshot or quarantine bytes and blocked recovery state, with no
implicit retry/discard. Keep IDs-only 301 protected and unresolved. Do not seed,
reset or rewrite any real historical namespace to manufacture this evidence.
No new production safeguard is justified unless this contract reveals a change
to those existing preservation semantics.

## Technical Analysis

The confirmed gap is missing transition evidence, not demonstrated cursor loss.
Extra-only state bypasses Lesson/Review legacy admission checks, but its complete
embedded practice cursor is independent of account time and fresh eligibility.
The next step is a narrowly scoped factory contract, not a blanket profile block
or a persistence migration. Relevant IDs: EXTRA-004/011/015/017/021. All new
runtime and manual compatibility checks remain unexecuted.
