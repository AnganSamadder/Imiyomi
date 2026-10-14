# Community Views presentation repair

Scope: COMMUNITY-006 child metadata and COMMUNITY-021 ordinary topic rows,
using the existing COMMUNITY-044 optional/nonnegative Views policy. These broad
requirements remain partial. No new fixture, parser, API, schema, navigation,
account or write behavior is added.

## Acceptance

- Omit an invalid negative Views value from child metadata and ordinary rows.
- Preserve a genuine zero and positive supplied count.
- Preserve raw domain/API values; do not turn invalid/unknown data into zero.
- Extend the existing presentation test rather than add a registration/harness.
- Build the extracted committed candidate, run the existing presentation test,
  then manually open related topic4 (invalid) and2 (zero) via existing title
  navigation in the hermetic communityLoaded account.
- Compare relevant official guest metadata read-only in Helium; invalid server
  data is fixture-verified, not a live state to manufacture.
- Record Light/Dark default and Accessibility Medium representative metadata,
  with exact source/binary/fixture/device pins and remaining accessibility limits.

## Current evidence and limitation

The defect was observed during the preserved first-post audit: child4 visibly
showed -3 Views. Original local commit2985cd00 changed two display reads to the
existing policy. Its scalar negative assertion failed before the repair; the
combined post-repair candidate passed five methods/eight cases. Final combined
307c84be (including accepted Review172/173) passed12methods/17cases. Manual
negative omission and genuine-zero retention were observed in that combined
feature build; the exact results/images remain on preserved branch
feat/community-related-first-post-20261014 at598dffe5 and its acceptance packet.

Those are supporting findings, NOT fresh build/manual acceptance of this
extracted branch. Independent boundary review confirmed both code hunks and
test extension apply to accepted main3e24b6b3 without first-post implementation
or its new registrations. This branch includes only those two source/test files.

Storage fell to about722MiB after the combined test completed. No next build
starts without capacity recovery. Standalone build/test/manual/appearance
acceptance is blocked-verification by disk capacity, not marked passed.
No parity verdict/exclusion is changed and no full clean build is claimed.

No live account mutation, login or production credential/client is used.
The separate historical account incident remains recorded in the master history.

## Technical Analysis

- Problem: ordinary-row and child Views displays bypassed an existing valid-count
  presentation policy, allowing a supplied negative count to appear.
- Solution: reuse that policy at both read sites and assert raw -3 is preserved,
  ordinary presentation omits it and genuine zero remains zero.
