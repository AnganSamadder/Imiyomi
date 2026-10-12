# Active failed-queue caption correction

Measured f7/0dc before evidence: Light Default3.438877:1FAIL, Dark5.512283:1PASS.
See caption-contrast-before.md for original sample coordinates/colors/hashes and
method. Active status text is not a disabled-control contrast exception.

Change only failed-queue status Text's foreground from system secondary to the
existing adaptive AppTheme.secondaryText. Preserve subheadline/Dynamic Type,
strings, card order, buttons, timeline and retry guards. This reuses the existing
native legibility palette; no new token/component, UIKit bridge, persisted data,
network change or theme-setting mutation. AppCard backgrounds remain unchanged.

Acceptance: committed strict app build/install identity, actual failed-queue
rendering in Light/Dark default and AXMedium, same-namespace eligible Retry plus
blank queue/control check, and independent original-pixel measurement≥4.5:1 in
both Default backgrounds. Recheck official rendered guide/API after the fix.
No static-color assertion or duplicate full retry suite; native01/02 preserve
the unchanged meaningful domain/guard results under their real source identities.
Build is compilation evidence, not a substitute for the manual/pixel checks.

Technical Analysis: only adaptive paint changes. The existing semantic palette
raises active message contrast without changing queue availability or layout.
Fresh final evidence is still required; the previous failed pixels remain.
