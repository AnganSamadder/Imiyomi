# Imiyomi

Imiyomi is an unofficial WaniKani client for iPhone. Connect an existing WaniKani account to study radicals, kanji and vocabulary. Lessons and reviews require a connection. Study content comes from the WaniKani API. WaniKani is a service from Tofugu LLC.

This is source publication. The assembled app is not claimed to build or pass runtime acceptance. Accepted account/security adaptations remain in place; original incompatible composition and authentication source stay explicitly unintegrated. Android remains parked in the private archive.

Read [Contributing](CONTRIBUTING.md) for PR, review, validation, and squash-merge requirements. [Repository identity](docs/repository-identity.md) explains the archive/new-repository cutover and independent PR numbering.

The repository name does not change the app name, bundle identifier, authentication configuration, or stored-data identifiers. This repository does not publish releases or deploy the app.

The [shared token package](packages/design-tokens/README.md) generates Swift and Kotlin constants. In that directory, run `bun run check` to validate committed output and `bun test` to exercise input validation and stale-output detection.

[Development history](docs/development-history.md) records the original milestones, archive mappings, and current acceptance limits.

The [source intake at `2684c1ef`](docs/catchup-2684c1ef.md) covers 215 development commits. Its [requirement snapshot](docs/provenance/requirements/current-2684c1ef.md) records 357 requirements, including failures and blocked checks.

[Historical publication handoff](docs/publication-handoff.md) preserves the earlier archive handoff. [Cutover mappings](docs/provenance/repository-cutover.json) identify the retained history and any recorded active-PR continuations.
