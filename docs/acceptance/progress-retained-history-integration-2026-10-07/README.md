# Retained-history integration checks

Source commit `75fbe38b83c6a7aa58039a8e4fb0a9b82f518800`, branch
`fix/progress-retained-history-integration-20261007`, base main `784e61d3`.
The prepared Progress and Today repairs, committed-read isolation follow-up and
closed manual diagnostics are integrated. Manual acceptance is still pending;
none of the scoped inventory requirements is promoted to verified.

## Technical Analysis

**Problem:** Progress discarded accepted local activity while requesting obsolete
remote Review history. Missing catalog data could hide known counts or invent
question shape. Today converted checked local-read failures into zero activity.
Independent review also found unsaved inserts and edits leaking into what the
new API called committed history.

**Solution:** Project immutable saved review facts through a checked, isolated
read context; preserve count/date facts while withholding accuracy only for a
period lacking question details. The UI explains retained-local coverage, keeps
loaded counts on refresh failure and requires explicit complete coverage before
calling an empty level-one cache a new user. Today consumes the same checked
API. The diagnostic fixtures construct no production persistence or transport.

## Source and focused evidence

Prepared Progress commits were imported as `6131e49e`, `e6f9fd0b`, `3103599a`;
Today as `a85601eb`, `7c67ccbd`, `f5f0f2f6`; committed-read isolation as
`1a84dcc7`, `9e57de40`; diagnostic composition and contracts as `75fbe38b`.
The original author dates and source/evidence commits remain preserved.

The [Progress Core packet](../progress-local-activity-repair-2026-10-07/README.md),
[Today packet](../today-checked-activity-2026-10-07/README.md) and
[committed-read follow-up](../progress-committed-history-2026-10-07/README.md)
retain complete actual behavioral RED/GREEN logs and their limits. Root read
every output. Independent source/evidence review found the committed-only issue;
the follow-up's three failing contracts became three passing contracts. Its
nearby gate passed six XCTest tests and twenty Swift Testing declarations.
Those are OS-network-denied macOS Core checks, not iOS/manual evidence.

The first root command selected a nonexistent scheme and exited 65. Its
[complete output](focused-build-test-01.log) is a setup error, not behavioral
RED and not a test execution. The corrected StrictFixtureAudit command executed
seven methods across fourteen cases, all passing, with no skips or expected
failures. Read [complete quiet output](focused-build-test-02.log),
[generated summary](focused-summary-02.json) and [test tree](focused-tests-02.json).
This run preceded the committed-read follow-up import; the hermetic probe graph
does not use that production component.

On committed `75fbe38b`, the neighboring run repeated those cases plus the two
new-user methods and strict-root, ordinary active-reader and high-workload
Progress methods. Twelve distinct methods across nineteen cases passed, with
zero failures, skips or expected failures. Read [complete output](neighbor-build-test-03.log),
[generated summary](neighbor-summary-03.json) and [tree](neighbor-tests-03.json).
Its recorded execution interval is 07:07:07.881–07:07:29.863 UTC on October 7.
The strict host exercises fixture factories and fails on production dependency
construction; the new root contracts also assert no external requests or mutation
records, including rejected prewrite selectors.

The committed Debug build exited zero; [complete quiet output](committed-build.log)
is empty. The built dylib SHA-256 is
`dfec9f86792daf66109ca6197a8c972b691e2fa6d0ff8069376e3f5133df4a9a`.
Root installed this product on the assigned manual iPhone 17/iOS 26.0.1 device.
Manual QA must independently read back the installed hash and actual process
guards before interaction. Installation is not manual testing.

## Website, manual and remaining limits

Root observed four public official guides through Helium Computer Use, with
inline rendered screenshots and [durable URL/structure/limit notes](website-observations.md).
No authenticated owner tab was selected or mutated. The [acceptance plan](plan.md)
requires five diagnostic histories, error/Retry, reconstruction, applicable
existing calendar states, Light/Default, Dark/Default, Accessibility Medium and
representative accessibility checks. Independent manual QA owns that lane now;
its final report and comparison are not present in this packet yet.

PROGRESS-007/009/010/012/013/014–017/022–024/028–030/035/036 and TODAY-012/017/029
remain partial. Local retained events cannot prove complete remote history,
production disk/process recovery or complete accuracy coverage. Calendar-yesterday
and website previous-24-hour semantics remain a separate open Today concern.
No full clean build/suite, spoken VoiceOver, responsive website acceptance,
exclusion or complete parity is claimed. No live account mutation or credential
access occurred. This integration has not been pushed or submitted as a PR.
