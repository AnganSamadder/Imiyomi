# Imiyomi for iOS

Imiyomi is an unofficial WaniKani client. The app connects to an existing WaniKani account for online lessons and reviews. WaniKani and its study content are provided by Tofugu LLC.

Generate and open the native project:

```sh
make -C apps/ios generate
open apps/ios/Imiyomi.xcodeproj
```

Choose the Imiyomi scheme and an iOS 17 or later Simulator. Use an isolated fixture session with network denial for verification. The generator creates both the app-local project and the root project. Generated projects and build output stay ignored.

The Home Screen displays Imiyomi. The app uses bundle identifier `com.angansamadder.imiyomi`. The Swift import names `WaniKani` and `WaniKaniCore` preserve runtime type identity, including for SwiftData. The ImiyomiCore target produces `WaniKaniCore.framework` so Swift can load the existing module.

For macOS package and credential verification, use the filtered SwiftPM invocation in the [native workflow](../../.github/workflows/native.yml) and these guarded entry points.

```sh
scripts/test-token-verification.sh
scripts/test-credentials.sh
```

The token verification script builds with application network denial enabled, then runs only `TokenVerificationTests` in a macOS sandbox that denies network access. The tests inject immutable in-memory URLProtocol responses. A socket probe must return EPERM or EACCES before the suite starts. The application deny flag is removed only inside that sandboxed child. Set `AUTH_TEST_SCRATCH_PATH` to use a separate build directory if needed.

The credential command runs `AuthenticationManagerTests` and `KeychainWrapperTests` behind the same OS denial and permission probe. Manager tests inject synthetic credential and session stores. Keychain tests exercise real macOS Security calls with a fresh UUID service for each test and delete only that service's test item. They do not use the production Keychain service. Set `CREDENTIAL_TEST_SCRATCH_PATH` to choose a separate build directory.

Both scripts use SwiftPM's `--disable-sandbox` option to avoid a nested manifest sandbox. The enclosing OS network denial remains active. The ordinary Swift and Xcode suites keep application network denial enabled and skip these three separately executed suites. The iOS target still compiles their sources, but this CI split does not establish iOS Keychain runtime behavior. The credential round trips run on macOS; iOS runtime verification remains separate.

The core library verifies API tokens with a fresh authenticated GET to the official `/v2/user` endpoint. It rejects redirects and unexpected response URLs and bypasses caches and cookies. Separate credential components handle local save, replacement, and sign-out transactions. Treat returned decoding errors as potentially sensitive because they can contain rejected response values.

## Appearance

Settings → Appearance controls display mode and color theme independently. Imiyomi and System are the defaults. Classic keeps the stored value `wanikani` and its original colors. Matcha, Sakura and Ink keep their existing values. Restore defaults changes only appearance.

Reviews show **Meaning** or **Reading** in bold white text on the subject card. Lesson quizzes, Extra Study and the sample use the selected theme’s accent on neutral cards. Subject and feedback colors keep their existing meanings.

Check the [editable app icon and render instructions](../../docs/brand/README.md) before updating the catalog.
