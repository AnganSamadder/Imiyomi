# Public Community authentication observation

October14,2026,07:12UTC. Computer Use in a new Helium Incognito window navigated
to `https://community.wanikani.com/login`. The rendered result redirects to
`https://www.wanikani.com/login` and displays a sign-in-required alert above
empty Email and Password inputs, an unchecked Keep me logged in control and
Login button. Sign up, password recovery, landing-page and confirmation-recovery
destinations appear below. No input, checkbox, login, recovery or account action
was performed. Visible example strings are official placeholders, not owner data.
The owner's existing unrelated browser window remained unchanged.

Original `COMMUNITY-009-010-login-required-helium-desktop-01.jpeg` is a2632x1532
whole-browser JPEG,263741bytes, file mtime2026-10-14T07:12:10Z,
SHA256a1ff7aa112ad63ebf84f1ebbdf9381659da7a4e5a83c105f8516d37ca6fb7b9a.
This is desktop rendering, not responsive400 proof. DevTools opened in its own
window and was closed; no console, DOM/source or network inspection substitutes
for this rendered observation.

Acceptance criteria for the bounded native prerequisite: stored credential
presence must not claim verified authority; fixture review must describe its
local-only nature before confirmation; cancellation must restore prior status;
revocation review must not claim server removal; local removal must remain
separate. Public discussion access remains available without authorization.
The official login flow does not prove native callback/key-scope setup or
revocation. Those capabilities remain incomplete, and live submission is
intentionally prohibited. The native setup-status design is an explicit truthful
adaptation, not an equivalent completed sign-in flow. Native fixture interaction
and post-fix comparison are now recorded in [manual-test-log.md](../manual-test-log.md).

After implementation, Computer Use refreshed the same owned public Incognito
login destination at08:44UTC. The rendered page still shows the sign-in-required
alert, empty Email/Password fields with official placeholders, unchecked Keep me
logged in and Login. No form action was performed. The post-fix original is
`COMMUNITY-009-010-login-required-helium-postfix-02.jpeg`,2632×1532 whole-browser
JPEG,264165bytes, UTC mtime2026-10-14T08:44:18Z,
SHA2562cdb17883d7213be640ec161650739b7b25b08b92579260e25f3d7a3591075fd.
This is still desktop rendering, not mobile/responsive proof. The comparison
confirms a remaining functional gap: native truthful setup status does not offer
the website's actual authentication. No equivalent sign-in verdict follows.

Inventory IDs COMMUNITY-009/010 remain partial. No exclusion or full-parity
acceptance is granted by this read-only page or the host two-method result.
