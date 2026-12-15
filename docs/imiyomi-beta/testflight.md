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

Use the following instructions only with a build that displays the sample code on the sign-in screen. For Build 4, keep the existing **Try a sample → Explore sample account** route.

```text
Try the new sample shortcut if you’re signed out. From welcome, tap Connect account. Enter imiyomi-demo in the API token field, then tap Open sample account. If you’re already signed in, stay signed in and skip this step.

• In the sample, review 山 with mountain and yama (やま). Study 川 with river and kawa (かわ). Did the counts on Today change? Exit and try the sample again. It should start fresh.
• Check the sign-in screen with larger text and dark mode. Could you read the sample instructions and reach the button above the keyboard?
• On an existing account, check that your settings and Saved Work remain available after updating.

Connected study uses your real WaniKani account. With write permission, starting lessons, submitting reviews or editing notes changes it. No real submission is needed. If a save is uncertain, use Check Status when available. Don’t resubmit, sign out or uninstall.

Use Send Beta Feedback in TestFlight. Include the steps you took, what you expected and what happened. Leave out tokens, account details and private screenshots.
```

## Private Apple review checklist

- [ ] **HOLD · Contact.** Verify the four private reviewer contact fields under [Test Information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/). Keep these separate from the tester-facing Feedback Email.
- [ ] **HOLD · Access.** [Apple’s guidelines 2.1 and 2.2](https://developer.apple.com/app-store/review/guidelines/#app-completeness) require full access. When legal or security obligations prevent providing a demo account, relying on a built-in demo requires prior Apple approval. The local sample does not establish that approval. The [WaniKani account terms](https://www.wanikani.com/terms#b-account-terms) limit a login to one person. No shared learner login, personal token, fake credentials or hidden reviewer path.
- [ ] Verify each step below from a clean launch on the processed build. Confirm that the reviewer can reach the tools Apple needs. Verify simulated effects and repeatability. Hold external review if a live demo is required and no authorized review account exists.
- [ ] Treat the sample code as a public shortcut. Keep it out of Apple’s username and password fields. Use the steps below only when the tested build includes the shortcut.
- [ ] **HOLD · Notes.** Confirm the access method before setting sign-in fields. Describe unresolved limitations. Never mark the entire app as credential-free based on the sample. Keep private contact details in [TestFlight test information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/). No submission, invitation or outreach is part of this checklist.

## Review Notes

```text
Imiyomi is an unofficial WaniKani client for iPhone. I fund it myself. The beta has no charges or ads. Learners can connect their own WaniKani accounts. Their WaniKani subscription determines what they can access.

Sample access in version 1.0 (5)

1. From the welcome screen choose Connect account. In the API token field enter imiyomi-demo and tap Open sample account or press Go. No email or password is required for this sample. The public code opens a built-in fictional account on the device. It is displayed to everyone and never sent to WaniKani. You can also choose Try a sample, then Explore sample account.
2. Today has one review and one lesson. Tap Sample account at the top for hints. In Reviews, answer 山 with mountain for Meaning and yama (やま) for Reading. Choose Continue sample after submitting your answer. Return to Today to see the updated count.
3. Open Today’s Lessons. Study 川 and start the quiz. Use river for Meaning and kawa (かわ) for Reading. Choose Continue after each answer.
4. Search for mountain, inspect progress and change the theme in Settings → Appearance. The sample Community discussion uses fictional posts.
5. Tap Exit. Sample changes are discarded. Enter the public code again to start over.

The sample uses the app’s study and grading screens with in-memory data. It does not exercise account authentication, live sync, server writes, audio, external links or device reminders. Connected use requires an individual WaniKani API token. A read-only token permits browsing. Authorized lesson, review and note submissions affect the learner’s WaniKani account. The public code cannot replace a connected account. Lessons and reviews are online only. Reconnecting does not automatically replay saved answers. For an uncertain result, use Check Status when available and avoid resubmitting.

Outside the sample, Community asks for confirmation before opening https://community.wanikani.com/ in the default browser. No token is included in the link.
```

[Apple's tester guide](https://testflight.apple.com/) describes expiration and feedback privacy. Apple can associate submitted feedback with the tester’s Apple Account.
