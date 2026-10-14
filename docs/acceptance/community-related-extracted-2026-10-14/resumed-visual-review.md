# Independent resumed visual review — pre-repair

Reviewed October 14, 2026. This report preserves the independent review of new
native originals06–28 and website originals02–04 only. It does not repeat or
replace the01–05 review. Tested/captured app source is
`1e82d34ac051dcb19fb7604926ce1eb74e6081d2`, Debug SHA256
`a3bbd13fa51338ff556f0e9ad17ee1eb47fcf552705bdc430bdc8a00d227c5d9`;
the evidence checkpoint is `2d3ab632ecb012c015f388d170dcc5dac0b7fae2`.

One scoped shipping blocker was found: the Related disclosure label is below
the normal-text4.5:1 contrast target in both default appearances. Root subsequently
applied a foreground-only repair; **that repair is not accepted by this report**.
Fresh repaired pixels and their source/build attribution require a separate
addendum. No GUI, device, build, test or network activity was performed by this
reviewer. Only this report was written after the read-only review.

## Complete and partial viewports

All originals were inspected as rendered pixels, not inferred from filenames.
Numbers below identify the matching numbered originals in `simulator/`.

| Originals | Supported visible facts | Limits |
|---|---|---|
|06/09 expanded Light/Dark default|Complete overflow4, long5 and row6; metadata remains legible.|Other rows and disclosure are outside the viewport.|
|07/10 collapsed Light/Dark default|Complete overflow4/long5 and Show2More disclosure; End of discussion visible.|Disclosure contrast fails as measured below.|
|08 cold Light/default|Parent title,3server-ranked posts and explicit Top Replies summary are visible.|Actual trusted-root/cold restoration is root's interaction/boundary evidence, not a screenshot-only inference.|
|11/12 Dark/default child/Back|Child summary includes matching status/category/382Views/activity; parentTop3 appears after return.|Back steps and route association come from root's log; no scroll-offset restoration follows.|
|13/18 expanded Light/Dark Accessibility Medium|Complete long5; surrounding rows are partial.|Row4 title/initials and row6 activity are not fully framed.|
|14/19 collapsed Light/Dark Accessibility Medium|Complete long5 and full disclosure, without internal text truncation.|Surrounding row4 remains partial; sampled disclosure contrast differs by appearance.|
|15/20 child top, Accessibility Medium|Title, count, category, statuses and382Views visible.|Activity is partly outside the viewport; not complete child metadata evidence.|
|16/21 child revealed, Accessibility Medium|Complete child metadata, including activity wrapping onto two lines, plus Copy/Share controls.|Lower permission text is partial; AX-target reveal is not touch-scroll proof.|
|17/22 parent after Back, Accessibility Medium|Parent title and3server-ranked-post count visible.|Lower summary disclaimer is outside the viewport.|
|23 expanded landscape Dark/default|Complete row6 with horizontal replies/Views/category/activity metadata.|Rows5/7 are partial; not complete long5 or row7 evidence.|
|24 collapsed landscape Dark/default|Complete disclosure and End of discussion.|Row5 is partial.|
|25 portrait Dark/default|Complete **first** Related card: SL/+2, Pinned/Closed/Solved,1reply,382Views,category and activity.|Not long5 or footer evidence; following row2 is partial.|
|26–28 portrait Light/default and Light/Dark Accessibility Medium|First card through category, with initials/overflow and supplied status/count information.|Activity is below the viewport; these are not complete first-card screenshots.|

No additional clipping defect was visible in the complete cards above. Content
outside a viewport is not itself an internal truncation defect. CUA's omission of
visible Back/Done from AX does not establish spoken VoiceOver behavior.

## Fresh official comparison

- Website02 shows the public Welcome8 desktop Related table with Topic, Replies,
  Views and Activity columns. Four rows are framed; the fifth is not. It does not
  show participant portraits.
- Website03's filename is misleading: its visible URL is
  `https://community.wanikani.com/t/nsfw-mode/20198`, and its pixels show loading
  dots. Preserve it as unintended read-only navigation/loading evidence, **not**
  a Welcome-footer reference.
- Website04 shows the settled correct Welcome8 footer at Responsive400×800:
  five rows, one portrait each, reply counts3/164/22/6/23 and activity dates
  Oct2024/Nov2017/Jun2022/Mar2018/Jan2024. The third title wraps. Related Views
  are absent at this mobile width; the68.0k value above belongs to the parent.
  Latest-poster attribution comes from root's separate five AX observations,
  not the JPEG alone.

Native vertical cards, explicit status labels, initials/+N and supplied Views are
documented adaptations, not portrait or live-content equality. Mobile website
rows are substantially denser. These pixels do not add native category, reply,
activity or profile destinations. No live mutation was needed for this read slice.

## Sampled contrast and smallest repair

Method follows the historical reference retained in the separate canonical worktree,
`full-product-development-20261012/docs/acceptance/community-related-participants-2026-10-13/independent-final-appearance-review.md`
below `.worktrees/`; that historical packet is not part of this delivery. The full
measurement formula is repeated below so this report stands on its own.
and its already checked
[W3C contrast reference](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html).
No reference was fetched again. Normal text uses4.5:1; the Accessibility Medium
disclosure samples are evaluated as large text against3:1. This is not whole-screen
or WCAG certification.

All four measured originals are746×1660 JPEGs with an embedded ICC profile named
**Display**. Pillow converted pixels in memory to sRGB before measurement; no
image was saved or altered. Coordinates are zero-based original-file pixels,
x right/y down. Each sRGB channel c=value/255 is linearized as c/12.92 when
c<=0.04045, otherwise `((c+0.055)/1.055)^2.4`. Relative luminance is
`0.2126R+0.7152G+0.0722B`; contrast is `(lighter+0.05)/(darker+0.05)`.

| Original | Glyph/background coordinates | Converted sRGB glyph / background | Ratio | Result |
|---|---|---|---|---|
|07 Light/default|243,1334 /200,1310|47,128,215 /225,224,229|3.0820:1|Below4.5:1|
|10 Dark/default|226,1331 /200,1310|42,151,231 /53,52,59|3.9156:1|Below4.5:1|
|14 Light/AX Medium|188,1301 /110,1267|29,135,237 /225,224,229|2.7863:1|Below3:1 sampled|
|19 Dark/AX Medium|118,1292 /110,1267|46,142,237 /53,52,59|3.6397:1|Above3:1 sampled, below4.5:1|

Default-size samples use the strongest-contrast blue candidates in the left
“Show” region, avoiding the central cursor glow. These are approximate
compressed-image measurements, not uncompressed source-color values. Light/AX
Medium has JPEG variability near3:1; the default-size failures have clearer
margins. Original RGB values at those glyph coordinates are respectively
70,126,209;77,149,225;65,133,230;75,140,230.

Representative initials remain strong; the samples do not certify every avatar:

| Original / initials | Glyph / circle coordinates | Converted sRGB glyph / circle | Ratio |
|---|---|---|---|
|07 SO|127,668 /112,657|7,0,8 /255,208,239|15.3285:1|
|10 SO|109,669 /112,657|255,250,255 /79,30,69|12.6989:1|
|14 SL|121,801 /123,780|0,0,2 /254,209,239|15.5671:1|
|19 SL|122,800 /123,780|255,254,255 /77,31,69|13.0660:1|

Smallest recommended repair: apply existing adaptive `WKColor.textPrimary` only
to the Related disclosure Button near line8282 of
`apps/ios/WaniKani/FeaturesApp/Community/Views/CommunityHubView.swift`. Preserve
shared theme, avatar colors, button behavior, identifiers and layout. Root's
subsequent foreground-only change needs fresh four-appearance rendered checks;
old pixels cannot accept it. No literal-color test or broad suite was requested.

## Original pins

Paths below are relative to this packet. Hashes pin original bytes, not previews.
File mtimes are not exact interaction times. Native paths start
`simulator/COMMUNITY-044-`; website paths start `website/COMMUNITY-044-`.

| Original suffix | SHA256 | File mtime UTC |
|---|---|---|
|collapsed-long-light-default-07.jpeg|`9f5d5d8b6c4022ae4bf4a9db8454c097044383ecb2820812edc2bf6263b4a3b2`|2026-10-14T18:05:22.009350Z|
|collapsed-long-dark-default-10.jpeg|`f37459b979a72418756f34871d18e53b12ce88858bbca0a0fd7d5f46be8da9b1`|2026-10-14T18:12:38.921362Z|
|collapsed-long-light-axmedium-14.jpeg|`1f76ffcc3f3920c22c8dd4eb94fe845c24ba04ad4c7a9388a58d604728bf711d`|2026-10-14T18:15:15.194678Z|
|collapsed-long-dark-axmedium-19.jpeg|`23fa8333a4e34a058f799f861ea4bd1b8b48a7c372ee08c16c844733bc5f577c`|2026-10-14T18:18:57.984371Z|
|inverse-portrait-dark-default-25.jpeg|`609aab9af644cdb2f273c2f4607d2ed2cad5edf8acedf8d6a6e1ab5aee5f971f`|2026-10-14T18:38:09.825946Z|
|related-helium-desktop-postmanual-02.jpeg|`3fd39b8e4a04f15e7616c21a3cec527fb0be0d6b1250d0f3e66cbca1fbf76e3a`|2026-10-14T18:21:41.087734Z|
|related-helium-responsive400-postmanual-03.jpeg|`f7f9bdd0a3a809e7850d4cb360fbc71b4c9dd9218704a83506c3f8b58df2e8ae`|2026-10-14T18:25:11.377840Z|
|related-helium-responsive400-settled-postmanual-04.jpeg|`5feba047fda2044bdc7a66bdc2fff0218f536bafc26ce71debc27853dca58bca`|2026-10-14T18:29:49.224498Z|

Native25 is746×1660; website02–04 are2632×1532. Remaining originals retain their
packet metadata and root interaction records; this table pins the measured and
specifically corrected images without relabeling older evidence as current.

## Scope limits and Technical Analysis

- Problem: new captures close several viewport gaps but expose a disclosure
  contrast defect. At review time, manual/comparison/native-results prose still
  described01–05; root must add the new interaction chronology separately.
- Solution: retain original source attribution and complete/partial distinctions,
  repair only disclosure styling, then preserve a separately attributed fresh
  rendered review. A successful build cannot replace that check.
- Actual expand/collapse, child/Back and cold restoration steps belong to root's
  manual records. Screenshots alone do not prove interaction, focus restoration,
  same-offset restoration or persistence rather than fixture reseeding.
- Unknown/no-participant cards are not newly proven in every appearance. Valid
  historical unchanged-component evidence must retain its original source and
  capture date; it does not add new current manual-state counts.
- No whole COMMUNITY-033/044 verdict, touch-scroll pass, spoken VoiceOver pass,
  production authentication, live-account mutation, full device/orientation audit
  or whole-app accessibility acceptance follows. Physical VoiceOver remains a
  separate blocked-verification item; no owner device was touched.
- Parked destinations056–058 and Suggested054 remain outside this review, not
  excluded or accepted. Existing focused host/native results are unchanged and
  were not rerun. No push or commit was performed.

## Repaired-pixel addendum — originals30–33

Reviewed October 14, 2026, after the pre-repair report above. Only new originals
30–33 and the one-line repair diff were inspected in this addendum. Source is
`092be2d56d0181521cf1c511841dd628bfb78ed9`, with root-reported installed Debug
SHA256 `9d7333eb3f88b19182729564a34a13690a50960175cfb0d404aaa46a50f5a503`.
The commit adds only `.foregroundStyle(WKColor.textPrimary)` to the existing
bordered Related disclosure Button in `CommunityHubView.swift`; it does not change
the action, text, frame, hint, identifier, avatar renderer or shared theme.

The sampled disclosure contrast defect is **repaired in all four appearances**.
Every retained label reads “Show 2 More Related Topics” fully, on one line,
inside its rounded button with no visible clipping or truncation. Native30/31
also show complete overflow4 and long5 cards; native32/33 show complete long5
and a partial preceding row4. End of discussion is visible in all four. These
viewports do not newly prove first/unknown/no-participant cards or expanded-state
label framing.

Root reports actual ordinary parent9001 All→Top→expand7→collapse5 interaction in
each appearance, after the five admission guards and the named `activeMidLevel`
argument. Those steps, fixture admission and binary association belong to root's
manual log; this reviewer did not operate or inspect a running device. The
screenshots show the resulting collapsed state, not the entire interaction.
Capture29 belongs to the baseline fixture after the named-account argument was
omitted. It was not used or inspected for this four-mode synthetic-participant
acceptance and must not be substituted for30.

### ICC-aware repaired measurements

The unchanged formula above was applied to the new original JPEG bytes. Each is
746×1660 and embeds the **Display** ICC profile. Pillow converted to sRGB in memory
without saving or altering images. Glyph samples are repeated near-solid interior
colors in the left “Show” region, outside the cursor glow. Their counts refer to
the sampled glyph region, not the whole label: x198–264/y1324–1344 for default,
and x96–249/y1285–1320 for Accessibility Medium. Coordinates remain zero-based.

| Original / appearance | Glyph / background coordinates | Converted sRGB glyph / background | Glyph-color count | Ratio |
|---|---|---|---|---|
|30 Light/default|247,1330 /200,1310|0,0,4 /225,224,229|22|15.9672:1|
|31 Dark/default|203,1325 /200,1310|255,254,255 /53,52,59|41|12.2369:1|
|32 Light/Accessibility Medium|109,1287 /110,1267|0,0,2 /225,224,229|276|15.9812:1|
|33 Dark/Accessibility Medium|109,1287 /110,1267|255,255,255 /53,52,59|254|12.3115:1|

All samples exceed both4.5:1 normal-text and3:1 large-text thresholds by a wide
margin. Raw glyph RGB equals the converted values listed; the dark raw background
is53,52,58, converted to53,52,59. JPEG compression and antialiasing still make these
approximate rendered-image measurements, not certification of every pixel,
hardware display, control state or accessibility setting. Initials were visible
and unchanged by this diff; they were not numerically remeasured in this addendum.

Paths below start `simulator/COMMUNITY-044-disclosure-repaired-synthetic-`.

| Original suffix | SHA256 | File mtime UTC |
|---|---|---|
|light-default-30.jpeg|`77c89fbdfc660cf828214d588c3990e8904abf2e1ab904c8103e74a55bffb6a6`|2026-10-14T19:41:36.280271Z|
|dark-default-31.jpeg|`ec8188d0066ef91da93f3e164b1628369ca1b78a23b831c0e1aaf740c6bd54d9`|2026-10-14T19:42:57.042715Z|
|light-axmedium-32.jpeg|`17683eb7350421b21d3ec6c175436552948c65cca13ac0a91ae5ce39a41d6622`|2026-10-14T19:44:14.762343Z|
|dark-axmedium-33.jpeg|`20f88b6d8f24f1d00795f0f8487a01c506b31efb2fde3b4edf5e123ea166577d`|2026-10-14T19:45:38.921999Z|

### Addendum Technical Analysis and limits

- Problem: the inherited blue foreground failed the sampled default-size contrast
  target; a build alone could not establish that the repair worked.
- Solution: the one-line adaptive foreground now renders readable text in fresh
  guarded synthetic Light/Dark default and Accessibility Medium captures, with
  sampled ratios12.24–15.98:1. No new visible defect was found in these four
  viewports. The bounded disclosure-contrast blocker is closed.
- All earlier scope limits remain. No whole COMMUNITY-033/044 promotion,
  touch-scroll or spoken VoiceOver pass, live authentication/mutation acceptance,
  full device/orientation acceptance or parked-destination work follows. No GUI,
  device, build, test, network or commit activity was performed for this addendum;
  only this owned report was changed.

## Expanded-label addendum — originals34/35/37/38

Reviewed October 14, 2026. Only these four new originals were inspected; source
remains `092be2d56d0181521cf1c511841dd628bfb78ed9`, Debug SHA256
`9d7333eb3f88b19182729564a34a13690a50960175cfb0d404aaa46a50f5a503`.
Root reports PID7766 in the existing dark-axmedium03 namespace, with appearance
and text size changed live. The namespace label is **not** the current appearance:
34 is Dark/Accessibility Medium,35 Light/Accessibility Medium,37 Light/default,
38 Dark/default. Root's manual metadata must preserve those actual values.

All four show the complete “Show Fewer Related Topics” label on one line inside
the button, followed by End of discussion. No clipping or truncation is visible.
34/35 show complete row7: title, Closed, Solved,7replies,1,300Views,Japanese
Language and activity; preceding row6 is partial.37/38 show complete rows6 and7,
including row6's6replies/1,500Views/category/activity; preceding row5 is partial.
No participant initials are rendered on these supplied empty-participant rows.
These captures close the expanded-label framing gap, not full first/unknown-card
or four-mode coverage of every empty-participant row.

Root reached the footer by expanding to7 and activating the exposed noninteractive
End of discussion AX element. This is AX-target reveal, not evidence of successful
touch scrolling. Root records that36, despite its expanded-footer filename,
actually captured a reset to parentTop3 during live Dynamic Type reduction.36
was not inspected or used as a footer pass in this addendum.

The same ICC-aware method above gives the following approximate rendered
contrast. All four746×1660 JPEGs embed **Display**; pixels were converted to sRGB
in memory without alteration. Repeated interior glyph samples avoid the cursor
glow on End of discussion. Sample regions are x104–239/y1285–1320 for larger text,
and x204–264/y1324–1344 for default text.

| Original | Glyph / background coordinates | Converted sRGB glyph / background | Glyph-color count | Ratio |
|---|---|---|---|---|
|34 Dark/Accessibility Medium|117,1287 /160,1270|255,255,255 /53,52,59|308|12.3115:1|
|35 Light/Accessibility Medium|117,1287 /160,1270|0,0,2 /225,224,229|289|15.9812:1|
|37 Light/default|232,1331 /250,1310|0,0,4 /225,224,229|21|15.9672:1|
|38 Dark/default|210,1325 /250,1310|255,254,255 /53,52,59|32|12.2369:1|

All exceed both4.5:1 normal-text and3:1 large-text targets. Raw glyph values equal
the converted values; dark raw background53,52,58 converts to53,52,59. This remains
sampled JPEG evidence, not whole-screen certification.

Paths start `simulator/COMMUNITY-044-disclosure-expanded-repaired-`.

| Original suffix | SHA256 | File mtime UTC |
|---|---|---|
|dark-axmedium-34.jpeg|`9fb87459fee026c743a84366d58159efb1f354e70e21c062c8eb224b1af0a2d3`|2026-10-14T19:51:28.408927Z|
|light-axmedium-35.jpeg|`49f2e727a21651d45cf1170fbeae4a879284a7df4e98159fefc1187ca2e83431`|2026-10-14T19:52:08.880388Z|
|light-default-37.jpeg|`98efb3391a6de241b385f06c3836e99a5440c9ecbc37d00aca8fd7b3e7c7b8bd`|2026-10-14T19:53:01.001621Z|
|dark-default-38.jpeg|`2d3251dff8ab7287306e945391decb5f49aadfd939b027351f594eabcda05d1e`|2026-10-14T19:53:23.321884Z|

Technical Analysis: the prior collapsed screenshots could not prove the expanded
label's framing. These newly revealed expanded viewports establish readable,
unclipped Show Fewer text in four appearances with ample sampled contrast. No
new visible defect was found. Whole033/044, touch scrolling, physical VoiceOver,
first/unknown rows and all other earlier limits remain unchanged. No GUI, build,
test, network, source review or commit was performed; only this report was updated.
