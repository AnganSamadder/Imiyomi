# Native WaniKani app

The app currently opens an offline Kana Chart. Tap Kana Chart, select characters from Basic, Voiced, Combined or Small, use Backspace to delete one character, and tap Done to return. Reopening retains the composed text for the current app session. No account or network connection is needed.

Generate and open the native project:

```sh
cd apps/ios
xcodegen generate
open WaniKani.xcodeproj
```

Choose the WaniKani scheme and an iOS 17 or later Simulator. The Xcode scheme runs the selected model/converter tests and the chart interaction test. Project files and build output stay ignored. App identity remains `com.angansamadder.wanikani` with displayed name WaniKani.

For ordinary Foundation-only tests, run this from the repository root:

```sh
WANIKANI_NETWORK_DENY_ALL=1 swift test --package-path apps/ios --jobs 2 --skip 'TokenVerificationTests|AuthenticationManagerTests|KeychainWrapperTests'
scripts/test-token-verification.sh
scripts/test-credentials.sh
```

The second command builds with application network denial enabled, then runs only `TokenVerificationTests` in a macOS sandbox that denies network access. The tests inject immutable in-memory URLProtocol responses. A socket probe must return EPERM or EACCES before the suite starts; any other result fails the command. The application deny flag is removed only inside that sandboxed child. There is no unsandboxed fallback. Set `AUTH_TEST_SCRATCH_PATH` to use a separate build directory if needed.

The credential command runs `AuthenticationManagerTests` and `KeychainWrapperTests` behind the same OS denial and permission probe. Manager tests inject synthetic credential and session stores. Keychain tests exercise real macOS Security calls with a fresh UUID service for each test and delete only that service's test item. They do not use the production Keychain service. Set `CREDENTIAL_TEST_SCRATCH_PATH` to choose a separate build directory.

Both scripts use SwiftPM's `--disable-sandbox` option to avoid a nested manifest sandbox. The enclosing OS network denial remains active. The ordinary Swift and Xcode suites keep application network denial enabled and skip these three separately executed suites. The iOS target still compiles their sources, but this CI split does not establish iOS Keychain runtime behavior. The credential round trips run on macOS; iOS runtime verification remains separate.

The core library verifies API tokens with a fresh authenticated GET to the official `/v2/user` endpoint. It rejects redirects and unexpected response URLs, bypasses caches and cookies, and returns typed transport or decoding failures. Verification itself does not store credentials or connect an account in the app. Separate credential components handle local save, replacement, and sign-out transactions; application connection still requires explicit composition. Returned decoding errors can contain rejected response values and should not be logged as redacted diagnostics.

The Summary model calculates due counts and a rolling 24-hour forecast with an injected clock. It groups identical API timestamps and includes the exact horizon. Its convenience count properties use the wall clock.

The chart is an extracted existing capability, not a complete Review session. Account connection, Today UI and study flows arrive through separate scoped PRs.
