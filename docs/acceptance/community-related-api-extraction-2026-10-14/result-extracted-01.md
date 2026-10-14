# Extracted Related API host result

Root executed `sh docs/acceptance/community-related-api-extraction-2026-10-14/host-checks.sh extracted-01`
from the assigned `publish-community-related-api-20261014` worktree at commit
`71b9003471869c5b848e1e880b7254eff0437a54`. The preserved source-status receipt
contains only the newly created result directory. Production/test source is the
extraction committed as `63e1162f11caf2ae864585bc15f66a1b3a28713e`.

The complete saved outputs were read after execution; no rerun was performed to
prepare this note:

- [tests.log](results-extracted-01/tests.log): OS network denial confirmed with
  `errno=1`, followed by six tests in two suites passing in 0.078 seconds.
  No failing test is reported. These are the six existing methods listed in
  [dependencies.md](dependencies.md), not a count of their internal fixture cases.
- [exit-status.txt](results-extracted-01/exit-status.txt): exit code 0 at
  `denial-probe-and-tests`.
- [core-build.log](results-extracted-01/core-build.log) and
  [tests-build.log](results-extracted-01/tests-build.log): both zero bytes;
  no compiler diagnostics were emitted.
- [source-hashes.log](results-extracted-01/source-hashes.log): fourteen inputs.
  A subsequent `shasum -a 256 -c` check matched all fourteen current files,
  including the external canonical denial probe.
- [source-commit.txt](results-extracted-01/source-commit.txt) and
  [source-status.txt](results-extracted-01/source-status.txt) retain run provenance.

The test log and exit receipt have filesystem modification time
`2026-10-14T07:54:34Z`; this is artifact timing, not an independently recorded
start/end timestamp. The log identifies Testing Library 1085 and target platform
`arm64e-apple-macos14.0`.

This result verifies the actual extracted API contracts using injected synthetic
URLProtocol sessions and an in-memory auth recorder under OS network denial.
It does not verify fixture-root composition, native app compilation, Simulator
interaction, website parity, VoiceOver or live account behavior. Compiling the
existing Keychain/default-store types is not a claim that their resources were
accessed. No production/test source changed for this result commit. Integration
must compare input hashes before attributing these results to another tree.

## Technical Analysis

- Problem: canonical historical results alone did not verify the bounded API
  extraction against its current dependencies.
- Solution: preserve the fresh six-method host result, exact source hashes and
  full logs, with its host-contract scope kept separate from native/manual proof.
