# Critical account: bounded read-only admission

Native baseline: `784e61d3b4f7596eea987d8ea65733532e90e991`.
Root registration/official observation: `adcc6560`. The one-method baseline is
running; no failing result, implementation or passing-after result is claimed.

Subsequent execution: [one-method baseline](executed-red/README.md) failed with
42 assertions. The initial account/statistics implementation is now prepared in
AppContainer, with independent storage/read/guard review clear. Review found a
remaining Lesson presentation defect: it masks the explicit refusal as a generic
retryable load failure. A focused actual-root refusal contract will check that
boundary before the presentation fix. Compilation, passing-after evidence and
manual acceptance are still pending; this fixture is partial.

The [first repaired-account run](executed-refusal-red/README.md) passed the
unchanged reader and all three admission/compatibility executions. Refusal failed
only the four Lesson reason/retry assertions; its direct refusal/preservation
checks had no failures. The next presentation repair uses an explicit
`StudySessionUnavailableError` safe-reason contract, not arbitrary LocalizedError
details. Only critical-study refusal opts in. Lesson queue Retry is unavailable
and its accessibility hint repeats the restriction rather than suggesting a
server wait. Passing-after/manual/VoiceOver acceptance is not yet claimed.

## Safety facts

1. Existing noncritical envelopes without statistics keep their meaning and bytes;
   missing/unsupported critical statistics reject admission before metadata writes.
2. The critical initial-statistics fixture cannot accept a study mutation whose
   lifetime-statistics result is unspecified. No queue or receipt can bypass that
   restriction. Production and explicit diagnostic fixtures remain unchanged.

## Declared synthetic initial state

The ordinary critical persona uses the existing fixed study date and Gregorian
UTC profile, current level 4 and full-sync time five minutes before that date.
It retains the existing browser/relationship subject content. Only Room 301 is
assigned; all other subjects are explicitly locked/unassigned in this seed.
Its assignment is 2301, vocabulary, stage 2, unlocked 14 days and started 12 days
before the study date, with no availability/passed/burned date and not hidden.
There is no retained review history, lesson queue or due review queue. Missing
availability is a deliberate read-only fixture limitation, not an official SRS
schedule. This is not a study-capable active-mid-level persona.

Room's declared counters/streaks are exactly those in the prepared contract:
meaning 21/29, max/current streak 5/3; reading 21/29, max/current 4/2;
overall 42%, visible, created 30 days before the study date. No other lifetime
statistic is supplied. In particular, do not retain the legacy Part 302 fake 90%.

## Storage and readers

Keep the existing Core account Codable shape and envelope storage key. Add the
optional envelope field `reviewStatistics` with `formatVersion: 1` and `records`.
Critical seed revision 1 and the statistics format version have separate roles.
Validate the payload before either admission branch returns and on every store
load. Check supported version, unique identities, matching subject/type and
assignment, finite dates, nonnegative/overflow-safe counters, streak consistency
and rounded correctness. Critical restoration requires a visible Room record and
assignment identity 2301; it must not perpetually require the initial counters.
Absent noncritical payload means unspecified, never zero history or reseed.

Progress reads the account and statistics from one envelope in one actor call.
Detail reads the same owned records; Today uses the same admitted assignments.
Refresh/reconstruction must preserve the account, statistics and full-sync time.
Study start, direct acceptance and confirmed publication must refuse with an
explicit initial-statistics-only limitation before mutation writes. A later
study-capable critical fixture needs a declared result, receipt/recovery rules
and separate interaction evidence; this repair does not supply them.

## Acceptance and remaining gates

Execute the existing one-method reader contract unchanged before and after the
repair. Add focused legacy-absence and missing/unsupported critical-payload
admission checks, and a bounded refusal/no-write check for study operations.
Use neighboring root isolation/new-user/empty admission checks proportionately.
Do not infer a full-suite result from these selections.

Manual Today → Progress critical entry → Room Detail, refresh and relaunch,
Light/Default, Dark/Default, Accessibility Medium, VoiceOver and post-fix official
comparison remain required. Current Computer Use cannot reach the lower official
widget artwork; no manual state or whole inventory item is verified by this plan.
