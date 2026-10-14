# Targeted native compilation repair

The first native six-method run ended65 before executing tests. Registering the
existing AppContainerTests file in the integration target requires its existing
User+Mock.swift helper, which the first registration omitted. The compiler reports
`type 'User' has no member 'mock'` at the unchanged method on line5267. Root adds
that helper only. No production source, fixture behavior, assertion or selected
test changes. Existing unrelated warnings are retained without a cleanup detour.

One targeted rerun uses fresh result path native-resumed-20261014-02 and the same
owned DerivedData from01. App/Core sources are unchanged, so this reuses their
compilation; the changed test source graph is regenerated through XcodeGen.
Original log, xcresult and exit65 remain intact. A successful compilation alone
will not prove test execution or manual parity. Fresh manual session comparison
remains pending, and no live authentication or revocation is permitted.

## Technical Analysis

- Problem: the newly registered legacy root test file needs an existing helper
  missing from its integration target.
- Solution: register User+Mock.swift and rerun the same six-method selection
  once, preserving the first failure and reusing unchanged app compilation.
