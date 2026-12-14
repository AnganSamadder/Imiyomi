# Shared design tokens

`src/tokens.json` defines ten colors, six spacing values, and three corner radii. The package generates the checked-in Swift and Kotlin files under `dist/`. It has no npm dependencies and runs with Bun 1.3.9.

From the repository root:

```sh
bun run --cwd packages/design-tokens build
bun run --cwd packages/design-tokens check
bun run --cwd packages/design-tokens test
```

`build` validates the input and writes both artifacts. `check` validates the same input, compares the expected content with both files, and exits unsuccessfully if either file is missing or stale. It never updates files. `test` runs the generator in isolated temporary directories and checks generation, stale and missing artifacts, malformed input, and a change in both languages. `lint` is an alias for `check`; it does not apply a separate style linter.

The schema requires the existing groups and names. Colors must use six hexadecimal digits after `#`. Spacing and radius values must be nonnegative integers no greater than 2,147,483,647 so Kotlin continues to infer `Int` constants. Adding or renaming a token requires updating the contract in `scripts/build.ts` and its platform consumers. The package does not claim to typecheck TypeScript, Swift, or Kotlin. Bun executes the script and tests; native builds remain the responsibility of each app.

## App integration

The package writes only to `packages/design-tokens/dist/`. From the repository root, run `bun run tokens:sync` to regenerate both outputs and copy the Swift artifact to [the iOS theme](../../apps/ios/Imiyomi/Shared/Theme/WKDesignTokens+Generated.swift). Run `bun run tokens:check` to check both outputs and compare the iOS copy byte for byte without writing files.

The Kotlin output uses `com.angansamadder.imiyomi.android.tokens`. No Android app is present in this workspace. The generated type names and all token values remain unchanged.

## Development history

Commit `72f428d7526849fe7941aba40d07ccaeb76ff061` introduced this package on February 26, 2026 at 03:57:33 UTC-05:00. Commit `a8145dbe1541ca1ab061dffed73d61c893dae760` changed the radical, kanji, and vocabulary colors later that day at 18:01:22 UTC-05:00. Those are the original Git author and committer timestamps, not claims about app acceptance or manual verification.

This publication uses the package from source checkpoint `63aeb0432b56f3cdef9d7bb3591e39c833785724`. That initial publication preserved the token JSON and both generated artifacts byte for byte. Publication preparation replaces the original success-only check with a content comparison and input validation, adds executable regression tests, removes the echo-only typecheck command, and separates shared generation from app synchronization. These checks were added during publication preparation; they are not historical test evidence.
