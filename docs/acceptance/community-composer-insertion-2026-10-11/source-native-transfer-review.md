# Community 041 native-transfer trial review

Scoped source/spec CLEAR: no actionable defect found in commit `2f715f0cf9c6a4af242ef147d6b2498f1ec7b8d5` against parent `5335f7d49095f0a8e37937455b32510543f71578`. This is not native focus acceptance.

## Technical Analysis

Problem: retained actual Next replay lost the keyboard without a body responder. Source supported competing explicit SwiftUI title-dismiss requests and UIKit body acquisition, but did not prove event order.

Solution: creation-only trial removes the body-true→title-nil onChange block and the title-nil write in onSubmit. Next now requests body intent only. Exactly four deleted lines in one product file, `CommunityTopicCreationView.swift`; no other source changes in this commit.

## Checks and limits

Standards: the injected creation `@ObservedObject`, private body intent, title FocusState, bindings, default title focus, and persist-on-disappear lifecycle remain unchanged. Title-gained still clears body intent. Title's lock guard and body's locked/corrupt editing admission remain unchanged. SwiftUI Done still clears both title and body. The shared native body bridge, its accessory Done, native delegate reporting, setter authority, and all editing/Reply callers are unchanged. No schema, store, permission, submit, root, or project changes.

Specification: implements exactly the two-removal falsifier, without yield, timer, retry, probe, additional focus flag, or unassociated FocusState. No confirmed responder state is inferred from `isBodyFocused`.

Read the immutable full diff and surrounding title/body/lifecycle/toolbar code. `git diff --check 2f715f0c^..2f715f0c` passed. No typecheck, tests, Xcode, Simulator, UI, network, or commits by reviewer.

Root must require actual Next→body caret/native Done and a character entering body without refocus, unchanged title/no newline, native Done dismissal, body→title transfer, direct body tapping, lock denial, and Cancel/reopen preservation. If these fail, the hypothesis is insufficient; source clearance does not override the rendered failure.

Worker category test remains untouched at hash-object `0a712f6b12546d407142bb684e14e1bb87d8665b`. This report is ignored under `.local/project-ops/`. Used code-review, swiftui-expert-skill, and change-safety.
