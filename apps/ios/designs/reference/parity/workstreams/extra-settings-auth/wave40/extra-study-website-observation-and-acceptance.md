# Wave 40 Extra Study observation and acceptance

## Observation record

- Inventory IDs: `EXTRA-001`–`EXTRA-018`, `EXTRA-021`
- Observed through: Helium via Computer Use
- Observed at: 2026-08-27 16:02 EDT
- Official URL: `https://knowledge.wanikani.com/widgets/extra-study/`
- Viewport: 594 × 820
- Account prerequisite: none; this is a public Knowledge article
- Safety boundary: read-only tab selection. No live Extra Study queue, lesson, review, resurrection, setting, Share destination, support conversation, or account surface was opened.
- Screenshot: `website/EXTRA-001-018-021__website__public-extra-study__helium__2026-08-27.jpeg`
- Screenshot SHA-256: `e1586ddf0556742d739f88645c2b19e2910289a6d9330d0fe793df4f5d802273`

## Rendered structure and behavior

The public article identifies three Extra Study modes and says they use the same quiz interface:

1. **Recent Lessons** contains items learned in Lessons that have not reached Guru. An item leaves when it reaches Guru and may overlap with Recent Mistakes.
2. **Recent Mistakes** contains items answered incorrectly within the last 24 hours. An item is removed early if it is subsequently answered correctly in Reviews during that window.
3. **Burned Items** contains items already advanced through all SRS stages. A separate resurrection action on the item page returns an item to Apprentice and removes it from the Burned Items queue.

The article makes these cross-mode contracts explicit:

- Extra Study is optional and mistakes do not count against Review progress.
- Progress is preserved when the session is closed partway through; reopening resumes remaining unfinished items.
- Completing every item in a mode rolls the queue over by re-randomizing it and making it available again.
- There is no manual progress reset.
- Recent Lessons and Burned Items show remaining-versus-total counts for the current cycle.
- Recent Mistakes shows the current number of qualifying mistakes in its 24-hour window.
- Live Lessons and Reviews can add or remove items while a cycle is in progress.
- Each mode can also be added as its own dashboard widget; Recent Mistakes additionally has Item List and Flashcard variants.

## Native acceptance criteria

1. The three mode labels, eligibility rules, and time/SRS boundaries must match the public definitions above.
2. Recent Lessons and Burned Items must track whole-subject cycle progress, while Recent Mistakes must remain a current eligibility count rather than a misleading fixed denominator.
3. Closing or interrupting a session must preserve unfinished work and restore it on relaunch without reading production persistence in fixture mode.
4. Completion must re-randomize the mode for its next cycle; no unsupported manual reset control may be invented.
5. Meaning and reading questions, correct/incorrect feedback, subject navigation, and completion must be genuine study interactions rather than list-only placeholders.
6. Extra Study must never update Review correctness, SRS stages, assignments, or the owner account. Fixture tests must prove zero SRS mutation and deny all external transport.
7. Burned-item resurrection remains a separate mutation boundary and must not be triggered by Extra Study itself. Live resurrection is prohibited during validation.
8. Loading, empty, offline, server-error, rate-limit, retry, interruption, relaunch, and rollover states must be deterministic fixtures.
9. Manual Simulator verification must exercise every mode and distinct state in Light/Default, Dark/Default, Accessibility Medium, and representative VoiceOver, including keyboard/focus where an answer field is present.
10. Final comparison must check terminology, mode ordering, eligibility disclosure, count semantics, resume behavior, and zero-impact messaging against this rendered source.

## Current limitation

The public article documents behavior without exposing an account queue, live empty/loading/error transient, accepted-answer edge case, pronunciation failure, or active quiz interaction. Those states require deterministic fixtures, focused contracts, and manual Simulator evidence. No live lesson, review, resurrection, or Extra Study mutation was performed.
