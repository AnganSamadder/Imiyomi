# Native WaniKani code

The first extracted capability decodes Summary responses into due lesson/review counts and a rolling 24-hour review forecast. It uses an injected time for deterministic queue boundaries. The forecast combines entries at the same API-provided timestamp and includes reviews due exactly at the 24-hour horizon.

Run its native tests with `swift test --package-path apps/ios --jobs 2` from the repository root. This builds the actual extracted module and executes XCTest on macOS. These Foundation-only models also target iOS 17. App UI and its Simulator checks will arrive in separate reviewed changes.

The source `SummaryData` convenience count properties use the current clock. Consumers needing reproducible time should use `DashboardForecast(summary:now:)`. No network, credentials or account storage is involved in this module.
