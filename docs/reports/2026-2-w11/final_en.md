TITLE: Final Report — Fall Semester 2026 (Revised)
SUBTITLE: D-AI-LY  ·  AIML Applied Project 2  ·  November 18, 2026

WIDTHS: 1800,8180
| Item | Details |
| Project | D-AI-LY — An intent-aware AI daily assistant: enter things however is easiest, and it organizes them in one go |
| Topic | Inputs that need interpretation, such as sentences, voice, photos, and chats, go through LLM function calling to infer the user's intent, while the dates, times, and amounts that get saved are recomputed and owned by the app's rules. Repeated records are finished with a tap through learned tiles and quick entry |
| Field | Applied AI (LLM function calling, intent recognition) · Mobile HCI |
| Course | AIML Applied Project 2 · Final report |
| Period | Fall semester weeks 1–11 (Sep 1 – Nov 18, 2026). Exhibition (Nov 26–27) and usability results will be added afterwards |
| Revision | Revised version of the report submitted on November 9. The differentiator is restated as reliability, and the features added in weeks 10–11 are included: normalizing messy sentences, editing and deleting records by sentence, the evidence view, finding records in chats, and the usability measurement mode, together with their evaluation and rehearsal results |
| Author | Team 10 · Yoonsoo Lee (C235303), solo full-stack |

# 1. Summary

D-AI-LY is a mobile AI daily assistant that keeps schedules, a household ledger, tasks, and goals in one app. The user enters things in whatever way is easiest, and the app infers the intent and organizes them into several records at once. Image and intent recognition are now basic capabilities of AI apps, so what D-AI-LY puts forward is a structure that makes those results trustworthy. The LLM only interprets a sentence into predefined functions; the dates, times, and amounts that get saved are recomputed or checked against the sentence by deterministic rules in the app, and the user can see where each value came from in the evidence view.

This semester, every item planned for weeks 1–9 in section 7 of the proposal is done: the three-layer handling of ambiguous times, four LLM-native features (photo to events, one-line diary, context-aware goal breakdown, weekly review), a comparison experiment against other apps, eight calendar and ledger views, the desktop build, on-device measurement, and server restructuring. In weeks 10–11 we added five features that extend reliability: normalization of messy sentences with missing spaces, abbreviations, and typos; two functions for editing and deleting saved records by sentence (12 functions in total); an evidence view that shows where each value came from; chat reading, which finds only agreed plans and money the user paid or received in KakaoTalk or DM conversations; and a usability measurement mode for the exhibition. The exhibition script was rehearsed six times.

WIDTHS: 3600,3000,3380
| Metric | Result | Target |
| Function-selection accuracy (130 cases) | 130/130 (100%) | 95% or higher |
| 50-sentence comparison, D-AI-LY online and offline | 50/50 each, 0 hallucinations | — |
| Same model with app rules removed (control) | 44/50, 2 hallucinations | App adds 6 sentences |
| Messy sentences, 224 (on-device rule path) | 59.4% before normalization → 100% after | — |
| Chat reading, 30 chats, replies with injected model errors | wrong values saved 51 without checks → 0 with checks | no wrong values saved |
| Online response time (130 cases) | mean 832 ms, p95 1,109 ms | within 1.5 s |
| LLM-native features | all 4 implemented | 4 |
| On-device challenge set (52 sentences) | model alone 57.7%, app offline path 73.1%, no-call on out-of-scope 100% | function name 80%, no-call 100% |
| Taps per record | frequent expense 1, new expense 4, events 2–5 | one or two taps |
| Automated tests | 1,928 app and 310 backend tests passing | — |

# 2. Motivation and Goals

The biggest enemy of a record-keeping app is friction, and the biggest enemy of an AI record-keeping app is a record that was saved wrong. Once logging stops, the coaching built on top of it stops too, and after one wrong record the user has to double-check every time. Existing approaches have three problems.

- A long sentence every time: AI apps understand sentences, but the same record has to be typed in full every time. Sending just "내일 오후 2시 회의" (meeting tomorrow at 2 pm) takes about 25 taps on a phone keyboard.
- Chatbots that cannot reach the device: general AI chatbots understand the sentence but cannot operate the calendar, alarms, or widgets, and they keep the records on a server.
- Invented values: AI scheduling fills in 18:00 or 19:00 even when the user only said "evening", as in "이번주 금욜 저녁 회식 있음" (team dinner this Friday evening). In our 50-sentence comparison, six of the other apps' seven hallucinations were of this kind.

At the midterm review we were told that image and intent recognition are basic AI capabilities and that the project needed a further distinguishing feature. We therefore restated our goals. First, the LLM only interprets a sentence into predefined functions, and the values that get saved are owned by deterministic rules in the app, which also show their evidence. Second, inputs that need interpretation (sentences, voice, photos, chats) sit side by side with inputs that finish with a tap, so the user chooses how to enter. Third, personal records and learned results stay on the device, and the server only processes requests.

# 3. System Architecture

![w=620 h=372](fig/arch_en.png)

> Four layers. The native layer (photo and screenshot text recognition, notifications, speech recognition, shortcuts, the device calendar, and on Android the home-screen widget, share target, and payment-notification reading) hands input to the app layer. The app layer normalizes the input and sends it to the server (or the on-device model when offline), passes the returned function calls through verification rules, and runs them with the executor (FunctionDispatcher) against 12 functions. Tap-based records skip the LLM and are written straight to storage (13 SQLite tables). The server is a single gateway (call_llm) that masks personal data before calling the LLM, and the Gemini key lives only on the server.

Input first passes through the normalization layer (4.2). After the server's LLM or the on-device model (FunctionGemma 270M fine-tuned for Korean, quantized to q8, 284 MB) picks functions, the app's verification layer recomputes dates from the device clock, removes times and amounts that are not in the sentence, and finds the targets of edits and deletes among the actual records (4.3). The server is FastAPI on Railway, with plan gates, usage metering, a bring-your-own-key path, and fallback from Flash-Lite to Flash when the model is overloaded.

The product is an Android and iOS app. The macOS build is a demo and development tool, with a demo layout that shows the Home, Goals, Calendar, and Ledger screens side by side in one window. For Windows we implemented substitutes for the mobile-only features (OCR, toast notifications, Windows Hello, screen-capture protection) and built it on real hardware, then stopped supporting it while keeping the code, to spend the remaining time on the exhibition and wrap-up. Feature availability is decided in one place (PlatformCaps), so service code never checks the platform directly.

# 4. Key Features

## 4.1 Intent-aware input

One input box calls 12 functions, such as adding an event, recording an expense or income, adding or completing a task, setting an alarm, creating a goal, logging mood, and editing or deleting saved records. The model can only choose among these functions or ask back. "내일 오후 3시 치과 예약하고 점심값 9천원 썼어" (dentist tomorrow at 3 pm, and I spent 9,000 won on lunch) is split into an event function and an expense function and saved to the calendar and the ledger together; both records are reported in one line with an undo button. Voice (only the recognized text is used; no audio is kept), photos, text shared from other apps, and replies typed directly into notifications enter through the same path. When something is unclear the app asks back, and small talk saves nothing.

## 4.2 Normalizing messy sentences

Users do not type grammatical sentences. They drop spaces, mix abbreviations and initial consonants, write numbers in Korean words, and hit the wrong key, as in "낼세시치과ㄱㄱ" (dentist tmrw 3, let's go), "담주 화욜 오후 두시반 미팅" (meeting next tue two-thirty pm), or "만오천원 택시" (fifteen thousand won taxi). The normalization layer straightens such sentences with rules before they are sent to the server. It removes emotive jamo (ㅋㅋ, ㅠㅠ), joins words split by speech recognition, expands abbreviations, turns Korean numerals and clock notation into digits, spaces out glued dates, times, and amounts, and fixes one-key typos on the two-set Korean keyboard for 26 domain words. The server, the on-device model, and the rule parser all receive the normalized sentence, while the input history and the evidence view keep what the user typed. Correctly written times, amounts, and dates are never changed, and nothing is changed when there is more than one candidate fix.

## 4.3 Verification and the evidence view

The model's function calls are not saved as they are; they must pass the app's verification rules. The online and on-device paths go through the same rules.

WIDTHS: 2400,7580
| Rule | What it does |
| Date recomputation | Expressions such as "tomorrow" or "next Friday" are recomputed from the device clock and overwrite the model's date. With several date expressions, each fragment uses its own date |
| Removing invented times | A time that appears nowhere in the sentence is removed and the event is saved as all-day |
| Amount check | An expense with no amount in the sentence is turned into an event or dropped, and 0 won is never saved |
| Target check | For completing, editing, and deleting, the model passes only clues and the app finds the target among the actual records. If there is none, nothing is changed |
| Explicit values preserved | Times and amounts the user stated are never changed by any rule |
| Confirmation before saving | Photo events, records found in chats, and goal plans are saved only after the user selects them in a preview |
| Number check | If a number in the server's weekly-review text differs from the device's aggregates, the text is discarded and the device's sentence is used |

The evidence view shows this verification to the user. Opened from [Evidence] on the result bar or by long-pressing a recent-input chip, it underlines the words in the typed and normalized sentence where the date, time, amount, and title came from, with a different underline style for each (not by color alone). It also shows, for each saved value, its source (the sentence itself, computed from the device clock, AM/PM chosen from cue words, learned from earlier corrections, end time filled from the usual length) and what the verification changed or removed. Entering "이번주 금욜 저녁 회식 있음" shows "The time the model added (7:00 pm) isn't in the sentence, so it was removed and saved as an all-day event."

## 4.4 Editing and deleting by sentence

Wrong records can be fixed with a sentence. "치과 4시로 옮겨줘" (move the dentist to 4) moves the event to 16:00 while keeping its length, so the end time moves too; "점심값 9천원 아니고 8천원이야" (lunch was 8,000, not 9,000) changes the amount; "금요일 회식 지워줘" (delete Friday's team dinner) deletes that event; and "방금 거 취소" (cancel that) deletes the previous input. Two functions (edit_record, delete_record) were added, bringing the total to 12. The app, not the model, finds the record among the actual ones by name, original time, amount, and date, looking at upcoming events or recent expenses when no date is given. With one match it applies the change, with several it lets the user choose, and with none it changes nothing and says so. New dates and times are computed by the app, and reminders and alarms are rescheduled or cancelled. Edits and deletes can also be undone from the result bar.

## 4.5 Finding records in chats

Plans and settlements are often made in messenger conversations. But if a conversation is pasted into the input box as it is, in "토요일 어때?" (Saturday?) → "토요일은 안 돼, 일요일은?" (Can't do Saturday, Sunday?) → "ㅇㅋ" (OK), the rejected Saturday becomes an event too, the sending time "오후 3:02" becomes the appointment time, and the clothes a friend bought become the user's expense. Chat reading treats a conversation as a conversation.

![w=300 h=351](fig/chat_preview_en.png)

> The preview of records found in a chat. The rejected Saturday is not there, and each candidate carries its evidence messages and what the verification did.

- Input: KakaoTalk and Instagram DM screenshots (several at once), pasted conversations, and KakaoTalk chat export files (txt, csv). Android also accepts shared photos and text, and the macOS demo build accepts a pasted capture (⌘V).
- Reconstruction (device): screenshots are read on the device, and the left or right side of each bubble tells the user from the other person; centered date lines become date separators, small times beside bubbles become sending times, and small names in group chats become speakers. Overlapping messages across screenshots are kept once. For pasted conversations with several names, the app asks once which one is the user and remembers it on the device.
- Interpretation (server): only "나" (me) and "상대 A" (other A) tags and the date of each message are sent, never names. A chat-specific prompt picks only finally agreed plans and money the user paid or received, and returns, for each candidate, the evidence message numbers and the words naming the day as written.
- Verification (app): the day words are recomputed against the day the message was sent, times not in the evidence messages are removed, and amounts are accepted only when written in the chat or when they are a written total divided by a written number of people.
- Preview: each candidate shows its evidence messages ("민지: ㅇㅋ 일요일 7시 강남역") and what the verification did ("'일요일' counted from the chat on 11/16", "Your share: 60,000 won split 3 ways"), and only selected candidates are saved. Candidates that match records already saved are marked "Already saved" and unchecked.

## 4.6 Three layers for ambiguous times

This design reduces wrong times without asking back every time a user says something like "8시 약속" (appointment at 8) with no AM/PM cue.

- Deterministic rules: 1–6 o'clock is PM, 12 is noon, and 7–11 is decided by word cues (appointments, dinners, movies lean PM; commuting, classes, waking up lean AM). Without a cue, events default to PM and alarms to AM, marked as estimated.
- Selective asking: the server asks back only for alarms and same-day events, where a wrong time is costly.
- Non-blocking correction and learning: right after saving, a one-tap button in the result bar flips AM/PM, and the app learns a per-hour majority from past corrections for the next default.

Explicit times are never touched. On the AM/PM-ambiguous sentences of the 50-sentence comparison, D-AI-LY scored 8/8 and the same-model control 5/8.

## 4.7 Photo to events

Extracting only the text from a timetable loses the weekday and time, so timetables are not sent to the server; the device reads the grid from the coordinates of the OCR text boxes. Weekday headers give the columns, the time scale on the left converts vertical position to time, and the end time is read where a cell's color ends. Posters and notices, which are not grids, send only the recognized text to the server and get several events back; if the model returns fewer events than there are dated lines, the app asks once more. In both paths the image never leaves the device, and only what the user selects in the preview is saved. Receipts are handled the same way for merchant, total, and category.

## 4.8 One-line diary

From one sentence such as "점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 오전 9시 회의 준비 좀 힘들다" (4,000 won for gimbap at lunch, went to the gym in the evening, preparing for tomorrow's 9 am meeting is a bit hard), the app extracts the expense, the completed task, the upcoming event, and today's mood together. Diary mode opens only five functions and never asks back; it skips what it does not know. The sentence is split into fragments, each seeing only its own date, so "tomorrow" no longer pushes the lunch expense to the next day. The diary text is not stored on the server.

## 4.9 Goal coaching

A goal sentence is broken into weekly tasks, and nothing is saved until the user confirms. The device computes busy weekdays, preferred weekdays on which tasks are usually finished, and crowded dates from its events and tasks, and only weekday numbers, ratios, and dates go to the server, never event titles or task text. Tasks avoid busy weekdays and move toward preferred ones, and the confirmation screen shows in one line which weekdays were avoided and where tasks were actually placed. Overdue goals trigger nudges and can be replanned by compressing, extending, or redistributing.

## 4.10 Weekly review

The device aggregates the week: total spending and change from last week, top categories, task completion rate, number of events and the busiest weekday, average mood and the lowest weekday. Only these numbers go to the server, which writes one paragraph interpreting the relationships between them and one suggestion for next week. Every number in the server's text is checked against the aggregates; if any number could not come from them, the text is discarded and a default sentence generated on the device is used. Amounts written in man and cheon units, such as "30만 5천 원" (305,000 won), are read as one value before the check.

## 4.11 Recording with a tap

For short, repeated records, tapping is faster than typing a sentence. This path reuses saved values without the LLM, so there is nothing to interpret and nothing to get wrong.

![w=600 h=463](../2026-2-w09/img/quick.png)

> Amount step of expense quick entry, date and time step of event quick entry, and a bundle suggestion with a bundle tile.

- Quick-entry sheet: expenses, income, events, alarms, and goals are recorded with tiles and chips. Amount buttons are filled with amounts often used in that category, memo chips with frequent memos and their amounts, and an event's end time with that title's usual length.
- Right on the screen: records entered at least twice in the last 60 days appear as tiles above the ledger list and are logged with one tap, and expenses usually recorded together become a single bundle tile. Tapping an empty slot in the calendar opens the event form at that time, and a long press on today's event adds one more at the same time tomorrow.
- Outside the app: app-icon shortcuts, replying from notifications, voice input, and overlaying the device calendar are available on Android and iOS; home-screen widget buttons, share target, and automatic recording from payment notifications are on Android.

## 4.12 View selection

![w=520 h=400](../2026-2-w09/img/views.png)

> Calendar week view and ledger list view, switched with the toggle at the top.

The calendar offers month, week, 3-day, and list views; the ledger offers list, spending calendar, categories, and weekly summary. The chosen view is remembered per tab. Week and 3-day views use a 24-hour time grid, and overlapping events are shown side by side.

## 4.13 Features that adapt with use, and the usability measurement mode

WIDTHS: 1600,5000,3380
| Group | What is learned | Where it is used |
| Input habits | recent and frequent inputs, favorite suggestions, quick-entry category order, amount buttons, memo chips | input-bar chips, quick-entry sheet |
| Ledger | time-of-day prediction, monthly charges, frequent records, records entered together | home card, input-bar chips, recurring suggestion, record tiles and bundles |
| Schedule | event length, frequent event titles, AM/PM corrections, weekly repeats | end time, title tiles and chips, default time, repeat suggestion card |

All 13 learning features are computed on the device and never sent to the server. On the "What D-AI-LY learned" screen in settings, the user can see what each one has learned, turn it off, or make it start over.

The usability measurement mode gives exhibition visitors the same recording tasks and measures, per input method, the taps and time it takes to save one record. After choosing a participant and a task, it stops automatically the moment a matching record is saved and keeps the input method actually used (sentence, voice, quick entry, tile) and whether a correction was made. Taps are counted in a layer that does not interfere with button actions, and results are shown as means and medians per input method and exported as CSV.

## 4.14 Privacy

Schedules, the ledger, tasks, goals, the history of entered sentences, and learned results are stored only on the device. The server receives the sentence to interpret, recognized text, chat messages (with tags instead of names), and aggregate numbers such as weekday ratios, and only processes them; names, phone numbers, and card numbers are masked before reaching the model. Photos and screenshots are read on the device and never sent. Only users who consent sync metadata without sentence text, and turning consent off or deleting the account deletes the server copy. The app also offers app lock, screen-capture blocking, encrypted backup, and a one-step wipe of all device records, including the name chosen as "me" in chats.

# 5. Evaluation

## 5.1 Function-selection accuracy

A case passes when every expected function is called and no disallowed function is called. The model is gemini-3.5-flash-lite.

WIDTHS: 1900,1100,2600,4380
| When | Cases | Result | Notes |
| Summer (model selection) | 100 | 97/100 (97.0%) | input-bar path |
| Week 5 | 130 | 127/130 (97.7%) | added 15 diary and 15 photo cases |
| Week 6 | 130 | 130/130 (100%) | two answer keys clarified, one prompt rule added |
| Week 10 | 145 | the 130 cases as above | added 15 edit/delete cases; these 15 have not been measured online yet |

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

## 5.3 Messy sentences (224)

The colloquial and typo type in the 50-sentence comparison has only 8 sentences, all of which already passed, so we built a separate benchmark for messy input. Each of seven types (no spaces, two-set keyboard typos, abbreviations and initial consonants, dropped particles and word order, Korean numerals, speech-recognition errors, combined) has 32 sentences, including 4 small-talk sentences per type that must produce nothing. It was measured on the on-device rule-parser path.

WIDTHS: 3000,1200,1600,1600,2580
| Type | Sentences | Before normalization | After normalization | Clean sentence with the same meaning |
| No spaces | 32 | 30 | 32 | 32 |
| Keyboard typos | 32 | 7 | 32 | 32 |
| Abbreviations, initials | 32 | 25 | 32 | 32 |
| Dropped particles, word order | 32 | 24 | 32 | 32 |
| Korean numerals | 32 | 15 | 32 | 32 |
| Speech-recognition errors | 32 | 18 | 32 | 32 |
| Combined | 32 | 14 | 32 | 32 |
| Total | 224 | 133 (59.4%) | 224 (100%) | 224 (100%) |

> Both the 112 dev sentences seen while writing the rules and the 112 held-out test sentences reached 100%, and normalization did not change the results on the clean comparison sentences. Because the benchmark and the rules were built from the same seven types, this 100% applies within those types; unseen abbreviations or typos of two or more characters are not measured. The server path has not been measured yet.

## 5.4 Chat reading (30 chats)

We wrote 30 fictional chats (6 agreed, 5 changed or rejected, 5 not agreed or cancelled, 5 money the user paid, 5 other people's money or money received, 4 day reference) with 25 expected records. Before measuring the real model, we checked that the app's verification does not break correct answers and how many common model errors it stops. With ideal model replies, all 30 chats come out right. When those replies are deliberately corrupted, the wrong values that get saved are as follows.

WIDTHS: 4200,1800,1800,2180
| Injected error | Without checks | With checks | What the checks did |
| Relative days counted from today instead of the chat day | 18 | 0 | recomputed from the chat day |
| Times not in the chat | 24 | 0 | 14 times removed, saved as all-day |
| Amounts not in the chat | 9 | 0 | 9 dropped |

> In the rehearsal, the script's conversation was sent to the server five times and always produced the same two records (Sunday 19:00 at Gangnam Station, food 20,000 won); the rejected Saturday never appeared. A script for measuring the real model on all 30 chats is ready and will be run before the exhibition.

## 5.5 On-device challenge set

The model was measured again in week 9 on 52 hard sentences, including multiple intents, distractors, and 7 out-of-scope sentences.

WIDTHS: 3400,1600,1600,1600,1780
| Measurement | Function name | Fully correct | No-call on out-of-scope | Median latency |
| August, Android (q8, code at that time) | 71.2% | 57.7% | 7/7 | — |
| Week 9, model alone (q8) | 57.7% | 40.4% | 7/7 | 321 ms |
| Week 9, app offline path (model → rule parser) | 73.1% | 55.8% | 7/7 | — |

> Because it falls short of the 80% target, the q8 model is kept as is, and both numbers are reported together with the design decision that offline is a backup path to the server. An augmentation script that adds the seven messy-sentence types to the training data is ready, and retraining will happen after the exhibition.

## 5.6 Taps per record

WIDTHS: 2300,2900,1300,3480
| Record | Method | Taps | Sequence |
| Cafe 4,500 won | natural language "카페 4500" | about 12 | input box, 10 keys, send |
| Cafe 4,500 won | quick entry | 4 | quick-entry button, Cafe, memo chip Starbucks, record |
| Cafe 4,500 won | frequent-record tile | 1 | Starbucks tile above the ledger list |
| Cafe 4,500 won | payment notification (Android) | 0 | recorded from the card or pay app notification |
| Meeting tomorrow 2 pm | natural language "내일 오후 2시 회의" | about 25 | input box, 23 keys, send |
| Meeting tomorrow 2 pm | event quick entry | 5 | quick-entry button, Meeting, Tomorrow, PM 2, save |
| Meeting tomorrow 2 pm | one more from today's meeting | 2 | long-press today's meeting, one more at the same time tomorrow |

> Counted by following the screen flow. Actual counts and times will be measured at the exhibition with the usability measurement mode.

## 5.7 Exhibition rehearsals

The exhibition script was run from start to finish six times on the macOS demo build (Oct 6, Oct 29, Nov 11, twice on Nov 12, Nov 17). Each rehearsal's defects were fixed and checked in the next one. Representative defects from weeks 10–11 are below.

WIDTHS: 3300,3340,3340
| Defect | Cause | Fix |
| The result bar with the AM/PM button closed before the presenter tapped it (Nov 11) | the bar closed after 6 s | 15 s for correction bars |
| After tapping a tile the screen shifted and the next tile was hit (Nov 11) | while reloading, screens drew empty values instead of the previous ones | 30 screen widgets keep drawing the previous value while reloading |
| A poster gave only 1 event, once in 5 runs (Nov 12) | the model called only the first event | ask once more if fewer events than dated lines |
| The weekly review's server text failed the number check (Nov 12) | "30만 5천 원" was compared as separate numbers | read man and cheon units as one value |
| The [AM] button moved down just as it was tapped (Nov 17) | the fix-chip row closed before the correction bar | keep the chip row up as long as the correction bar |
| Reading the same chat again stacked the same plan (Nov 17) | the preview did not look at saved records | mark as "Already saved" and uncheck |

## 5.8 Server load and automated tests

Sending 300 requests at concurrency 30 to the deployed server gave 0 errors and p95 of 475 ms (/health) and 472 ms (/nudge/check). All 1,928 app tests and 310 backend tests pass, up from 119 backend and 158 app tests right after the full review in week 1. The added tests cover the screen flows of the input methods and learning features, the normalization and verification rules, chat reconstruction and its evaluation set, and overflow at 320 dp width and 200% text.

# 6. Results Against the Proposal's Completion Criteria

WIDTHS: 1600,3100,3380,1900
| Area | Criterion | Result | Verdict |
| Wider LLM use | functions 9 → about 12, keep 95%+ with diary and photo cases | 12 functions (including edit and delete), 130/130 on 130 cases, ambiguous times, all four LLM-native features, chat reading | done |
| Accuracy vs other apps | per-type accuracy table, representative failures | 6 types × 7 columns, hallucinations and unhandled counts, 5 representative failures | done |
| View selection | 4 views per tab, top toggle, saved setting, widget link, 60 fps | 4 views per tab, saved per tab, widget linked through quick-entry buttons | done (widget changed, frame rate not measured) |
| Desktop build | demo scenario passes on Windows and macOS | macOS passes (demo layout); Windows built with substitutes, then support stopped | scope adjusted |
| On-device | q8 function name 80%+ on the challenge set, no-call 100% | model alone 57.7%, app path 73.1%, no-call 100% | not met (reported) |
| Backend structure | pass load test, perceived response start within 1 s | thread pool, deployed 0 errors and p95 475 ms, online mean 832 ms; no SSE | mostly met |
| Security and operations | update OWASP LLM Top 10 table | the October review updated the table for the new surfaces (weekly review, sync, context-aware breakdown, and others); chat reading is covered by not sending names, personal-data masking, length limits, and a plan gate | done |
| Validation and documents | usability with 5+ people, measured tap counts, 3+ rehearsals | 6 rehearsals, tap-count table by screen flow, usability measurement mode and procedure; usability at the exhibition | in progress |

# 7. Changes From the Proposal

WIDTHS: 2700,3500,3780
| Proposal | Actual | Reason |
| functions 9 → about 12 | 12 functions (mood logging, editing and deleting records added) | photo to events and context-aware breakdown widened existing functions, and functions for fixing wrong records by sentence were added |
| differentiator: intent recognition and integrated records | differentiator restated as reliability (the LLM interprets, the app owns the values), with the evidence view added | at the midterm review, image and intent recognition were called basic AI capabilities; zero hallucinations and the six-sentence gap to the control come from this structure |
| one natural-language input bar | added quick entry, gestures, shortcuts, widget buttons, share target, payment notifications, and finding records in chats | tapping is faster for short, repeated records, and plans and settlements are often made in messenger chats |
| diary built like other features | separate diary mode on the server (five functions, never asks back) | a diary is a record, so asking back does not fit, and input-bar date rules would move "tomorrow" onto earlier fragments |
| photos reuse the receipt OCR pipeline | timetables parsed as grids on the device; only non-grid photos send text to the server | sending text alone loses the weekday and time of a timetable |
| Dola as a comparison target | replaced by Trace | messenger-based, so it cannot be measured under the same conditions |
| support both Windows and macOS | product on Android and iOS, macOS as a demo and development tool, Windows support stopped | the app is used briefly and often during the day, so mobile is the main platform; remaining time goes to the exhibition and wrap-up |
| code freeze on Nov 13 | moved to just before the exhibition | to include normalization, edit and delete, the evidence view, chat reading, and rehearsal fixes first |
| usage-limit tuning, SSE streaming, LLM metadata extractor | limits after the exhibition; no SSE or extractor | little real usage data, function-call replies arrive in one piece, and the extractor would send raw text to the server |
| title: LLM function-calling based integrated daily and goal management mobile AI coach app | intent-aware AI daily assistant: enter things however is easiest, and it organizes them in one go | with more input methods the focus moved to input convenience and intent; scope and schedule unchanged |

# 8. Limitations

- Model replies vary slightly for the same input. 130/130 is a single run; wrong answers are pinned with regression tests and deterministic post-processing.
- The 100% on messy sentences comes from a benchmark built from the same seven types as the rules. The server path for messy sentences, the 15 edit and delete cases, and the 30 chats have not been measured with the real model yet.
- Chat screenshot reconstruction was tested with synthetic text boxes and a bubble image made from the script's conversation. More real KakaoTalk and Instagram screenshots (themes, chats mixed with photos and emoticons) still need checking.
- The on-device model is below its accuracy target. Offline is a backup path, and the rule parser complements it in the app.
- Real-device validation is narrow. Android-only features (widget, payment notifications, share target) were checked with unit and widget tests, and this semester's features were checked on screen in the macOS demo build. On iPhone, with no share extension, chats must be picked or pasted inside the app.
- Tap counts follow the screen flow; real usability will first be measured at the exhibition.

# 9. Remaining Schedule

WIDTHS: 1000,1500,4700,2780
| Week | Dates | Plan | Deliverables |
| 12 | Nov 23 – 29 | deploy the backend fixes and chat reading to the server; measure chat reading, messy sentences, and edit and delete with the real model; code freeze just before the exhibition; exhibition Nov 26 (Thu) – 27 (Fri), S-building auditorium, usability evaluation with 5+ visitors | exhibition build, measurements, usability results |
| 13 | Nov 30 – Dec 6 | summarize the usability evaluation (taps and time per input method) and exhibition feedback | usability report |
| 14–16 | Dec 7 – Dec 20 | apply exhibition feedback, retrain the on-device model, update the final report, final presentation | final report, presentation |

# 10. Conclusion

D-AI-LY uses the LLM only to interpret sentences and leaves the saved values to deterministic rules on the device. This structure reached 130/130 in function selection and zero hallucinations on the 50-sentence comparison with other apps; the six-sentence gap to the same model without app rules is the accuracy this structure adds. In weeks 10–11 we extended the same principle to messy sentences (59.4% before normalization, 100% after), to editing and deleting by sentence, and to messenger chats (51 wrong values from replies with injected errors down to 0), and let users see the evidence themselves. Inputs that finish with a tap sit alongside, so users can record in whatever way suits the moment. On-device accuracy, real-model measurements, and real-world usability are still ahead, and we will measure real usability with visitors at the exhibition and reflect it in the final presentation.
