# Ready Reviews preview — synthetic account

The app is running on **WaniKani Owner Reviews Ready 20261012**, iPhone17/iOS26.0.1,
device67109B9F-D2FE-42FD-83E0-92AAE86306DD. That device is reserved for you;
development will not replace its app or use it for tests. Select that window in
Simulator. The current blank Speech radical question is ready for your first answer.

Double-click **Launch Reviews Preview.command** to reopen/resume. Do not launch
from the home-screen icon without fixture arguments. No real token is needed or
accepted: this strict build uses synthetic dependencies and deny-all transport.
The default namespace is owner-reviews-f2d302ec-20261012-01. To try another fresh
queue without deleting this session, pass another owner-reviews-f2d302ec- namespace
to the launcher from Terminal. Each namespace keeps its own session.

Three subjects: Speech radical言, Part kanji部, Room vocabulary部屋. Correct-only
session: five questions, five correct answers, three items. Try Speech, Part or
Department, bu/he for the kanji, Room or Chamber and heya for the vocabulary.
You can also test wrong-answer requeue, Details, Last Answers, Kana Chart, Wrap Up,
completion, leaving the app and relaunching. The agent only opened Reviews; it
entered no answer and submitted nothing in your namespace.

Pinned source f2d302ec17a2f23fd5196d0846c7049efe662e30, StrictFixtureAudit; debug
SHA256 bc76c5180baab542e25730050a080ce721dd910c0d573daf9bcf8e0ac7e9abfa.
This already-installed compatible product has exactly the same Reviews source,
Core and root view as the prior f8bb9409 preview. The newer changes are Subject
loading and Community readback admission, not Review grading or queue rules.
The prior f8bb build and reserved device4347 remain preserved. Device4347 and an
older spare did not provide usable startup; neither was erased/reset/reinstalled.

Known limits: synthetic SRS timing, silent fixture audio, list-based Last Answers,
incomplete VoiceOver/long-detail/landscape evidence. The Reading Done accessory can
cover Settings until dismissed. This is a Simulator prototype,
not a production-account release or full website-parity claim.
