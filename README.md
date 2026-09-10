# WaniKani

Private source and development history for the native WaniKani app. `main` includes the retrospective iOS source packages through checkpoint `63aeb0432b56f3cdef9d7bb3591e39c833785724`, with accepted safety adaptations and documented archive-only exclusions. The [change index](docs/change-index.md) follows the implementation and publication sequence. The [source catch-up record](docs/source-catchup.md) explains the assembled checkpoint and remaining integration limits.

This is a source publication, not a release or a claim that the assembled app builds or passes acceptance. Original composition and tests are retained; some original routes remain inactive or incompatible with the accepted account guards. Android remains parked in the private archive.

Read [Contributing](CONTRIBUTING.md) for PR, review, validation, and squash-merge requirements. [Repository identity](docs/repository-identity.md) explains the archive/new-repository cutover and independent PR numbering.

The repository name does not change the app name, bundle identifier, authentication configuration, or stored-data identifiers. This repository does not publish releases or deploy the app.

The [shared token package](packages/design-tokens/README.md) generates Swift and Kotlin constants. In that directory, run `bun run check` to validate committed output and `bun test` to exercise input validation and stale-output detection.

[Development history](docs/development-history.md) records the original milestones, archive mappings, and current acceptance limits.

[Historical publication handoff](docs/publication-handoff.md) preserves the earlier archive handoff. [Cutover mappings](docs/provenance/repository-cutover.json) identify the retained history and any recorded active-PR continuations.
