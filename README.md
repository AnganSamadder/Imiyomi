# Imiyomi

Imiyomi is an unofficial WaniKani client for iPhone. Connect your existing account to study radicals, kanji and vocabulary. Lessons and reviews require an internet connection. Study content comes from Tofugu LLC through the WaniKani API.

## Develop locally

The private Bun workspace has two packages. [`@imiyomi/ios`](apps/ios/README.md) owns the iPhone app, Swift core, tests and XcodeGen specification. [`@imiyomi/design-tokens`](packages/design-tokens/README.md) owns the shared colors, spacing and radii. The [public website](docs/beta-site/README.md) is maintained separately.

From the repository root with Bun 1.3.9 installed, run

```sh
bun install --frozen-lockfile
bun run check
```

This checks generated tokens, the iOS copy and the token generator tests. After editing the token source, run `bun run tokens:sync` and check again.

On macOS with Xcode, XcodeGen and SwiftGen installed, run

```sh
bun run ios:generate
bun run ios:open
```

The [iOS guide](apps/ios/README.md) covers native tests and isolated accounts. `bun run ios:build` and `bun run ios:test` use the iOS package’s existing build and test commands. They run separately from the workspace checks.

## Release and history

The [release preparation guide](docs/imiyomi-release-preparation.md) contains draft store copy, data credits and the checks for distribution.

Read [Contributing](CONTRIBUTING.md) for PR, review, validation, and squash-merge requirements. [Repository identity](docs/repository-identity.md) explains the archive/new-repository cutover and independent PR numbering.

The iOS release uses `com.angansamadder.imiyomi`. It installs separately from WaniKani and Imiyomi Preview. Login and Saved Work stay in the app that created them. See [release preparation](docs/imiyomi-release-preparation.md).

[Development history](docs/development-history.md) records the original milestones, archive mappings, and current acceptance limits.

The [source intake at `2684c1ef`](docs/catchup-2684c1ef.md) covers 215 development commits. Its [requirement snapshot](docs/provenance/requirements/current-2684c1ef.md) records 357 requirements, including failures and blocked checks.

[Historical publication handoff](docs/publication-handoff.md) preserves the earlier archive handoff. [Cutover mappings](docs/provenance/repository-cutover.json) identify the retained history and any recorded active-PR continuations.
