# Progress route-entry behavioral red

October 6, 2026. Baseline `d2405055`, test blob `54f0b9e050205de17d4b4fbdb73cd45b1f5e4e47`, tested project `94d5ed8e2203e1e2d89f4299eecb6a67e5723c62`. Test dispatch still calls the existing `load()`; no repair applied.

Owned `WaniKani-StrictFixtureAudit` process 97608 / session62654 exited65. Device67109B9F-D2FE-42FD-83E0-92AAE86306DD, iPhone17 / iOS26.0.1 / 23A8464. Unique `progress-route-entry-red-20261006` run and result, isolated compatible DerivedData, deny-all fixture guards, parallel testing disabled. Start19:29:55.613 UTC; finish19:30:47.436 UTC. The complete quiet log was read; both structured result documents were parsed and all failure nodes inspected. Full expanded snapshot diagnostics are preserved, not shortened, in the exact JSON.

Three methods ran and all failed; zero passes/skips/expected failures. The baseline never rereads on loaded re-entry: snapshot/count/activity remain old, failed re-entry never reaches the repository or displays its error, and the cancelled held-read journey never obtains the new result. Eight failure messages are preserved in [red-tests.json](red-tests.json), with totals in [red-summary.json](red-summary.json). No compilation/setup failure or manual-testing credit is implied.

Technical Analysis: these failures match the independently reproduced stale Progress screen. The subsequent repair must retain configuration and supplied sync time, join in-flight entry reads, detach cancelled waiters and avoid publishing cancelled snapshots. Production fetch performs existing GETs; this is not a cache-only read or full synchronization. Manual committed-product repeat and read-only Helium comparison remain required. Inventory verdicts unchanged.
