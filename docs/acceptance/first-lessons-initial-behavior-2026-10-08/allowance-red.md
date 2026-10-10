# First-lessons candidate: two observed restoration/read failures

October 8, 2026, source `cd42972d`, root execution 32879, exit 65.
Start 03:24:06.592 UTC; finish 03:25:52.690 UTC; testing observer 38.663 seconds.
Eight methods / twelve executions: six methods / ten executions passed; two
methods / two executions failed; zero skips or expected failures. Root read the
complete [log](allowance-red/allowance-red01.log), [summary](allowance-red/summary.json)
and [test tree](allowance-red/tests.json). The two compiler warnings are retained.

| Contract | Executions / result | Observed boundary |
| --- | --- | --- |
| Pure finite initial cohort | 2 passed | Both declared dates construct the synthetic cohort. |
| Pure nonfinite input refusal | 3 passed | NaN and infinities return the named error. |
| Initial actual-root reader agreement | 1 failed | Account/profile/counts agree, but opaque envelope bytes change from 12036 to 12137 after loading empty Reviews and remain changed across reconstruction. Five byte-equality assertions fail. |
| Occupied/diagnostic admission refusal | 2 passed | Entire namespace remains unchanged; no production fallback or external request. No separate failing-before run was claimed for these cases. |
| One accepted local start across reconstruction | 1 failed | Initial allowance 15 and the first local completion checks pass. One allowance-14 assertion at test line 102 fails after reconstruction. The output does not print the actual allowance, so 13 remains the source-predicted value, not a logged value. Other projection/receipt/activity/isolation checks pass. |
| Existing no-work newUser | 2 passed | Empty shared readers/restoration and occupied-namespace refusal remain intact. |
| Existing actual strict root graph | 1 passed | Active-mid-level typed factories remain inside the production-trapped deny-all graph. Not a full new-persona factory audit. |

The meaningful new failures are separate: reconstructed accepted starts overlap
the receipt ledger; empty Reviews loading saves an empty review journal into an
otherwise unchanged account envelope. Neither is an infrastructure failure or
an accepted candidate. No assertion was weakened.

The command selected the same two new suites, unchanged no-work newUser suite,
and actual-root strict-host method as the prior RED, with run ID
`first-lessons-allowance-red-20261008-0324` and result bundle
`.local/project-ops/first-lessons-initial-20261008/allowance-red01.xcresult`.
Owned iPhone 17/67109B9F-D2FE-42FD-83E0-92AAE86306DD, iOS 26.0.1/build 23A8464,
strict configuration, compatible DerivedData, serial destination/jobs 2,
signing disabled. Root alone ran Xcode. Exact log copy compares equal.

This is automated fixture evidence for `LESSON-001/002/003/034` and `AUTH-012`,
not manual Simulator, visual, official scheduling/content/order or whole-ID
acceptance. No live website action or owner-account mutation occurred in the run.

## Technical Analysis

The first-lessons seed has no initial started history, so its accepted-start
ledger must be the sole allowance input after local completion. Empty session
clearing must also avoid rewriting an account when no session exists. Root will
repair these executed seams and rerun the unchanged contracts before manual
acceptance. Ordinary activeMidLevel has a separately source-predicted overlap
risk; this slice does not claim to repair or execute that persona.
