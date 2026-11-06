# Recovery Sign Out

S03B keeps Retry Sync as the primary recovery action. Sync-error and cached-reader screens now use the existing secondary Sign Out control and its explicit account-clear confirmation. Cancel preserves the current recovery or cached screen; confirmation calls the existing root-owned cleanup flow. Preference retention wording is unchanged.

The change does not alter cache eligibility, account generation, credentials, repositories, or the bounded 20-subject bootstrap display preview. The cached reader still receives no new writer or container.

## Verification

Production source `d3038ff`; final UI harness `7f4856b`, based on accepted main `1685343`.

- `s03b-before-03`: the corrected offline fixture reached Sign Out and failed waiting for confirmation after the old button immediately cleared the synthetic account. One failure, no passes/skips. Earlier before-01/02 fixture-selection failures are not regression evidence.
- `s03b-after-01`: interrupted during XCTest's repeated default alert handling when Cancel was outside the largest-text alert viewport. No pass claimed.
- `s03b-after-02` at `7f4856b`: 3 UI passed, zero failures/skips. Cached dark Accessibility XXXL took 44.075 seconds, sync recovery 12.261 seconds, and the existing normal Settings Sign Out journey 30.453 seconds. Exact minima 0 unit/3 UI, count, transport-marker and runtime-warning validation all passed.
- Independent diff review found a duplicated appearance argument in the test. The factory now selects dark mode directly for the larger-text case. Production diff had no actionable finding.
- Added-line SwiftLint and adaptive foreground checks passed across three changed Swift files.

Manual light and dark Accessibility XXXL checks reached Sign Out on the recovery screens. The native alert separates long warning text and actions into scrollable areas. Scrolling its action area revealed Cancel, which preserved both recovery and cached-reader state. Test gestures now follow that observed action area.

The existing native confirmation policy was reused; no new website capability is claimed. No authenticated website account, live data changes, phone installation, spoken VoiceOver or hardware verification. The inherited broad suite remains non-green; see [test-foundation failures](../test-foundation/known-broad-failures.md).

## Synthetic captures

| Recovery, light | Confirmation, light |
| --- | --- |
| ![Secondary Sign Out below recovery controls](recovery-light.png) | ![Explicit account-clear confirmation](confirmation-light.png) |

| Cached reader, dark Accessibility XXXL | Cancel after scrolling the alert actions |
| --- | --- |
| ![Reachable secondary Sign Out](cached-dark-larger.png) | ![Reachable native Cancel action](confirmation-dark-larger.png) |

These are final-candidate captures. The before-change evidence is the executable confirmation regression, not a matched visual comparison. Largest-text warning and action content scroll independently. This verification does not establish spoken VoiceOver focus or orientation behavior.
