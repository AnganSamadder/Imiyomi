# TestFlight copy and review access

**Private draft · HOLD** until the [candidate, rights and contact checks](README.md) pass. Replace all HOLD lines in a private copy. Use only the plain text inside each block in the matching field. Use [Test Information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/) for the description and Feedback Email. Add What to Test to the selected build.

## Beta App Description

```text
Imiyomi is an unofficial, third-party WaniKani client. WaniKani study content comes from Tofugu LLC through the WaniKani API. Neither WaniKani nor Tofugu makes or supports Imiyomi.

Choose Try a sample → Explore sample account to try a lesson, a review and search with fictional data. Exit resets the sample. You don't need a token for this.

Check what's due on Today and look up kanji and vocabulary. To see your progress, connect your own WaniKani account with an API token. Imiyomi stores the token in Keychain and uses it to request study data from WaniKani. A read-only token is enough to browse. Never enter your website password in Imiyomi.

Studying on a connected account requires an internet connection. With the matching permissions, starting lessons and submitting reviews change your real study progress. Saving notes or synonyms changes them on your WaniKani account. You can test without making any of these changes.

With a connected account, Community opens the official forum in your browser after you confirm. The discussion in the sample is fictional and stays in the app. Imiyomi won’t automatically resend saved answers when you reconnect.

TestFlight shares installation, session and crash information with developers. Written feedback is optional. Apple receives it too.

Privacy policy — https://imiyomi.angan.dev/privacy
Support — https://imiyomi.angan.dev/support
```

## What to Test

```text
1. From welcome or sign-in, tap Try a sample → Explore sample account. In Reviews, answer 山 with mountain and やま (yama). In Lessons, study 川 and answer river and かわ (kawa). Did the counts change on Today? Tap Sample account for hints. Exit and reopen to start over.
2. Try search and larger text. Change the theme in Settings → Appearance. If you choose to connect your own account, are the token permissions and first sync clear? A read-only token is enough to browse. If you're already signed in, stay signed in and skip the sample. Try opening Community from Today or Settings and cancel at the browser prompt.
3. Only study online if you want to change your actual WaniKani progress. No real submission is needed. Reconnecting won't automatically resend answers. If a save is uncertain, use Check Status where offered. Don't repeat the action, replace your token, sign out or uninstall. If you see Saved Work, is it clear what reached WaniKani?

If you'd like to report something, open TestFlight → Imiyomi → Send Beta Feedback → Don't Include Screenshot. Include the build, device model, OS, last step, expected result and what happened. Skip passwords, tokens, account details, notes, logs and personal screenshots. Apple also receives TestFlight feedback. You can also choose Send Feedback in About Imiyomi to file a quick report on the support site. It counts issues without collecting your contact details.
```

## Private Apple review checklist

- [ ] **HOLD · Contact.** Enter a reachable review contact's name, email and international phone number only in [App Review information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information#app-review-information). Keep these separate from the tester-facing Feedback Email.
- [ ] **HOLD · Access.** [Apple’s guidelines 2.1 and 2.2](https://developer.apple.com/app-store/review/guidelines/#app-completeness) require full access. When legal or security obligations prevent providing a demo account, relying on a built-in demo requires prior Apple approval. The local sample does not establish that approval. The [WaniKani account terms](https://www.wanikani.com/terms#b-account-terms) limit a login to one person. No shared learner login, personal token, fake credentials or hidden reviewer path.
- [ ] Verify each step below from a clean launch on the processed build. Confirm that the reviewer can reach the tools Apple needs. Verify simulated effects and repeatability. Hold external review if a live demo is required and no authorized review account exists.
- [ ] **HOLD · Notes.** Confirm the access method before setting sign-in fields. Describe unresolved limitations. Never mark the entire app as credential-free based on the sample. Keep private contact details in [TestFlight test information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/). No submission, invitation or outreach is part of this checklist.

## Review Notes

```text
Imiyomi is an unofficial WaniKani client. Normal account access uses a personal WaniKani API token. The built-in sample uses fictional data and is available to every user. It needs no registration, token or purchase.

On the welcome or sign-in screen, tap Try a sample, then scroll to Explore sample account. Today opens with one review and one lesson. Tap Sample account at the top for the answers.

1. Open Reviews. For 山, enter mountain for Meaning and yama (やま) for Reading. Submit each answer and choose Continue sample. To try a correction, enter an incorrect meaning first and use Undo.
2. Open Lessons. Read the sections for 川, start the quiz and enter river and kawa (かわ). Choose Continue after each answer. Return to Today to see the updated counts.
3. On Today, open Search and enter mountain. Open 山, try a note and return to the result. Check Progress and try a theme in Settings → Appearance. Settings → Community opens a fictional read-only discussion.
4. Tap Exit to discard this visit. Tap Explore sample account again to start over. Done returns to the welcome or sign-in screen.

These examples run locally. Account authentication, server sync, remote writes, audio playback, website handoffs and device reminders are outside the sample. The sample does not use a live learner account.

Outside the sample, Community asks for confirmation before opening https://community.wanikani.com/ in the default browser. No token is included in the link.

In normal use, online lesson starts and review submissions affect progress. Saved notes and synonyms change account data. Each action requires its corresponding permission. A successful connection alone does not confirm write access. Lessons and reviews are online only. Reconnecting does not automatically replay saved answers. For an uncertain result, use Check Status when available and avoid resubmitting.
```

[Apple's tester guide](https://testflight.apple.com/) describes expiration and feedback privacy. Apple can associate submitted feedback with the tester’s Apple Account.
