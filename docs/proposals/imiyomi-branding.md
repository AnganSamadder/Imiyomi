# Imiyomi

Imiyomi pairs *imi* (meaning) with *yomi* (reading). The working display name is **Imiyomi**. The marketing tagline is **Know the meaning. Remember the reading.** The proposed App Store subtitle is **Unofficial WaniKani client**.

| Surface | Native design |
| --- | --- |
| Home Screen and welcome | Use Imiyomi for the app label. “Your WaniKani reviews, one round at a time.” introduces the welcome screen. Connect account stays the first action and the learning guide stays optional. |
| Authentication and Help | Name the existing WaniKani account when asking for its token. Put the maker’s sentence in About Imiyomi. Give the unofficial-client disclosure its own paragraph and credit WaniKani for the study content. |
| Today | Warm paper (#F7F2E7) sets off the cards and deep ink teal (#0B3438) grounds the header. Use the existing counts, session actions, search and customization. Keep marketing copy off the daily task screen. Dark appearance uses a dark teal page with ivory (#FFF3DA) controls. |
| Review, lesson quiz and Extra Study | Apply amber (#DAA15B) to the Meaning label and pale indigo (#A5AEDB) to Reading. Ink text on each fill spells out the task, including Radical Name in a lesson. Keep the subject glyph, input, submit control, grading and sync messages in their existing positions. Compact and full Review headers use the same prompt. |
| Wrap Up | Keep the native clock action, remaining count and spoken label. The same labeled prompts continue throughout the final questions. A separate warning color would make an ordinary end-of-session choice look like a failure. |
| Appearance | Offer Imiyomi alongside the four existing presets. Seed the new palette before account setup only when the app’s persistent defaults domain is empty. An existing install with preferences but no saved color keeps its original fallback. An explicit Restore defaults selects Imiyomi with System appearance. |

**Icon concept for review.** One study tile, two marks. A short ink stroke and two reading strokes could sit on one paper tile, one above the other. The silhouette should read in monochrome before considering amber or indigo. The installed asset set still points to the existing book icon.

**Surface audit.** Both project generators use the app’s Info.plist. The display label can change independently of target, bundle, URL scheme, or storage identity. The active iOS source has no localized InfoPlist.strings or string catalog overriding the English label. Help shares the official WaniKani method guide, and Community shares its selected link. Their service and destination names remain accurate. Historical synthetic screenshots depict earlier builds.

**Visual acceptance still needed.** With an available fixture Simulator, capture welcome, Today, Meaning and Reading in full and compact layouts, active Wrap Up, and About. Check light, dark, increased contrast, larger text and spoken question labels. Exercise token entry and the online-only connection recovery with denied external transport.
