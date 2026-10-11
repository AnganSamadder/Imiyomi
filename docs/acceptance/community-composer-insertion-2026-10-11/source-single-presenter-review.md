# Community 041 single-Hub editor presenter review

Scoped source/spec CLEAR: no actionable defect found in the exact working delta against `d2ee3c93e954f709e300b4df5625161771624205`. Reviewed `CommunityHubView.swift` blob `4ff459d9347d8850b5e1e665a88e0a775f32912f`: 20 insertions / 16 deletions, sole changed product file. This review does not cover later edits or assert native acceptance.

## Technical Analysis

Problem: valid repeated topic frames can have equal destination values, allowing multiple per-frame sheet bindings to address the same editor.

Solution: Hub directly observes its existing editing child and hosts one editor sheet; topic views no longer own editor presentation and retain child observation for target-specific result labels. Navigation values and saved frames remain unchanged.

## Standards and safety

The two safety facts hold at source level: the same existing editing instance remains the sole draft/transaction owner, and retained topic frames no longer own editor sheet bindings.

- `CommunityHubView.swift:5947` adds injected `@ObservedObject editingViewModel`; init assigns `viewModel.editing` at `:5969`. No new editor/model, copied state, lifetime flag, or observer forwarding is introduced.
- Typed binding at `:5980` returns false unless the current leaf is a topic, then reads the observed child's existing flag. Its false setter is likewise gated to a topic leaf and delegates to the unchanged async `editingViewModel.dismiss()`.
- One Hub editor sheet exists at `:6052`; the topic's binding and editor sheet are removed. Its `@ObservedObject` child and target-specific result label reads remain. The Hub initializer's API and caller construction are unchanged.
- Route leave to Hub/profile makes the getter false and does not authorize the binding's dismissal setter. This preserves the prior guard's non-topic behavior: it does not clear draft, transactions, or the child's presentation flag. Returning to a topic with an uncleared flag can make the flag eligible again, as with the previous shared-child per-topic bindings. Do not claim route leave now clears pending state or automatically persists a draft; no such behavior was added.
- Pending dismissal remains guarded by unchanged `CommunityEditingViewModel.dismiss` (`:254`, return before flag/storage change) and the editor's existing `interactiveDismissDisabled(state.isPending)`. Explicit Cancel/discard behavior and asynchronous persistence are unchanged.
- Permission decisions in `presentPostEditor`/`presentTopicEditor` and the child's admitted `present` branches are unchanged. Merely observing/presenting its existing flag does not create a writer or grant new access. No schemas, stores, models, runtime admission, equality/hash, navigation filter/persistence, project, or test changes appear in this delta.

## Specification and remaining gates

The delta implements the requested single-presenter boundary and preserves repeated-frame compatibility without deduplication or schema changes. No source defect established by this review requires another speculative change.

Root still needs native typecheck and actual hosting replay: visible topic Edit Post/Topic, Cancel/swipe/reopen with exact draft, repeated `[A,A]` or `[A,B,A]` restoration with one sheet, pop/filter preservation, non-topic route leave/return, pending-dismiss protection, and Reply/New Topic/link-sheet neighbors. The stable Hub anchor must be proven to present while a topic is pushed. A source search or model Boolean cannot establish that rendered behavior.

Worker performed diff/name/stat inspection, nearby binding/init/sheet reads, unchanged pending-dismiss source checks, `git diff --check d2ee3c93` (clean), and blob/preservation checks. No syntax parse, native test, build, Simulator, UI, network, commit, or push by worker. Root reported syntax-only PASS and native07 stopped before a test result due disk pressure; this report credits no native07 success and requests no build retry or cleanup.

The unrelated worker category test remains hash-object `0a712f6b12546d407142bb684e14e1bb87d8665b`, untouched. This report is ignored under `.local/project-ops/`. Used code-review, swiftui-expert-skill, and change-safety.
