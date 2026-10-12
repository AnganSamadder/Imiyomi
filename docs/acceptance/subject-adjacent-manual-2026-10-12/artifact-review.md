# Subject adjacent error/Retry review

Final scoped clear for the protected PR proposal. No demonstrated source, contract, pixel, or evidence blocker found for the selected immediate adjacent503/section Retry journey. SUBJECT-043 and supporting SUBJECT-031 remain partial as whole requirements; full native WaniKani parity remains active. The source/GREEN checkpoints below preserve the earlier review state. The final evidence decision is at the end.

## Historical source checkpoint

No concrete source defect found in the bounded fixture wiring at `1a3ce7711c54f84c56207ef313a037d419f6b779` versus `89d573d1`. At this checkpoint, final acceptance remained pending GREEN execution and actual manual evidence.

Reviewed `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/subject-adjacent-root-integrated-20261012` read-only. This report lives in the existing isolated `audit/community-readback-final-20261012` tree. Earlier reports and evidence were preserved.

## Source and safety

No actionable findings. The two safety facts are that the selector affects only the adjacent-content dependency, and section Retry leaves the loaded subject and other sections intact.

- `apps/ios/WaniKani/AppFlow/AppContainer.swift:2757` wraps only the catalog dependency when the closed selector is `.subjectDetailAdjacent`. Lines2782–2794 retain the base primary and relations repositories and the existing material, patterns, progress, and statistics dependencies. Ordinary catalog wiring still matches only `.subjectCatalog` at line2698; Search still matches only `.subjectSearch` at line2728. Nil or unrelated selection retains the base catalog dependency at line2767.
- The private actor adapter gains a `readSurface` argument with the existing `.subjectCatalog` default at line4486. The detail factory explicitly supplies `.subjectDetailAdjacent` at line2764; execution uses that value at line4509. First failure leaves the script lifecycle incomplete at lines4518–4520, so Retry executes the same admitted script again. Success returns the declared base catalog and completes that adapter lifecycle at lines4513–4517. Sync-date reads still delegate without consuming the script at line4524. No schema, persistence key, production repository, or mutation code changed.
- Existing `SubjectDetailViewModel.swift:268` loads the primary subject, marks it loaded, and awaits independent section loaders. `retryAdjacentContent()` at line312 calls only the adjacent loader. Lines709–730 clear only adjacent values/error, fetch the subject's level/object ordering, and retain subject identity checks on success and error. This review does not claim that existing production error/Retry behavior was defective.
- Existing closed launch selection rejects duplicate/missing/unknown identifiers in `HermeticFixtureScriptLaunchSelection.swift:30`. Executor resolution accepts only the script catalog for the supplied read surface at `HermeticFixtureScriptExecution.swift:272`; fail-once behavior at line408 uses the persistent attempt count. The new wiring reuses these boundaries rather than adding a second scripting mechanism.

## Test and RED evidence

`RootFactoryScenarioIsolationTests.swift:354` selects the exact immediate initial fail-once503 contract, creates a fresh run ID with deferred cleanup, and constructs the actual root with fixture capability injection and a production-constructor trap. It uses awaited model operations, required setup values, and observable state assertions. This is not a static-label test.

Lines401–414 load the ordinary catalog and Today first and require zero adjacent-script attempts. Lines416–438 require Room301 loaded, only the adjacent503 error, no neighbors, attempt1, no other section errors, and no outbound/mutation records. Lines440–459 require adjacent Retry to recover Kitchen307 at attempt2 while preserving subject, freshness, related-family states, material, patterns, assignment, and statistics. Lines461–470 retain catalog/count/isolation checks. `project.yml:210` registers the exact method in the strict scheme.

Read `docs/acceptance/subject-adjacent-fixture-2026-10-12/acceptance.md`, `native-red02-intended-failure-complete.log`, `native-red02-summary.json`, and `native-red02-tests.json` through EOF. RED02 is one actual method/one failed execution, zero passes/skips/expected failures. Its full test tree records four intended failures: adjacent error nil instead of503, premature Kitchen, and script attempts0 instead of1 and2. RED01's compiler failure executed zero tests and is not meaningful behavior RED. The packet keeps these results separate.

## Pending acceptance gates

Do not grant a final pass from this source checkpoint. Root must provide actual GREEN output, summary, and complete test tree for the exact implemented source. Manual evidence must show the loaded Room/error/Retry state, actual section Retry, recovered fixture neighbor/navigation, and unchanged primary content. Light/Dark default and Accessibility Medium families need matching originals and a dated action record, with scroll/focus/accessibility limits stated.

The postimplementation official comparison is still pending. The retained pre-observation names Room's real Residents/On Sale neighbors and distinguishes them from synthetic Kitchen. It did not induce official503/loading/Retry transients and cannot certify those live states. No same-data ordering or whole SUBJECT-043/031 acceptance follows from the fixture.

## Technical Analysis

- **Problem**: The admitted adjacent-detail script did not reach the detail factory's catalog dependency, so the native fixture could not expose its existing independent error/Retry behavior.
- **Solution**: The candidate uses the existing private catalog adapter with the adjacent read surface only for that selected dependency. The actual-root contract demonstrates the missing wiring in RED; GREEN and manual proof remain required.

Only this ignored report was authored. No product/source/project/index changes, builds/tests, UI, Simulator, network, credentials, stores, PRs, commits, or pushes. Used code-review, change-safety, Swift Testing, and unslop skills. Root retains all native/UI/shared-source lanes. This reviewer awaits the final evidence packet and will not repeat the unchanged source review.

## GREEN evidence checkpoint

Read the complete61-line `native-green01-complete.log`, `native-green01-summary.json`, and full `native-green01-tests.json` through EOF at evidence HEAD `8820f05d1a1cf6c032328671abeef8cd8fdd5e80`. The changed-file inventory since product `1a3ce771` contains evidence only, so the earlier source review still applies. No second source audit ran.

GREEN01 reports three methods and three passed executions, zero failures/skips/expected failures, on the assigned iPhone17/iOS26.0.1/23A8464 Simulator under `WaniKani-StrictFixtureAudit`. The summary interval is2026-10-12 04:23:25.803–04:33:42.830UTC. The methods are the selected adjacent503/Retry actual-root contract, `strictHostAdmitsOnlyTheActualFixtureRootGraph()`, and the neighboring `communityEditReadbackStrictRootGraphRemainsHermetic()`. This is one targeted behavior pass plus two root-isolation passes, not a whole-suite run or three adjacent journeys. Existing unrelated FirstLessons redundant-`#require` warnings remain in the complete output.

The meaningful RED02 failure is now followed by GREEN for the unchanged contract after narrow adapter wiring. This supports the selected failure, attempt0→1→2, independent recovery, and the asserted preservation/isolation boundaries. No new source blocker follows from the GREEN packet. Final acceptance remains withheld until the actual manual error/recovered four-mode packet, Retry/Next/back action record, and fresh official comparison arrive. Native model contracts do not certify rendered Retry delivery, layout, focus, scrolling, or spoken VoiceOver.

## Final manual evidence and acceptance

Reviewed integrated evidence HEAD `4c65d315d882678c022661ae37045383cd927aa9`, retaining manual commit `bcd753` and product `1a3ce771`. Changed files since GREEN evidence HEAD `8820f05d` are only the new manual packet; an exact `apps/ios` comparison against `1a3ce771` is empty. The earlier source review stands. No repeated source audit or additional reviewer ran.

Read the complete `docs/acceptance/subject-adjacent-manual-2026-10-12/README.md`, `manual-log.md`, `website-comparison.md`, and `manifest.json`. Independently checked all 16 originals against their SHA256, byte sizes, PNG dimensions1206×2622, sequence00–15, and exact file inventory. Inspected all 16 original PNG files through the image viewer. Tool display resizing did not modify the files; no derived or replacement images were created. These are 16 captures, not 16 tests.

The manual record pins the guarded `activeMidLevel` adjacent initial/immediate/fail-once503 selector, namespace `subject-adjacent-manual-20261012-01`, installed debug SHA256 `cf734b283de2f37f162e717f6d38b226ce866ccdf7c11f236909321cb1765b17`, assigned iPhone17/iOS26.0.1/23A8464, and actual process change44636→46960. I inspected retained evidence, not the live app or stores, and did not independently reconstruct the root's source-to-binary mapping.

No actionable pixel or evidence findings. Error originals02–05 show loaded Room identity, complete adjacent-only503 wording and visible Retry in Light/Dark at default `large` and Accessibility Medium. The warning wraps into two lines at Accessibility Medium without losing its message; 503 detail and Retry remain inside the card. Recovered originals06–09 show Room and complete `台所, Kitchen` Next in all four modes, without the error card. `manual-log.md:12` records the actual fresh-pixel Retry tap and the resulting accessibility diff. This is a delivered action, not a test that merely found a label. Lower primary content remains outside the viewport in some large-text originals; that does not establish lost content.

`manual-log.md:17` and originals10/11 agree on actual Next opening Kitchen and native Back returning to recovered Room. Original12 corroborates the recorded Context jump at line18 with the sentence, selected pattern, combinations, and Part/Roof cards. It does not certify audio or component-link actions. The cold launch at line20 retains the exact namespace/arguments and records new PID46960 with no postrestart Retry. Original13 shows restored Room plus Kitchen Next. Baseline/catalog originals01/14 both show 9 of10 unlocked; Today originals00/15 both show 3 lessons and12 reviews. Their visible content agrees with the log and the separate native preservation contract.

`website-comparison.md:3` dates the fresh signed-out public observation before and after the native journey. Line7 records actual Room→発売→Room link behavior and names the rendered primary label `Sale`, correcting the earlier `On Sale` wording without rewriting that history. Line9 keeps public Level9 Residents/Sale ordering separate from synthetic Level1 Kitchen. Line11 explicitly withholds live503/loading/Retry verification. The website record meets the bounded structural/navigation comparison gate, not equal-data, real-account, or live transient parity. No durable website PNG is claimed.

Scoped acceptance is supported by the prior source review, one meaningful RED02 failed execution with four assertions, three GREEN01 passing methods/executions, and the actual manual packet. Accept only the fixture wiring, rendered isolated503/Retry, recovered declared adjacency, recorded Next/native Back, this same-namespace restored route, and the shown four-mode error/recovered families. Keep both whole requirements partial.

Held/loading behavior, broader failure variants, live official503/Retry, ordinary gesture scrolling, landscape, spoken VoiceOver, focus traversal, keyboard interaction, measured hit targets, and arbitrary scroll-offset restoration remain unverified. The one wheel input with no movement at `manual-log.md:18` is a failed verification input, not a diagnosed ScrollView defect. The Context jump and exposed identity target do not supply a touch-scroll or VoiceOver pass. No source fix is justified by this packet.

### Technical Analysis

- **Problem**: A root-selected adjacent failure could not expose the existing independent error/Retry behavior, and source/model contracts alone did not establish visible action delivery.
- **Solution**: Narrow factory adapter wiring now has actual RED→GREEN evidence and guarded manual Retry/navigation/restoration captures. Those support this fixture slice while the loading, accessibility, orientation, live-transient, and whole-requirement gates stay open.

Only this existing ignored report changed. No source/project/index/evidence/registry edits, UI, native jobs, builds/tests, network, credentials, stores, commits, push, or PR operation. Root owns integration and the normal protected PR/squash workflow. Review ownership is released; the isolated review tree and its prior reports remain available.
