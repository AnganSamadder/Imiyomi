# Actual-root lifecycle failure

Native02 compiled and executed six methods. Five passed; the legacy all-root
factory method crashed. Its test-specific stdout reports the Review account
effect coordinator precondition at RootReviewAccountEffectScope.swift235:
`A Review scope must be drained before another account is activated.`
The actual summary and test tree retain5passed/1failed, not six passes.

The root test's final account switch calls logout and login directly while the
hosted native root retains an active Review scope. The supported authentication
API performs that transition after draining the current generation. Existing
NativeAccountTransitionBoundaryTests independently use this same API. Root
updates only the selected legacy test to call performAccountTransition for logout
and subsequent login, assert signedOut and an empty active scope, then assert the
fresh signed-in result. No production guard, source behavior, isolation assertion
or test selection is weakened. After logout no token remains, so the existing
login contract returns authenticated with accountChanged false.

This is a demonstrated test-lifecycle failure after behavior started, distinct
from the earlier missing-helper compilation failure. The next focused run is
justified by that new evidence; it is not another infrastructure preflight or
blind retry. It reuses unchanged app/Core compilation and a fresh03 result path.
Manual session validation and publication remain pending until the root gate
passes. No owner Reviews typing work or phone/video data is inspected.

The diagnostic export also contains historical host reports. Only the exact
test-run stdout was read; unrelated reports are not opened or published. The
local complete diagnostic export remains preserved outside version control.

## Technical Analysis

- Problem: the selected legacy test bypasses the current account drain boundary
  and triggers its valid generation guard during immediate reauthentication.
- Solution: exercise the supported drain-and-transition API in that test and
  retain all existing factory, persistence, mutation and no-network checks.
