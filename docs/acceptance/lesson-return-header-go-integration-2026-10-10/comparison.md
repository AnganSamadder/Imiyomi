# Read-only Helium / native Lesson comparison

Official source: https://knowledge.wanikani.com/getting-started/first-lessons/
Observation date: October10,2026, UTC22:26–22:28,22:36–22:38,22:45–22:47.
Computer Use inspected the rendered public guide in incognito Helium before the
manual journey and again after implementation/manual interactions. No account
prerequisite, sign-in, live lesson start/answer or owner-specific capture.

Durable reference files are **publisher illustrations saved from the rendered
guide using Helium Save Image As**, not new screenshots of a live account or the
complete browser page:

- `website/LESSON-004-official-ground-examples.png`: saved about22:37; Ground glyph,
  Name/Examples tabs, Kanji Examples cards. Related ID LESSON-035.
- `website/LESSON-016-official-radical-quiz-empty.png`: saved about22:46; radical
  glyph, Radical Name band, response field, submit arrow and reference controls.

The Computer Use API exposed inline page screenshots but no documented file-save
method. The illustrations preserve non-sensitive visual reference without
inventing a fresh page/account screenshot. No page screenshot is claimed as a
committed artifact. Raw named Downloads remain preserved. Guide images may be
historical publisher UI; current authenticated responsive behavior remains open.

## Sequential comparison with audited app b6a18bc2

Native evidence: [manual interaction log](manual-test-log.md), 33 portrait captures
00–32, same committed app/synthetic account. Original images were reviewed, not
automatically generated snapshots. The following scope does not close a route.

| IDs / area | Rendered official observation | Native result / deliberate adaptation / gap |
| --- | --- | --- |
| LESSON-001/002/034 | Today’s Lessons separates count, Start Lessons and Advanced; guide describes Select All then Start Lessons. | Today count/action and Advanced picker observed. Native grouped level/type selection and sheet preserve selection semantics; native “Batch, Please” differs from “Start Lessons.” Exact live picker layout not inspected. Same/different-subject Batch restores header; Cancel still crops it. |
| LESSON-004/009/035 | Blue radical glyph/name hero; Name/Examples hierarchy; mnemonic story/image, personal Name Notes and example kanji. | Blue native identity priority and Name section observed. New-user fixture uses English slugs and lacks these richer fields. This is a content gap, not a native-design adaptation or proof that general API-backed rendering is absent. Lower large-text study reachability unresolved. |
| LESSON-015/016/029 | Guide shows study followed by Radical Name quiz, response field and Enter/submit; saved illustration shows glyph and submission arrow. | Native explicit Start Lesson Quiz and software go tap grade the synthetic answer. Question label/input/action semantics match; native cards/tab navigation adapt hierarchy. Character unavailable is a fixture/content mismatch. Accessory Done/tab overlap and remaining rotation gates are not accepted. |
| LESSON-018/019/021/033 | Guide describes right/wrong indication after submission. A separate, unsaved next illustration was visually observed with entered “drop,” not a graded correct/incorrect state. The saved quiz image above is empty. | Actual local wrong/Return →automatic Meaning Details, dismissal →wrong feedback, Continue →blank requeue, actual go →Correct, Continue →completion. This is fixture interaction evidence. Exact live incorrect/reference auto-opening/graded presentation is not observed and is not claimed matched. |
| LESSON-023/025/026 | Guide explains completed lessons enter Reviews and offers Recent Lessons Extra Study or waiting; no live completion or relaunch screen inspected. | Native complete1/1 header/Return visible in all four appearance combinations; Return14/24/0 and Recent Lessons1; relaunch preserves counts/Construction2/5. Return is a documented native navigation adaptation, not a live completion comparison. Live timing/queue side effects not exercised. |

The guide has a blue Knowledge hero/navigation/search, a long white article,
section headings and embedded wide illustrations. It is not an interactive lesson
session. Desktop article observation does not establish iPhone responsive lesson
parity. We did not resize a logged-in page or start a live lesson to obtain it.

## Verdict

Bounded Return/header/go/feedback behavior has manual and visual evidence;
affected whole requirements remain **partial**. Light/default, dark/default and
Accessibility Medium checks apply only to the specific captured states. Semantic
AX inspection is not spoken VoiceOver. No exclusion or full-parity promotion.

## Technical Analysis

Problem: accepted UI changes lacked fresh interaction/reference evidence after a
locked-Mac attempt. Solution: reuse the admitted committed binary, manually
exercise the synthetic journey and revisit the rendered official guide in Helium.
Evidence distinguishes successful narrow transitions from known layout/content
gaps and intentionally unperformed live mutations.
