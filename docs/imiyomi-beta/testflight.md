# TestFlight copy and review access

**Private draft · HOLD** until the [candidate, rights and contact checks](README.md) pass. Replace all HOLD lines in a private copy. Use only the plain text inside each block in the matching field. Use [Test Information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/) for the description and Feedback Email. Add What to Test to the selected build.

## Beta App Description

```text
Imiyomi is an unofficial, third-party WaniKani client. WaniKani study content comes from Tofugu LLC through the WaniKani API. Neither WaniKani nor Tofugu makes or supports Imiyomi.

Check what's due on Today, look up kanji and vocabulary, or read Community discussions. To see your progress, connect your own WaniKani account with an API token. Imiyomi stores the token in Keychain and uses it to request study data from WaniKani. A read-only token is enough to browse. Never enter your website password in Imiyomi.

Lessons and reviews require an internet connection. With the matching permissions, starting lessons and submitting reviews change your real study progress. Saving notes or synonyms changes them on your WaniKani account. You can test without making any of these changes.

Community is read-only in the app. Use the official forum to post. Imiyomi has no offline study and won't automatically resend saved answers when you reconnect.

TestFlight shares installation, session and crash information with developers. Written feedback is optional. Apple receives it too.

Privacy policy — https://imiyomi.leisurelycream10.chatgpt.site/privacy
Support — https://imiyomi.leisurelycream10.chatgpt.site/support
```

## What to Test

```text
1. Try a sample without an account. Study 山, answer mountain and やま (or yama), then reset or select Done. Choose Connect account. Can you tell which permissions you need before entering a token? Try browsing with read-only access. Was it clear when the first sync finished?
2. Check Today. If nothing is due, can you tell the queue is empty? Search for a kanji and open its details. Try larger text or change the theme in Settings → Appearance. Is anything hard to read or reach?
3. Only study online if you want to change your actual WaniKani progress. No real submission is needed. Reconnecting won't automatically resend answers. If a save is uncertain, use Check Status where offered. Don't repeat the action, replace your token, sign out or uninstall. If you see Saved Work, is it clear what reached WaniKani?

If you'd like to report something, open TestFlight → Imiyomi → Send Beta Feedback → Don't Include Screenshot. Include the build, device model, OS, last step, expected result and what happened. Skip passwords, tokens, account details, notes, logs and personal screenshots. Apple also receives TestFlight feedback. You can also choose Send Feedback in About Imiyomi to file a quick report on the support site. It counts issues without collecting your contact details.
```

## Private Apple review checklist

- [ ] **HOLD · Contact.** Enter a reachable review contact's name, email and international phone number only in [App Review information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information#app-review-information). Keep these separate from the tester-facing Feedback Email.
- [ ] **HOLD · Full access.** [WaniKani terms, sections B and G](https://www.wanikani.com/terms) restrict shared logins and API use. Never supply a personal login or token. Confirm explicit provider permission before arranging dedicated review access. If restrictions prevent a demo account, seek Apple's prior approval for a fully functional built-in demo under [guidelines 2.1 and 2.2](https://developer.apple.com/app-store/review/guidelines/). A tour or short sample alone does not establish full access. If neither route is ready, hold submission.
- [ ] Verify the chosen route from a clean launch on the processed build. Confirm usable seeded lessons and reviews, permitted edits, recovery, reset instructions and availability throughout review. Use only approved review data. Keep any authorized access details in Apple's private sign-in fields. If the fields cannot accommodate the route, resolve that with Apple before submission.
- [ ] **HOLD · Notes.** Replace both bracketed lines below with verified steps. Specify what uses a service, what is simulated and how to repeat the review safely. Disclose any remaining build-specific limitations. Check the sign-in requirement and review notes against the actual route.

## Review Notes

```text
Imiyomi is an unofficial WaniKani client. Normal use connects an existing account with an API token. Please use only the review environment described below.

[HOLD · Exact launch steps, approved access method and expected first screen.]

Open Today to see available lessons and reviews. Search for a kanji, open its details and check Settings → Appearance. Community supports reading only.

[HOLD · Steps to reach seeded study and editing, effects of each action, recovery and reset.]

In normal use, online lesson starts and review submissions affect progress. Saved notes and synonyms change account data. Each action requires its corresponding permission. A successful connection alone does not confirm write access. Lessons and reviews are online only. Reconnecting does not automatically replay saved answers. For an uncertain result, use Check Status when available and avoid resubmitting.
```

[Apple's tester guide](https://testflight.apple.com/) describes expiration and feedback privacy. Apple can associate submitted feedback with the tester’s Apple Account.
