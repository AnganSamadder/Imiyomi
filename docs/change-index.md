# Application development changes

This index follows focused publication PRs. Original implementation, integration and verification dates stay distinct from publication dates. Each row contributes to a capability; merging one row does not promote the overall product requirement.

| Change | Original history | Publication | Scope and validation |
| --- | --- | --- | --- |
| Calculate due counts and hourly review workload | `18940736b5bbac01a809286566cb1d5ae3e35d7e`, implemented August 11, 2026 at 15:49 EDT and integrated at 17:24 EDT | [PR 7](https://github.com/AnganSamadder/wanikani-mobile/pull/7) | Summary decoding, exact current-time boundaries and inclusive 24-hour forecast. Six native XCTest cases pass against this extracted tree. |

PR 7 contributes to TODAY-001, TODAY-003, TODAY-005, TODAY-006, TODAY-007 and the empty-data behavior underlying TODAY-013. Those requirement verdicts remain unchanged. The historical implementation also had UI verification; that result does not certify a newly extracted UI.

The fixed intake is `63aeb0432b56f3cdef9d7bb3591e39c833785724`. [PR 4](https://github.com/AnganSamadder/wanikani-mobile/pull/4) remains preserved during reconciliation. Its remaining source is being decomposed into behavior-sized changes, and its original blanket requirement links are historical intake records rather than final publication ownership. The [archive mappings](provenance/commits.json) preserve the complete original history.
