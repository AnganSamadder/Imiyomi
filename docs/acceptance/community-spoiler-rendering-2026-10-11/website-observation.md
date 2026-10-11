# COMMUNITY-040 rendered official reader observation

Date: 2026-10-11, approximately11:09–11:12UTC. Method: Computer Use, native
Helium incognito, official public community topic76043. No account session was
required or used. URL:
https://community.wanikani.com/t/%E5%90%8D%E6%8E%A2%E5%81%B5%E3%82%B3%E3%83%8A%E3%83%B3-imc-week-1/76043

The post includes spoiler courtesy guidance, an initially closed Instructions
disclosure, a nested Example details disclosure and an actual blurred example.
The wide desktop page groups the topic title/category, author/post content,
right-side post timeline, sticky Community header and signed-out Log In control.
No claim is made for mobile responsive layout, authenticated editor or transient
states from this observation.

Actual actions and observed results:

1. Opened the Instructions disclosure. It expanded inline with a downward
   triangle, pale neutral background and nested closed Example row. Guidance
   describes editor formatting options; no editor was opened.
2. The blurred example was visually concealed. AX exposed a Show hidden content
   button, not the concealed example text. Clicked that observed button: pixels
   showed the example text and AX changed to a container with a text child.
3. Clicked the revealed noninteractive example container: pixels reblurred and
   AX returned to Show hidden content; its prior text child disappeared.
4. Opened the nested Example disclosure independently. Its triangle changed
   downward and its body appeared while the neighboring spoiler stayed blurred.

No poll/vote/reply/like/bookmark/login/edit or submission was performed. These
reader-only actions alter local disclosure state, not owner account data.

Screenshots were displayed through Computer Use. Durable browser screenshot
export is not exposed by the documented Helium native control API, so no website
image file is committed; no alternate shell/browser capture was used. This
dated structural and interaction record is the permitted durable substitute.
Public post body is not copied into fixtures. Native content remains synthetic.

Post-implementation recomparison at approximately11:28UTC repeated the same
example's reveal and conceal through fresh AX controls. The nested Example
remained expanded independently. See comparison.md and manual-test-log.md for
the sequential native comparison on committed d7a6cb3a.

The native adaptation uses explicit Reveal/Hide buttons and removes hidden
descendant views rather than rendering blurred text. It must preserve independent
concealment, surrounding order, safe links and separately closed details; source
inspection and parser tests alone do not prove those Simulator interactions.
