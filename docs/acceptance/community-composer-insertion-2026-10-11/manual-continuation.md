# COMMUNITY-041 manual continuation

These are Computer Use interactions, not XCUITest. The item remains **partial**. Every interaction used the isolated `communityLoaded` account on iPhone 17, iOS 26.0.1 (23A8464), portrait, Light/default text, Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`. Namespace `community041-20261011-composer-light-default-01` was preserved without reset. Each launched process was checked for fixture arguments, `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the exact namespace. No Create, Reply, Save, Discard, or live write was performed.

## Source 5e2226e43db8872072c42d9d76d01fc93984956d

Installed strict-host debug SHA-256 `bac383e55804d7392b52f8a7aee9ba66d455562afb1e9748429ae9d5a10cf33b`, PID 4713. Screens below are under `simulator/` and start `COMMUNITY-041-`.

| UTC 2026-10-11 | Navigation and controls | Observed result | Screenshot |
| --- | --- | --- | --- |
| 13:07:39 | Community → topic 1003 → Reply post 1; select Unicode middle range, Insert; Cmd-Z, Cmd-Shift-Z; show software keyboard | Exact selected Unicode is wrapped once; Undo removes only wrapper, Redo restores it. Native Done remains even when hardware input hides software keys. Keyboard disappearance alone is not proven focus loss. | `04-reply-redo-native-done-light-default.png` |
| 13:08:00 | Tap native Done | Keyboard and accessory dismiss; exact raw draft remains. | `05-reply-done-dismissed-light-default.png` |
| 13:12:43 | Cancel; reopen Reply post 1 | Exact unsaved tagged draft restored. Original post unchanged. | `06-reply-cancel-reopen-light-default.png` |
| 13:13:18 | Place cursor after `Before `; Insert; Done | Empty `[spoiler][/spoiler]` inserted at cursor before the existing tagged range; no other text replaced. | `07-reply-empty-pair-light-default.png` |
| 13:13:52 | Focus body; use Japanese Kana keyboard; enter marked `あ`; inspect and activate disabled Insert; commit using actual 確定 key | Insert is disabled during marked composition; activation does not insert tags. Actual commit enables insertion. | `08-reply-kana-marked-insertion-disabled-light-default.png` |
| 13:14:47 | Done/refocus; switch to English; Return, type `Second line`; select `After!あ` plus newline and second line; Insert; Done | Exact multiline selected range wrapped, including committed Kana. Existing empty pair and earlier Unicode wrapper remain. Cancel preserves draft. | `09-reply-multiline-insertion-light-default.png` |
| 13:18:23 | Hub → New Topic; type title; actual Next (failure12); remove only test newline; tap body; type two lines; select second line; Insert | Direct body editing and multiline wrapper work. Next failed on this source; see retained failure12. Title subsequently gains `!` only when explicitly focused. Cancel saves draft locally. | `13-new-topic-multiline-wrap-light-default.png` |

AX activation can scroll the outer editor above the viewport. Scrolling/touch-target acceptance is not inferred from these successful text operations. The local keyboard tips Continue dismissed only a Simulator keyboard notice. AX-selected text before actual field focus may not publish a native selection event; the editor's authoritative guard rejected it. Genuine typing followed by selection succeeded. This is an input-method limitation, not justification to remove the guard.

## Source bea05c47789ef4a3e56e0adbc65c3d34f6060d93

Installed strict-host debug SHA-256 `65c90c2872d6e980f25d8b43144acfa3ac4f724766f161af432ed3fc7106c1fd`, PID 12332. Full native focus05 run: 14 distinct tests passed, zero failures/skips, 13:25:03.765–13:26:22.246 UTC. Raw complete output and result JSON are in `automated/native-focus05-*`. This does not prove UIKit interaction.

| UTC 2026-10-11 | Navigation and controls | Expected / observed | Screenshot |
| --- | --- | --- | --- |
| 13:28:05 | Relaunch same namespace → New Topic; verify restored exact title/body; focus title; actual software Next; type `?` without refocus | Expected body caret/accessory and `?` in body only. **FAIL:** no title newline now, but keyboard dismisses and neither field receives `?`. | `14-title-next-dismisses-without-body-focus-light-default.png` |
| 13:29:21 | Cancel → topic 1003 → Edit Topic | **PASS:** editor opens directly from current leaf. Correct original title and unsaved draft shown. | `15-edit-topic-direct-presentation-light-default.png` |
| 13:29–13:30 | Focus title, append `!`; native title Done | Draft alone changes; original remains `Fixture latest topic 3`. Done dismisses input. Save is not used. | `16-edit-topic-done-preserves-unsaved-draft-light-default.png` |
| 13:30:17 | Cancel; reopen Edit Topic | **PASS:** exact `Fixture latest topic 3!` draft restored. | `17-edit-topic-cancel-reopen-light-default.png` |
| 13:31–13:35 | Cancel → Edit post 1; AX select `fixture` before field tap; Insert | Editor opens directly. Guard correctly refuses unreported native selection; raw original and draft unchanged. Do not credit successful insertion. | `18-edit-post-ax-selection-before-focus-rejected-light-default.png` |
| 13:35 | Tap actual body, Right, type `!`; select `fixture!`; Insert | **PASS:** `Deterministic [spoiler]fixture![/spoiler] post.` exact draft, original unchanged, inner text selected. | `19-edit-post-focused-selection-wrapped-light-default.png` |
| 13:35–13:36 | Cmd-Z, Cmd-Shift-Z; native Done; Cancel; reopen Edit post 1 | **PASS:** Undo/Redo remove/restore wrapper alone; Done dismisses accessory; Cancel/reopen restores exact raw tagged draft. No Save. | `20-edit-post-cancel-reopen-exact-light-default.png` |

## Remaining gates

New Topic Next remains a demonstrated blocker, not accepted from passing tests. A creation-only two-removal trial will stop competing explicit SwiftUI focus-clear requests and let UIKit attempt transfer. It is a hypothesis, not a confirmed callback trace. The falsifier is actual body caret/native accessory and actual `?` reaching the body without refocus, title unchanged. If it fails, retain evidence and stop this trial rather than add timers, repeated writes, or latches.

Still required: final four appearance/text combinations, locked/corrupt/pending denial, nested/repeated-topic ownership, orientation, committed-candidate relaunch, final visual/semantic comparison, and representative spoken VoiceOver. Prior Simulator Settings lacked a VoiceOver entry; this is a specific blocked check, not an exclusion. Official authenticated composer, mobile behavior, full formatting/details composition, and live transient states remain unobserved. See `website-observation.md` for read-only Helium observation at 13:25–13:26 UTC. Live mutation remains intentionally prohibited.
