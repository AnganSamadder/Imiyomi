# Committed copy-fix app build

Source cb49bb45. Actual owned app-only build result succeeded, zero compiler,
analyzer warnings or errors. Result interval 2026-10-13T13:44:12.743Z–13:44:32.918Z.
Exact build-results.json and recovered returned output are retained.

The pipeline exited 1 because tee's output directory was initially created relative
to apps/ios instead of the canonical root. The original capture error remains in
build.log; xcodebuild's individual shell exit was not separately captured. Its
actual result bundle confirms success. No capture-only build rerun was performed.

StrictFixtureAudit, existing compatible integrated-recovery-98886478 DerivedData,
explicit FF33/iPhone17/iOS26.0.1, arm64, signing disabled. No test execution or GUI
input overlapped this build. Retained app:
.local/artifacts/ProgressCriticalEmpty-current-20261013-01/WaniKani.app.
Debug SHA256:5859f8ce75d483d555f67d5704e2fbaa735f5973036eca253100073717b364d2.
Only FF33 was installed/launched. Prior Subject account namespace and revision2
were preserved, not reset or transformed. Manual evidence is separate.
