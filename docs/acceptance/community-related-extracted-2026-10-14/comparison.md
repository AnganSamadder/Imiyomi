# Related comparison, partial

The current public desktop Helium reference and five manually exercised native
originals support the comparisons below. This is not the final post-acceptance
comparison. COMMUNITY-033/044 remain partial, with no exclusions approved.

| Feature | Official rendered evidence | Native evidence | Verdict for this comparison |
|---|---|---|---|
| Related grouping and hierarchy | Public Welcome8 table has Topic, Replies, Views and Activity columns, title/status/category grouping. | Native03 shows Related heading and the upper first card. Native04 shows the child summary with replies, category, status,382Views and activity. | Vertical cards are a native adaptation. Complete Related-row information density remains visually unverified. |
| Status emphasis | Closed and solved icons are visible in the desktop original. | Native03 shows Pinned and Closed; native04 explicitly shows Pinned/Closed/Solved. | Visible label/icon semantics match this bounded comparison. Full contrast and appearance acceptance remains pending. |
| Participant identity/roles | Current desktop guest rendering does not display portraits or roles. Earlier responsive evidence is separately preserved. | Native03 shows SL/+2. AX separately announces SYNTHETIC-latest, latest poster and2more. Contract tests cover supplied roles/order. | Initials/count are a documented compact adaptation, not portrait equality. The pixels alone do not prove complete identity/role preservation. |
| Related navigation | AX identifies distinct title, reply-post and activity-post destinations. No official destination was activated in this observation. | Native04 follows first Related topic9101; native05 returns to parent with Top3 retained. | Native child/Back behavior was manually exercised. Official destination behavior and scroll-offset restoration are not claimed. |
| Unknown/zero/overflow/long content | Not all synthetic edge states are visible in the public guest account. | Native contracts/root reads cover zero/unknown counts and supplied participant profiles. Complete native edge-row captures remain pending. | Automated support only. Not a manual visual pass. |
| Disclosure and touch scrolling | Desktop reference lists five rows. Sorting behavior was not exercised. | Show2More is in native AX but not manually exercised; drag/wheel attempts were inert. | Partial. Human scroll assistance is pending before remaining disclosure/row checks. |

References are [official desktop01](website/COMMUNITY-044-related-helium-desktop-current-01.jpeg),
[native03](simulator/COMMUNITY-044-heading-partial-light-default-03.jpeg),
[native04](simulator/COMMUNITY-033-related-first-child-light-default-04.jpeg) and
[native05](simulator/COMMUNITY-033-parent-back-top-light-default-05.jpeg).
[Capture metadata](simulator/capture-metadata.json) pins source, timestamps,
fixture, dimensions, size and SHA256. The [manual log](manual-test-log.md)
records actual controls and results.

## Independent review

The scoped independent reviewer inspected all five native originals, the current
official desktop original, acceptance plan and actual native result summaries.
No new visible layout defect was found. The reviewer identified two evidence
errors: screenshot04 contains navigation chrome, and410ee422 must be labeled as
integration history rather than the current tested source1e82d34a. Root corrected
the descriptions without altering originals, timestamps, tests or product code.
The review did not operate GUI, devices, builds or network.

The reviewer explicitly did not accept full requirements, spoken VoiceOver,
touch scrolling, production-account behavior or complete appearances. Native
cards/initials/counts/explicit statuses were reasonable documented adaptations,
but the partial card viewport could not prove all metadata was preserved.

## Remaining acceptance checks

- Human scroll handoff, then complete first/unknown/overflow/long cards and
  disclosure controls on the current admitted build.
- Cold relaunch and actual restoration behavior, without confusing fixture
  reseeding with persistence.
- Dark/default, Accessibility Medium and representative spoken VoiceOver where
  safely available. CUA AX omission of visible Back/Done remains a specific limit.
- Fresh read-only responsive/post-native Helium comparison and final scoped review
  of the completed packet. Whole sorting/destination/participant requirements
  remain separately incomplete where this bounded slice does not implement them.

## Technical Analysis

- Problem: contracts and partial screenshots cannot establish full native
  interaction, information preservation or accessibility acceptance.
- Solution: separate their evidence, retain the missing checks explicitly, and
  finish the current manual sequence before publishing the Related feature.
