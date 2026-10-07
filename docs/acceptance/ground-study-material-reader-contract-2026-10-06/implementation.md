# Ground shared initial-material repair

October 6, 2026. IDs SUBJECT-013/032/033; supports LESSON-040/042.

## Acceptance and official observation

Read-only Computer Use in Helium Incognito, approximately 20:26 UTC:
[Unlocking Kanji Lessons](https://knowledge.wanikani.com/getting-started/unlocking-kanji/).
Opened the rendered public article through its public search and inspected AX
and inline screenshots, including the Meaning illustration and lower content.
The example presents a colored subject header, Radicals/Meaning/Readings/Examples
tabs, accepted meanings, a meaning mnemonic and hint, then Meaning Notes/Add Note
and User Synonyms/Add Synonym. The article separately describes Reading Notes.
This establishes note/synonym placement and meaning-versus-reading semantics,
not the owner's personal material or live save/delete behavior. No owner tabs,
live lesson/review, or editor were selected. No account was required.

The native Computer Use API has no durable screenshot-export method; detailed
URL/time/structure observations are retained instead. An initial stale-index
click and two native scroll attempts failed without changing the website;
fresh AX and Page Down exposed the relevant illustrations. Responsive mobile
layout, authenticated Ground detail and live mutation states remain unobserved.

1. Both actual-root readers must expose Ground's same synthetic meaning note,
   nil reading note and ordered synonym Floor before editing.
2. Actual local fixture clear must take precedence over defaults through new
   readers and reconstruction, without account projection change or outbound requests.
3. Keep the original account-generation checks, Lesson meaning-source failure
   ordering, Room's independent seed and unsupported Lesson-subject fallback.
4. Manually compare ungraded Lessons and detail Notes, Back/reopen and local clear
   across relaunch; inspect Light/Default, Dark/Default and Accessibility Medium.
   Live mutation is intentionally prohibited, not live-verified.
5. Repeat the public Helium comparison after the committed native repair.

## Technical Analysis

Problem: Lessons contained initial material for subjects 100/101/102, while full
detail seeded only Room 301. The actual Ground regression reproduced nil detail.

Solution: one private pure initial-lesson-material provider serves both readers.
Accepted persisted snapshots remain first, including explicit empty values.
Room retains its previous timestamp/content; Lesson failure injection still runs
before accepted-result/default lookup, and the captured repository still checks
the original account generation. No production repository or persistence format changes.

The first repair run executed four methods: Ground default, accepted-empty and
actual strict-root admission passed; the account/run-isolation neighbor crashed
at fixture construction. Exact outputs are retained in first-repair-*.json and
first-repair-build-test.log. Overall exit 65 is not a successful suite.

Source diagnosis: the neighbor reconstructed the first run while its strict
admission ledger remained installed. Registry installation requires no existing
ledger for that run. One targeted setup correction now calls the existing
prepareFixtureProcessRelaunch before reconstruction and uses root-owned disposal
on exit. Assertions and account-storage preservation are unchanged. The same
four methods will rerun; there is no guard bypass or broad harness repair.

## Final focused result

Run ground-shared-seed-lifecycle-rerun-20261006, October 6,
20:32:30.622–20:33:23.734 UTC. Same isolated iPhone 17 / iOS 26.0.1 (23A8464)
platform device 67109B9F-D2FE-42FD-83E0-92AAE86306DD and strict fixture scheme,
deny-all transport, parallel testing disabled. Exit 0: four executed methods,
four passed, zero failed/skipped/expected failures. Exact summary, test tree and
complete quiet log are retained as final-summary.json, final-tests.json and
final-build-test.log. Both Ground methods, actual strict root admission and the
unchanged account/run-isolation assertions executed.

Source boundary: parent 3aebe3d9 plus the shared-provider and single-test lifecycle
diff documented here. Independent review found no source or test-weakening issue.
This proves only the automated boundaries. Committed-app manual comparison,
appearances, native editor clear and actual process relaunch remain pending.
Empty-queue failure is separate and still unrepaired. No inventory verdict promotion.
