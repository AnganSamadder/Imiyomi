# Sample sign-in on iPhone

December 15, 2026 · iPhone 17e Simulator · iOS 27.2 · Build 5

Someone trying Imiyomi used to have to find **Try a sample** and open a second screen to reach the sample account. They can now use **Connect account** and enter the public code shown beside the API token field. The original path still works.

## Manual check

From the welcome screen, I tapped **Connect account** and entered `imiyomi-demo`. The button changed from **Continue** to **Open sample account**. I tapped it with the software keyboard showing. Today showed one lesson and one review. The sample guide showed both answers, 山 (mountain, yama) and 川 (river, kawa). I tapped **Done**, then **Exit**. The token field was empty and the button said **Continue** again.

## Sign-in and larger text

| Light appearance | Dark appearance at larger text |
| --- | --- |
| ![Sign-in screen with the public sample code](signin-light.png) | ![Open sample account appears after entering the code](signin-button.png) |

These captures come from the automated Simulator run. They use fictional data. The original pixels are preserved and the image metadata has been removed.

## Automated checks

The tested iOS source tree was `74bea6bcb5118df72141e692589953ccf34f3b4f`. The build used `CURRENT_PROJECT_VERSION=5` for both the app and its embedded framework. The project default remains 2. The tests used isolated fixtures and denied live transport.

| Check | Passed | What it covered |
| --- | ---: | --- |
| Authentication on the host | 67 | Draft handling, verification, cleanup, retries and cancellation |
| Sample access on iOS | 3 | Keyboard submission, the large-text button, relaunch and a connected account with pending work |
| Sample models on iOS | 11 | Isolated sample state, data and Community behavior |
| Onboarding on iOS | 8 | Welcome, guide, privacy, the original sample route and sign-in |
| Account changes on iOS | 6 | Replacement, cancellation, recovery and unfinished work |
| Sample journeys on iOS | 6 | A lesson, a review, search, preferences, local discussion and exit |

All 34 native tests passed with no skips or runtime warnings. No new network-policy violations were recorded. The sign-in checks included the native contrast and clipped-text audits.

The sample uses local fixtures. Live service access, physical hardware, VoiceOver and acceptance by Apple remain unverified.
