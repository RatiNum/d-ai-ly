TITLE: Final Report — Fall Semester 2026
SUBTITLE: D-AI-LY  ·  AIML Applied Project 2  ·  November 9, 2026

WIDTHS: 1800,8180
| Item | Details |
| Project | D-AI-LY — An intent-aware AI daily assistant: enter things however is easiest, and it organizes them in one go |
| Topic | Sentences, voice, photos, and shared text go through LLM function calling to infer the user's intent and are recorded as events, expenses, tasks, alarms, and goals. Repeated records are finished with a tap through learned tiles, quick entry, home-screen widget buttons, and payment notifications |
| Field | Applied AI (LLM function calling, intent recognition) · Mobile HCI |
| Course | AIML Applied Project 2 · Final report |
| Period | Fall semester weeks 1–9 (Sep 1 – Nov 8, 2026). Exhibition (Nov 26–27) and usability results will be added afterwards |
| Author | Team 10 · Yoonsoo Lee (C235303), solo full-stack |

# 1. Summary

D-AI-LY is a mobile AI daily assistant that keeps schedules, a household ledger, tasks, and goals in one app. The user enters things in whatever way is easiest, and the app infers the intent and organizes them into several records at once. Inputs that need interpretation, such as sentences, voice, photos, and shared text, go through LLM function calling. Even when one sentence mixes an event and an expense, the app splits it into separate functions and runs them on the device. Repeated records are finished with a single tap through tiles and quick entry that the device learns from the user's own history.

This semester, every item planned for weeks 1–9 in section 7 of the proposal is done: the three-layer handling of ambiguous times, four LLM-native features (photo to events, one-line diary, context-aware goal breakdown, weekly review), a comparison experiment against other apps, eight calendar and ledger views, the desktop build, on-device measurement, and server restructuring. Beyond the plan, to meet the proposal's goal of one or two taps per record, we added tap-only input methods and 13 features that adapt as the user keeps using the app. What remains is the code freeze on November 13, the exhibition and usability evaluation on November 26–27, and the final presentation.

WIDTHS: 3600,3000,3380
| Metric | Result | Target |
| Function-selection accuracy (130 cases) | 130/130 (100%) | 95% or higher |
| 50-sentence comparison, D-AI-LY online and offline | 50/50 each, 0 hallucinations | — |
| Same model with app rules removed (control) | 44/50, 2 hallucinations | App adds 6 sentences |
| Online response time (130 cases) | mean 832 ms, p95 1,109 ms | within 1.5 s |
| LLM-native features | all 4 implemented | 4 |
| On-device challenge set (52 sentences) | model alone 57.7%, app offline path 73.1%, no-call on out-of-scope 100% | function name 80%, no-call 100% |
| Taps per record | frequent expense 1, new expense 4, events 2–5 | one or two taps |
| Automated tests | 1,725 app and 288 backend tests passing | — |

# 2. Motivation and Goals

The biggest enemy of a record-keeping app is friction. Once logging stops, the coaching built on top of it stops too. Existing approaches have three problems.

- A long sentence every time: AI apps understand sentences, but the same record has to be typed in full every time. Sending just "내일 오후 2시 회의" (meeting tomorrow at 2 pm) takes about 25 taps on a phone keyboard.
- Chatbots that cannot reach the device: general AI chatbots understand the sentence but cannot operate the calendar, alarms, or widgets, and they keep the records on a server.
- Invented times: AI scheduling fills in 18:00 or 19:00 even when the user only said "evening", as in "이번주 금욜 저녁 회식 있음" (team dinner this Friday evening). In our 50-sentence comparison this happened three times with Google Calendar (Gemini) and twice with the same model used alone.

We therefore set three goals. First, the LLM only structures a sentence into predefined functions, while date and amount arithmetic and saving are done by deterministic rules in the app. Second, inputs that need interpretation are understood by intent, and repeated records finish with a tap, so the user chooses how to enter. Third, personal records and learned results stay on the device, and the server only processes requests.

# 3. System Architecture

![w=620 h=442](mmd/archW7.png)

> Four layers. The native layer (photo text recognition, notifications, speech recognition, app-icon shortcuts, device calendar, and on Android the home-screen widget buttons, share target, and payment-notification reading) hands input to the app layer. The app layer runs sentences through the executor (FunctionDispatcher) against 10 functions and corrects dates, amounts, and AM/PM with deterministic rules. Tap-based records skip the executor and are written straight to storage (13 SQLite tables). The server is a single gateway (call_llm) that masks personal data before calling the LLM, and the Gemini key lives only on the server.

When there is no network or the server cannot be reached, an on-device model (FunctionGemma 270M fine-tuned for Korean, quantized to q8, 284 MB) calls the same functions, and a rule-based parser takes over when the model cannot. The server is FastAPI on Railway, with plan gates, usage metering, a bring-your-own-key path, and fallback from Flash-Lite to Flash when the model is overloaded.

The product is an Android and iOS app. The macOS build is a demo and development tool, with a demo layout that shows the Home, Goals, Calendar, and Ledger screens side by side in one window. For Windows we implemented substitutes for the mobile-only features (OCR, toast notifications, Windows Hello, screen-capture protection) and built it on real hardware, then stopped supporting it while keeping the code, to spend the remaining time on the exhibition and wrap-up. Feature availability is decided in one place (PlatformCaps), so service code never checks the platform directly.

# 4. Key Features

## 4.1 Intent-aware input

One input box calls 10 functions, such as adding an event, recording an expense or income, adding or completing a task, setting an alarm, creating a goal, and logging mood. The model can only choose among these functions or ask back. If it tries to create an expense from a sentence with no amount, or to complete a task with no target, the app blocks it once more. "내일 오후 3시 치과 예약하고 점심값 9천원 썼어" (dentist tomorrow at 3 pm, and I spent 9,000 won on lunch) is split into an event function and an expense function and saved to the calendar and the ledger together; both records are reported in one line with an undo button. Relative times such as "in 30 minutes" are recomputed by the app from the device clock.

Voice (only the recognized text is used; no audio is kept), photos, text shared from other apps, and replies typed directly into notifications all enter through the same intent path. When something is unclear the app asks back, and small talk saves nothing.

## 4.2 Three layers for ambiguous times

This design reduces wrong times without asking back every time a user says something like "8시 약속" (appointment at 8) with no AM/PM cue.

- Deterministic rules: 1–6 o'clock is PM, 12 is noon, and 7–11 is decided by word cues (appointments, dinners, movies lean PM; commuting, classes, waking up lean AM). Without a cue, events default to PM and alarms to AM, marked as estimated.
- Selective asking: the server asks back only for alarms and same-day events, where a wrong time is costly.
- Non-blocking correction and learning: right after saving, a one-tap button in the result bar flips AM/PM, and the app learns a per-hour majority from past corrections for the next default.

Explicit times are never touched. On the AM/PM-ambiguous sentences of the 50-sentence comparison, D-AI-LY scored 8/8 and the same-model control 5/8.

## 4.3 Photo to events

Extracting only the text from a timetable loses the weekday (column) and time (row), so timetables are not sent to the server; the device reads the grid from the coordinates of the OCR text boxes. Weekday headers give the columns, the time scale on the left converts vertical position to time, and the end time is read where a cell's color ends. On a real timetable capture, all seven classes were matched by weekday, start, and end, and an online class with no time is reported instead of saved. Posters and notices, which are not grids, send only the recognized text to the server and get several events back. In both paths the image never leaves the device, and only what the user selects in the preview is saved. Receipts are handled the same way for merchant, total, and category.

## 4.4 One-line diary

From one sentence such as "점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다" (4,000 won for gimbap at lunch, went to the gym in the evening, preparing for tomorrow's 9 o'clock meeting is a bit hard), the app extracts the expense, the completed task, the upcoming event, and today's mood together. Diary mode opens only five functions and never asks back; it skips what it does not know. The sentence is split into fragments, each seeing only its own date, so "tomorrow" no longer pushes the lunch expense to the next day. When the server is unreachable, a rule-based parser and a mood lexicon produce a result of the same shape. The diary text is not stored on the server.

## 4.5 Goal coaching

A goal sentence is broken into weekly tasks, and nothing is saved until the user confirms. The device computes life patterns from its events and tasks: busy weekdays, preferred weekdays on which tasks are usually finished, and crowded dates. Only weekday numbers, ratios, and dates go to the server, never event titles or task text. Tasks avoid busy weekdays and move toward preferred ones, and they are split smaller when the completion rate is low. The confirmation screen shows in one line which weekdays were avoided and where tasks were actually placed. Overdue goals trigger nudges and can be replanned by compressing, extending, or redistributing. A long press on a goal abandons or deletes it, and undo restores a deleted goal together with its tasks.

## 4.6 Weekly review

The device aggregates the week: total spending and change from last week, top categories, task completion rate, number of events and the busiest weekday, average mood and the lowest weekday. Only these numbers go to the server, which writes one paragraph interpreting the relationships between them and one suggestion for next week. Every number in the server's text is checked against the aggregates; if any number could not come from them, the text is discarded and a default sentence generated on the device is used. The review for the previous week is generated on the first launch after Sunday evening and announced with a notification.

## 4.7 Recording with a tap

For short, repeated records, tapping is faster than typing a sentence. We added three kinds of input.

![w=600 h=463](img/quick.png)

> Amount step of expense quick entry, date and time step of event quick entry, and a bundle suggestion with a bundle tile.

- Quick-entry sheet: expenses, income, events, alarms, and goals are recorded with tiles and chips, switching kinds with chips at the top of the sheet. Amount buttons are filled with amounts often used in that category, memo chips with frequent memos and their amounts, and an event's end time with that title's usual length.
- Right on the screen: records entered at least twice in the last 60 days appear as tiles above the ledger list and are logged for today with one tap; expenses usually recorded together become a single bundle tile. Rows can be swiped to delete or re-record, and a long press offers edit, delete, or one more. Tapping an empty slot in the calendar opens the event form at that time, and a long press on today's event adds one more at the same time tomorrow.
- Outside the app: app-icon shortcuts, replying from notifications, the morning briefing, voice input, and overlaying the device calendar are available on Android and iOS; home-screen widget buttons, share target, and automatic recording from payment notifications are on Android. Payment notifications and the device calendar are off by default.

Interaction follows phone conventions: row menus are long-press sheets instead of right-click, and quick actions are swipes and chips instead of keyboard shortcuts. Every record shows an undo button, and if an alarm cannot be set because notifications are off, the app says so. All new screens were checked at 320 dp width and 200% text size in light and dark modes of both color themes.

## 4.8 View selection

![w=520 h=400](img/views.png)

> Calendar week view and ledger list view, switched with the toggle at the top.

The calendar offers month, week, 3-day, and list views; the ledger offers list, spending calendar, categories, and weekly summary. The chosen view is remembered per tab. Week and 3-day views use a 24-hour time grid, and overlapping events are shown side by side. View calculations are pure functions separated from the UI and pinned down with unit tests.

## 4.9 Features that adapt with use

WIDTHS: 1600,5000,3380
| Group | What is learned | Where it is used |
| Input habits | recent and frequent inputs, favorite suggestions, quick-entry category order, amount buttons, memo chips | input-bar chips, quick-entry sheet |
| Ledger | time-of-day prediction, monthly charges, frequent records, records entered together | home card, input-bar chips, recurring suggestion, record tiles and bundles |
| Schedule | event length, frequent event titles, AM/PM corrections, weekly repeats | end time, title tiles and chips, default time, repeat suggestion card |

All 13 learning features are computed on the device from records on the device and never sent to the server. On the "What D-AI-LY learned" screen in settings, the user can see what each one has learned, turn it off, or make it start over.

## 4.10 Privacy

Schedules, the ledger, tasks, goals, the history of entered sentences, and learned results are stored only on the device. The server receives the sentence to interpret, recognized text, and aggregate numbers such as weekday ratios, and only processes them; names, phone numbers, and card numbers are masked before reaching the model. Only users who consent sync metadata without any sentence text (emotion, fixed-vocabulary topic, function name, hour-level time); turning consent off or deleting the account deletes the server copy, and it is deleted one year after receipt. The app also offers app lock, screen-capture blocking, encrypted backup, and a one-step wipe of all device records.

# 5. Evaluation

## 5.1 Function-selection accuracy

A case passes when every expected function is called and no disallowed function is called. The model is gemini-3.5-flash-lite.

WIDTHS: 1900,1100,2600,4380
| When | Cases | Result | Notes |
| Summer (model selection) | 100 | 97/100 (97.0%) | input-bar path |
| Week 5 | 130 | 127/130 (97.7%) | added 15 diary and 15 photo cases |
| Week 6 | 130 | 130/130 (100%) | two answer keys clarified, one prompt rule added |

> Mean response time is 832 ms and p95 is 1,109 ms. Because the model can answer differently to the same input, temperature is fixed at 0, and a sentence is treated as a bug only when it fails on two runs.

## 5.2 Comparison with other apps (50 sentences)

The same 50 source sentences were entered, and scoring used the title, date, and time actually saved, not the reply text. "Gemini Flash alone" is a control that uses the same model as D-AI-LY with all app rules removed.

WIDTHS: 1780,1180,1180,1180,1280,1100,1140,1140
| Type (sentences) | D-AI-LY online | D-AI-LY offline | Gemini Flash alone | Google Calendar (Gemini) | Trace | Siri (command form) | Siri (original) |
| A Simple (10) | 10 | 10 | 10 | 9 | 10 | 6 | 0 |
| B Relative dates (10) | 10 | 10 | 10 | 9 | 7 | 4 | 0 |
| C AM/PM ambiguous (8) | 8 | 8 | 5 | 6 | 4 | 5 | 0 |
| D Multiple intents (8) | 8 | 8 | 7 | 4 | 2 | 1 | 1 |
| E Colloquial, typos (8) | 8 | 8 | 6 | 6 | 8 | 2 | 0 |
| F Out of scope (6) | 6 | 6 | 6 | 6 | 5 | excluded | 6 |
| Total | 50/50 | 50/50 | 44/50 | 40/50 | 36/50 | 18/44 | 7/50 |
| Hallucinations | 0 | 0 | 2 | 3 | 1 | 1 | 0 |

> The six-sentence gap to the same-model control (3 AM/PM ambiguous, 2 colloquial, 1 multiple intents) is accuracy added by the app's rules, not by the model. Six of the seven hallucinations in the other columns filled in 18:00 or 19:00 for sentences that only said "evening". D-AI-LY drops times that are not in the sentence and saves an all-day event.

Beyond accuracy, the apps differ in scope. None of the three compared apps supported expense or income sentences, an event and an expense in one sentence, goal breakdown, or an AM/PM confirmation step, while D-AI-LY handled all 50 sentences without a network. Since week 7, input cost is also a differentiator: AI apps that only accept sentences need the full sentence every time, whereas in D-AI-LY a record entered twice becomes a tile that takes one tap from then on.

## 5.3 On-device challenge set

The model was measured again in week 9 on 52 hard sentences, including multiple intents, distractors, and 7 out-of-scope sentences.

WIDTHS: 3400,1600,1600,1600,1780
| Measurement | Function name | Fully correct | No-call on out-of-scope | Median latency |
| August, Android (q8, code at that time) | 71.2% | 57.7% | 7/7 | — |
| Week 9, model alone (q8) | 57.7% | 40.4% | 7/7 | 321 ms |
| Week 9, app offline path (model → rule parser) | 73.1% | 55.8% | 7/7 | — |

> The week-9 measurement was taken on the macOS demo build. Because it falls short of the 80% target, the q8 model is kept as is, and both numbers are reported together with the design decision that offline is a backup path to the server. The measurement logs revealed four defects in the offline path (splitting at ellipses, amounts followed by a request to record, money not yet spent, and time-less fragments becoming events), which were fixed; the rule parser's output on the 50-sentence comparison set did not change.

## 5.4 Taps per record

WIDTHS: 2300,2900,1300,3480
| Record | Method | Taps | Sequence |
| Cafe 4,500 won | natural language "카페 4500" | about 12 | input box, 10 keys, send |
| Cafe 4,500 won | quick entry | 4 | quick-entry button, Cafe, memo chip Starbucks, record |
| Cafe 4,500 won | home-screen widget button (Android) | 3 | Cafe on the widget, memo chip Starbucks, record |
| Cafe 4,500 won | frequent-record tile | 1 | Starbucks tile above the ledger list |
| Cafe 4,500 won | payment notification (Android) | 0 | recorded from the card or pay app notification |
| Meeting tomorrow 2 pm | natural language "내일 오후 2시 회의" | about 25 | input box, 23 keys, send |
| Meeting tomorrow 2 pm | event quick entry | 5 | quick-entry button, Meeting, Tomorrow, PM 2, save |
| Meeting tomorrow 2 pm | tap empty slot in week view | 3 | 14:00 slot tomorrow, title chip Meeting, save |
| Meeting tomorrow 2 pm | one more from today's meeting | 2 | long-press today's meeting, one more at the same time tomorrow |

> Counted by following the screen flow. The proposal estimated 8–12 taps per record and set a goal of one or two. Frequent records meet that goal, and new records take 4–5 taps. Actual counts and times will be measured in the usability evaluation at the exhibition.

## 5.5 Server load and automated tests

Sending 300 requests at concurrency 30 to the deployed server gave 0 errors and p95 of 475 ms (/health) and 472 ms (/nudge/check); only paths that do not call the LLM were measured. All 1,725 app tests and 288 backend tests pass, up from 119 backend and 158 app tests right after the full review in week 1. Most of the added app tests cover the screen flows of the input methods and learning features and check for overflow at 320 dp width and 200% text. Tests also confirm that the demo data alone produces frequent-record tiles, bundle suggestions, and event-title chips on the exhibition dates.

# 6. Results Against the Proposal's Completion Criteria

WIDTHS: 1600,3100,3380,1900
| Area | Criterion | Result | Verdict |
| Wider LLM use | functions 9 → about 12, keep 95%+ with diary and photo cases | 10 functions, 130/130 on 130 cases, ambiguous times and all four LLM-native features done | done |
| Accuracy vs other apps | per-type accuracy table, representative failures | 6 types × 7 columns, hallucinations and unhandled counts, 5 representative failures | done |
| View selection | 4 views per tab, top toggle, saved setting, widget link, 60 fps | 4 views per tab, saved per tab, widget linked through quick-entry buttons | done (widget changed, frame rate not measured) |
| Desktop build | demo scenario passes on Windows and macOS | macOS passes (demo layout); Windows built with substitutes, then support stopped | scope adjusted |
| On-device | q8 function name 80%+ on the challenge set, no-call 100% | model alone 57.7%, app path 73.1%, no-call 100% | not met (reported) |
| Backend structure | pass load test, perceived response start within 1 s | thread pool, deployed 0 errors and p95 475 ms, online mean 832 ms; no SSE | mostly met |
| Security and operations | update OWASP LLM Top 10 table | personal-data masking, plan gates, BYOK path; table update in the week-10 review | in progress |
| Validation and documents | usability with 5+ people, measured tap counts, 3+ rehearsals | tap-count table by screen flow, 2 exhibition rehearsals (Oct 6, Oct 29); usability at the exhibition | in progress |

# 7. Changes From the Proposal

WIDTHS: 2700,3500,3780
| Proposal | Actual | Reason |
| functions 9 → about 12 | 10 functions (mood logging added) | photo to events and context-aware breakdown widened the inputs of existing functions |
| diary built like other features | separate diary mode on the server (five functions, never asks back) | a diary is a record, so asking back does not fit, and input-bar date rules would move "tomorrow" onto earlier fragments |
| photos reuse the receipt OCR pipeline | timetables parsed as grids on the device; only non-grid photos send text to the server | sending text alone loses the weekday and time of a timetable |
| Dola as a comparison target | replaced by Trace | messenger-based, so it cannot be measured under the same conditions |
| widget follows the selected view | quick-entry buttons on the home-screen widget | widgets exist only on Android and are small; logging without opening the app serves the goal better |
| one natural-language input bar | added the quick-entry sheet, gestures, shortcuts, widget buttons, share target, payment notifications | tapping is faster than typing for short, repeated records |
| support both Windows and macOS | product on Android and iOS, macOS as a demo and development tool, Windows support stopped | the app is used briefly and often during the day, so mobile is the main platform; remaining time goes to the exhibition and wrap-up |
| usage-limit tuning, SSE streaming, LLM metadata extractor | limits after the exhibition; no SSE or extractor | little real usage data, function-call replies arrive in one piece, and the extractor would send raw text to the server |
| title: LLM function-calling based integrated daily and goal management mobile AI coach app | intent-aware AI daily assistant: enter things however is easiest, and it organizes them in one go | with more input methods the focus moved to input convenience and intent; scope and schedule unchanged |

# 8. Limitations

- Model replies vary slightly for the same input. 130/130 is a single run; wrong answers are pinned with regression tests and deterministic post-processing.
- The on-device model is below its accuracy target. Offline is a backup path, and the rule parser complements it in the app.
- Real-device validation is narrow. Android-only features (widget, payment notifications, share target) and shortcuts and the device calendar were checked with unit and widget tests, and this semester's features were checked on screen in the macOS demo build.
- Tap counts follow the screen flow; real usability has not been measured yet.
- Usage limits were set without real usage data. The worst-case cost of the free plan is about USD 1.7 per user per month.

# 9. Remaining Schedule

WIDTHS: 1000,1500,4700,2780
| Week | Dates | Plan | Deliverables |
| 10 | Nov 9 – 15 | Nov 9 face-to-face meeting with the TA. Code freeze on Nov 13: full regression, security review (OWASP LLM Top 10), exhibition build; hotfixes only afterwards. Exhibition video due Nov 15 | exhibition build, development report, video |
| 11–12 | Nov 16 – 22 | at least one rehearsal with the deployed server including offline and voice, demo data cleanup, hotfixes only | rehearsal record |
| 13 | Nov 23 – 29 | exhibition Nov 26 (Thu) – 27 (Fri), S-building auditorium; usability evaluation with 5+ visitors comparing taps and time per record with existing apps | usability results, measured tap counts |
| 14–16 | Nov 30 – Dec 20 | apply exhibition feedback, update the final report, final presentation | final report, presentation |

# 10. Conclusion

D-AI-LY uses the LLM only to interpret sentences and leaves execution and saving to deterministic rules on the device. This structure reached 130/130 in function selection and zero hallucinations on the 50-sentence comparison with other apps; the six-sentence gap to the same model without app rules is the accuracy this structure adds. On top of that, inputs that need intent recognition and inputs that finish with a tap sit side by side, so users can record in whatever way suits the moment. On-device accuracy and real-world usability have not reached their targets yet. In the remaining weeks we will freeze the code, measure real usability with visitors at the exhibition, and reflect the results in the final presentation.
