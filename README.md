# WaniKani

Private source and development history for the native WaniKani app. `main` contains accepted publication foundations. The application import remains in draft until its recorded product acceptance gates pass.

Read [Contributing](CONTRIBUTING.md) for PR, review, validation, and squash-merge requirements. [Repository identity](docs/repository-identity.md) explains the small set of references affected by a future repository rename.

The repository name does not change the app name, bundle identifier, authentication configuration, or stored-data identifiers. This repository does not publish releases or deploy the app.

The [shared token package](packages/design-tokens/README.md) generates Swift and Kotlin constants. In that directory, run `bun run check` to validate committed output and `bun test` to exercise input validation and stale-output detection.

[Development history](docs/development-history.md) records the original milestones, archive mappings, and current acceptance limits.

[Publication handoff](docs/publication-handoff.md) lists the accepted foundations, unfinished draft PRs, enforced checks, and source-to-publication mappings.
