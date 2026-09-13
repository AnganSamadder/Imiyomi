# Catch-up through 2684c1ef

At accepted source `00337a1a3be58c7eeeb2d78fb9da45c9d2c53ef9`, the September 13 publication incorporates the fixed implementation checkpoint `2684c1efda92e970a8506656b9b61a85ad8b64c9`. It follows the original `63aeb0432b56f3cdef9d7bb3591e39c833785724` intake and preserves the existing main ancestry. Original implementation consists of 215 commits authored and integrated on September 9 and 10. These PRs and squash commits were created September 13; no dates or historical activity were manufactured.

The source groups retain completed Lesson totals, compact quiz and reference recovery, daily lesson allowance and picker readiness, reading-owned kana editing, Extra Study input/completion visibility, Review focus and save recovery, scoped Community navigation and link receipts, Item List recovery, catalog accessibility, Settings contrast, and their existing fixtures and tests. The original inactive composition receives its corresponding source deltas. The accepted active account and credential implementations remain authoritative.

## Publication order

The sequence starts with the original completed-total correction and then follows source development and concrete dependencies. Some file-level packages combine later corrections with an earlier change to avoid restoring superseded bugs. The shared reading-highlight option precedes the Lesson caller. Community contracts precede the corresponding original root wiring. Shared UI and fixture tests are retained after their source consumers because each existing file spans several earlier changes. Original implementation, integration and verification dates remain distinct in the PR descriptions and source mapping.

| PR | Change | Squash |
| --- | --- | --- |
| [#68](https://github.com/AnganSamadder/wanikani-mobile/pull/68) | fix(lessons): retain completed progress totals | `a6739ead` |
| [#69](https://github.com/AnganSamadder/wanikani-mobile/pull/69) | fix(extra-study): keep answer controls visible through study transitions | `e49db1f3` |
| [#70](https://github.com/AnganSamadder/wanikani-mobile/pull/70) | feat(fixtures): preserve lesson answer lookup and saved materials | `3f6abf54` |
| [#71](https://github.com/AnganSamadder/wanikani-mobile/pull/71) | fix(app): tolerate review teardown during sign-out | `1ba1f642` |
| [#72](https://github.com/AnganSamadder/wanikani-mobile/pull/72) | fix(study): allow readable lesson reading highlights | `89ff8b50` |
| [#73](https://github.com/AnganSamadder/wanikani-mobile/pull/73) | fix(lessons): clarify quiz progress and reference recovery | `a5a9a8f2` |
| [#74](https://github.com/AnganSamadder/wanikani-mobile/pull/74) | fix(lessons): keep Advanced selection available after daily allowance | `d82e7f5d` |
| [#75](https://github.com/AnganSamadder/wanikani-mobile/pull/75) | fix(fixtures): retain remaining daily lesson availability | `fd8502b8` |
| [#76](https://github.com/AnganSamadder/wanikani-mobile/pull/76) | fix(fixtures): isolate Advanced lesson picker reads | `ce8dd5a3` |
| [#77](https://github.com/AnganSamadder/wanikani-mobile/pull/77) | fix(community): scope link outcomes to their presentation | `8899b7bc` |
| [#78](https://github.com/AnganSamadder/wanikani-mobile/pull/78) | fix(fixtures): isolate Community root link actions | `179626c2` |
| [#79](https://github.com/AnganSamadder/wanikani-mobile/pull/79) | fix(progress): keep Item List labels and glyphs readable | `50ddf793` |
| [#80](https://github.com/AnganSamadder/wanikani-mobile/pull/80) | fix(app): reopen unchanged subject navigation roots | `e249121b` |
| [#81](https://github.com/AnganSamadder/wanikani-mobile/pull/81) | fix(subjects): stack catalog filters at accessibility sizes | `1e7458b4` |
| [#82](https://github.com/AnganSamadder/wanikani-mobile/pull/82) | fix(community): restore scoped topic paths and filters | `71691096` |
| [#83](https://github.com/AnganSamadder/wanikani-mobile/pull/83) | chore(auth): retain original checked cleanup and contract configuration | `844290ac` |
| [#84](https://github.com/AnganSamadder/wanikani-mobile/pull/84) | fix(settings): route Community through its owning navigation | `f30c4d9c` |
| [#85](https://github.com/AnganSamadder/wanikani-mobile/pull/85) | feat(app): preserve scoped Community navigation restoration | `ce8c5f87` |
| [#86](https://github.com/AnganSamadder/wanikani-mobile/pull/86) | fix(subjects): improve catalog picker contrast | `6fd85f95` |
| [#87](https://github.com/AnganSamadder/wanikani-mobile/pull/87) | fix(reviews): preserve input focus during save recovery | `9ec50e7d` |
| [#88](https://github.com/AnganSamadder/wanikani-mobile/pull/88) | feat(lessons): scope kana chart edits to the reading prompt | `55b903dc` |
| [#89](https://github.com/AnganSamadder/wanikani-mobile/pull/89) | fix(settings): keep save recovery text readable | `f9b3894e` |
| [#90](https://github.com/AnganSamadder/wanikani-mobile/pull/90) | fix(reviews): increase kana chart caption contrast | `616b7d3e` |
| [#91](https://github.com/AnganSamadder/wanikani-mobile/pull/91) | fix(subjects): improve catalog level summary contrast | `6e7e275e` |
| [#92](https://github.com/AnganSamadder/wanikani-mobile/pull/92) | fix(reviews): keep save recovery readable while editing | `75a3f7be` |
| [#93](https://github.com/AnganSamadder/wanikani-mobile/pull/93) | fix(progress): reveal Item List save recovery | `3206338d` |
| [#94](https://github.com/AnganSamadder/wanikani-mobile/pull/94) | test(fixtures): retain progress and audio recovery controls | `d3ff64c4` |
| [#95](https://github.com/AnganSamadder/wanikani-mobile/pull/95) | fix(app): retain Community dismissal in pushed destinations | `64bf929d` |
| [#96](https://github.com/AnganSamadder/wanikani-mobile/pull/96) | fix(study): use adaptive contrast for kana placeholders | `211eb991` |
| [#97](https://github.com/AnganSamadder/wanikani-mobile/pull/97) | fix(progress): align navigation and Refresh appearance | `09f6b297` |
| [#98](https://github.com/AnganSamadder/wanikani-mobile/pull/98) | fix(community): reveal navigation save recovery on routed topics | `e02df412` |
| [#99](https://github.com/AnganSamadder/wanikani-mobile/pull/99) | fix(community): reveal post link receipts and external disclosures | `a770132e` |
| [#100](https://github.com/AnganSamadder/wanikani-mobile/pull/100) | test(ios): retain lesson fixture lookup and picker recovery | `efd9abb0` |
| [#101](https://github.com/AnganSamadder/wanikani-mobile/pull/101) | test(ios): retain isolated Community root link plans | `d3807f98` |
| [#102](https://github.com/AnganSamadder/wanikani-mobile/pull/102) | test(ios): retain shared study and recovery UI journeys | `6f1cada1` |
| [#103](https://github.com/AnganSamadder/wanikani-mobile/pull/103) | chore(ios): preserve inventory status reporting script | `de82354a` |
| [#104](https://github.com/AnganSamadder/wanikani-mobile/pull/104) | docs(provenance): record current requirement and pause snapshot | `00337a1a` |


## Source coverage and retained evidence

The [source-to-PR map](provenance/intake-2684c1ef.json) accounts for all 38 changed source/configuration paths at the accepted checkpoint: 22 exact copies, 12 mapped into the published layout, three explicitly unintegrated source/configuration files and one generated project retained locally. Every retained destination matches its released source package. No unexplained source gap remains.

The original source paths, accepted destinations and actual PR/squash references remain separate in that mapping. Existing publication adaptations, imports and prior extraction boundaries stay intact, including the accepted Lesson session and account guards. The original intake is retained locally at `refs/intakes/2684c1ef`; raw evidence history is not pushed to GitHub.

The [current requirement snapshot](provenance/requirements/current-2684c1ef.md) records 357 rows, including five added requirements. It preserves two verified, 346 partial, five blocked-verification and four missing rows. Its recorded manual and automated failures remain explicit. The earlier 352-row snapshot is unchanged and remains the historical cutoff record. Publication does not certify current behavior or promote a requirement because its source merged.

Committed parity evidence remains indexed in the publisher's local archive. It contains 1,674 changed paths, 3,516 historical version records and 1,808 original blobs. The nine uncommitted files were copied read-only and checked for stable bytes and metadata before and after the snapshot. They include the modified CURRENT_STATUS.md and the three authorized evidence directories. They are observed working-tree evidence, not authentic original commits.

Raw screenshots, copied website references and identifying runtime metadata are not uploaded. The sanitized pause summary records that the latest Community navigation-save warning was visible before any Copy, Share or Retry action. Those later actions have no claimed result. The generated original Xcode project remains indexed in the local intake Git history; the original hostless authentication configuration is retained with its explicitly unintegrated source.

## Integration limits and handoff

The FAST packaging policy permits incomplete or nonbuilding intermediate source packages. No new builds, tests, Simulator recovery or manual acceptance runs were performed. Existing source results retain their original scope; the final assembled app is not claimed to compile or pass runtime, visual or accessibility acceptance.

The original RootAppRuntime and AppContainer remain distinct from the accepted active entry. Their older constructors, access boundaries and original Search initializer still need separate implementation reconciliation. New original checked-authentication cleanup and hostless contract tests are preserved in [source-unintegrated](../source-unintegrated/intake-2684c1ef/README.md), with exact source and original configuration. They are not activated by this publication. The retained parity-status command requires explicitly supplied local inventory/status paths because the private reference directory is not published.

Implementation remains paused. Its checkout, index, uncommitted files, branch pointers, processes, Simulator devices and live account were not modified. The coordinator authorized this fixed intake and owns the ongoing handoff boundary. The publisher uses a separate clone and independent branches, with one integration writer. No newer moving checkpoint is imported and no recurring publication loop is created.

The repository remains private under the owner's personal account. PR-only squash merging, resolved review conversations, linear history, blocked main force pushes/deletion and no bypass actors remain enforced. Actions remain disabled under the existing policy; no billing, visibility or CI-restoration change was made. Future implementation follows [Contributing](../CONTRIBUTING.md) and needs a separately agreed source boundary.
