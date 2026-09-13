# WaniKani

Private source and development history for the native WaniKani app. The latest retrospective intake is `2684c1efda92e970a8506656b9b61a85ad8b64c9`, including 215 development commits after the original published checkpoint. The [latest catch-up record](docs/catchup-2684c1ef.md) links its source changes, PRs and remaining integration limits. The [current requirement snapshot](docs/provenance/requirements/current-2684c1ef.md) preserves 357 source requirement rows and their recorded failures and blocked verification.

This is source publication. The assembled app is not claimed to build or pass runtime acceptance. Accepted account/security adaptations remain in place; original incompatible composition and authentication source stay explicitly unintegrated. Android remains parked in the private archive.

Read [Contributing](CONTRIBUTING.md) for PR, review, validation, and squash-merge requirements. [Repository identity](docs/repository-identity.md) explains the archive/new-repository cutover and independent PR numbering.

The repository name does not change the app name, bundle identifier, authentication configuration, or stored-data identifiers. This repository does not publish releases or deploy the app.

The [shared token package](packages/design-tokens/README.md) generates Swift and Kotlin constants. In that directory, run `bun run check` to validate committed output and `bun test` to exercise input validation and stale-output detection.

[Development history](docs/development-history.md) records the original milestones, archive mappings, and current acceptance limits.

[Historical publication handoff](docs/publication-handoff.md) preserves the earlier archive handoff. [Cutover mappings](docs/provenance/repository-cutover.json) identify the retained history and any recorded active-PR continuations.
