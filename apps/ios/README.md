# Native WaniKani app

The app currently opens an offline Kana Chart. Tap Kana Chart, select characters from Basic, Voiced, Combined or Small, use Backspace to delete one character, and tap Done to return. Reopening retains the composed text for the current app session. No account or network connection is needed.

Generate and open the native project:

```sh
cd apps/ios
xcodegen generate
open WaniKani.xcodeproj
```

Choose the WaniKani scheme and an iOS 17 or later Simulator. The Xcode scheme runs the selected model/converter tests and the chart interaction test. Project files and build output stay ignored. App identity remains `com.angansamadder.wanikani` with displayed name WaniKani.

For Foundation-only tests, run `swift test --package-path apps/ios --jobs 2` from the repository root. The Summary model calculates due counts and a rolling 24-hour forecast with an injected clock. It groups identical API timestamps and includes the exact horizon. Its convenience count properties use the wall clock.

The chart is an extracted existing capability, not a complete Review session. Account connection, Today UI and study flows arrive through separate scoped PRs.
