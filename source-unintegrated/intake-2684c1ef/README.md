# Original authentication source

This directory preserves the original authentication implementation, its tests and project configuration at `2684c1efda92e970a8506656b9b61a85ad8b64c9`. It is source for the unintegrated account implementation, outside the accepted app and Core targets.

The new source checks local cleanup before credential transitions. The original project adds a hostless WaniKaniAuthenticationContractTests target and WaniKani-AuthenticationContracts scheme. These changes came from `bd1407e1` and `22a1e364` on September 10, 2026. Original author and commit times are retained in the intake provenance. This publication does not activate that implementation or its test host.

The accepted active credential coordinator, account runtime and fixture guards remain authoritative. The retained original RootAppRuntime now includes the newer cleanup calls, but still belongs to the inactive original composition and has existing API differences. Admitting that composition requires separate implementation work; replacing accepted guards solely for source packaging would change product behavior.

The files retain the original `apps/ios` path suffix and exact checkpoint bytes. The committed generated `WaniKani.xcodeproj/project.pbxproj` delta remains in the local intake archive and is not an active project source. The current app continues to use its accepted XcodeGen configuration. No build, test or runtime pass is claimed for this retained source.
