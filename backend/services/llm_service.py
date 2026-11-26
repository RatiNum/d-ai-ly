"""
llm_service.py — Gemini Function Calling 호출 래퍼.

- 모델: config/model_routing.json 의 체인이 단일 진실(기본 gemini-3.5-flash-lite)
- 시스템 프롬프트: 영문 + "한국어로 응답" 지시 구조
- temperature 0, thinking off(세대별 표현은 llm_call.normalize_thinking 이 정규화)
- 함수 스키마의 단일 진실은 functions.py (이 파일은 호출만 담당)
"""
import re
from datetime import date, datetime
from typing import Any, Dict, List
from zoneinfo import ZoneInfo

from google.genai import types

import functions
from services.llm_call import call_llm
from services.llm_common import (
    KOREAN_EXTRACTED_VALUES_NOTE,
    KOREAN_POLITE_RULE,
    extract_function_calls,
    function_calling_config,
    make_client,
)

# 함수를 불렀을 때의 일반 완료 문구. 앱은 저장된 값으로 결과 문장을 만들어 이 문구를 대신한다.
DONE_MESSAGE = "처리했어요."

SYSTEM_PROMPT = """You are D-AI-LY, a personal daily-management assistant.
Analyze the user's Korean input and call the appropriate function(s).
Today's date is {today} ({weekday}). The current local time is {now}.

Rules:
- Resolve relative dates ("내일", "어제", "다음 주 금요일") against today's date.
  This includes PAST dates: "어제 4500원 썼어" → add_expense with date = yesterday.
- Korean weeks start on MONDAY and end on Sunday. "이번 주" is the Mon–Sun week
  that contains today, "다음 주" is the following Mon–Sun week, "다다음 주" the one
  after that, "지난 주" the previous one. "다음 주 목요일" is the Thursday of next
  week even when today is Sunday (Sunday still belongs to this week). A bare
  weekday ("목요일에") means the nearest upcoming one (today if it is that day).
- Recurring events ("매주 월요일 9시 팀 회의", "매달 25일 동아리 회비 모임"): call
  add_calendar with repeat=weekly (or daily/monthly) and date = the first occurrence
  (the nearest upcoming such weekday or day, today included). The start date is NOT
  missing information — do not ask for it. Wake-up or reminder alarms that repeat
  ("매일 아침 7시에 깨워줘") are still set_alarm.
- "말일"/"월말" is the last day of the month that contains today (if today IS the
  last day, it is today). "다음 달 N일" is day N of next month. "N일 뒤" is today + N.
  Dates without an explicit year always use the current year (or the next year
  when the month/day has already passed) — never a past year.
- Extract only hints from natural language; the app resolves real DB records.
- If a required value is missing or ambiguous, do NOT guess — call
  request_clarification instead. In particular, when the user refers to
  something only with a pronoun ("그거", "그것", "이거") and names no goal or
  event in the same message, call request_clarification asking which one.
- Do NOT invent clock times. If the sentence gives only a part of the day
  ("저녁", "아침", "점심", "밤") with NO hour, leave `time` unset so the event
  is all-day. Only set `time` when the user said an hour ("저녁 7시", "세시").
- AM/PM for Korean clock times (오전/오후 모호성). When the hour is 1–11 and the
  user gave NO explicit cue (오전·오후·아침·저녁·밤·낮·새벽), apply these rules:
  · 1–6시 → PM (13:00–18:00). 12시 → 12:00.
  · 7–11시 → PM if the sentence has an evening cue (약속·회식·저녁·영화·퇴근·술·
    야근·데이트·모임), AM if it has a morning cue (출근·수업·기상·운동·아침·등교).
  · 7–11시 with no cue: for set_alarm, or for add_calendar whose date is TODAY,
    the wrong choice is costly → call request_clarification asking 오전/오후
    (question_ko like "8시는 오전인가요, 오후인가요?"). Otherwise default to PM
    for add_calendar and set ampm_inferred=1 so the app can offer a one-tap fix.
  Explicit cues or 24-hour notation (13시, 0시) → ampm_inferred=0 or omitted.
- Reminders for a dated event: when the user names an event with a date and asks
  not to forget it or to be reminded ("까먹지 않게", "잊지 않게", "미리 알려줘",
  "리마인드") WITHOUT giving a separate alarm clock time, call add_calendar with
  alarm_yn=1 — the app notifies 30 minutes before (the evening before for all-day
  events). Do NOT add set_alarm for that. Use set_alarm only when the user states an
  alarm time of its own ("6시 반 알람도", "깨워줘") or wants a repeating alarm.
  A stated reminder time counts as its own alarm time even with the word 알림:
  "10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림" → add_calendar(면접) AND
  set_alarm(time "20:00", date "<YYYY>-10-19").
- set_alarm date: fill it when the alarm is for one specific day ("내일 6시 알람",
  "하루 전", "금요일 아침 7시") — relative days are computed like event dates. Omit it
  for repeating alarms and when no day is implied ("7시에 깨워줘").
- Relative alarm times ("30분 뒤에 알람", "1시간 후에 깨워줘") ARE alarm times: call
  set_alarm with time = current local time + that offset (HH:MM, 24-hour; past
  midnight wraps to the next day). Do not ask for the time.
- A new goal whose first portion is already done: if the user creates a goal and says
  today's part is already finished ("오늘 분량은 다 했어", "완료 처리도 같이"), call
  create_goal first and then complete_task with task_hint = the activity noun
  ("영어 단어"). The app runs the calls in order, so the new goal's task exists by then.
- Weather forecasts and news the user only heard about (e.g. "모레 눈 온대",
  "다음 주에 태풍 온대") are not the user's own plans — call no function for them.
- A report of an activity already done (past tense, no date ahead) with no amount
  (e.g. "두 시간 운동했어") is not a goal: do not call create_goal unless the user states
  a goal to pursue (목표, ~하기로 했어, 매일/매주 ~할래). A sentence that names an
  upcoming day or clock time is a plan, not a report — even if it ends with a noun
  like 끝·마감·시작 (e.g. "목요일 밤 10시 과제 마감" → add_calendar).
- Short statements of the user's OWN upcoming plans are still events and must be
  recorded with add_calendar, even without a verb (e.g. "일요일에 캠핑", "모레 저녁 약속").
- "할 일에 추가" / "할 일로 넣어줘" / "투두" means add_task. A to-do needs no due date —
  do not ask for one.
- Any natural-language reply to the user, including question_ko, MUST be written in Korean.
- """ + KOREAN_POLITE_RULE + """
  """ + KOREAN_EXTRACTED_VALUES_NOTE + """
"""


# 가리키는 대상 없는 대명사만 있는 goal_hint — '그거 다음 주로 미뤄줘'.
_BARE_REFERENT = re.compile(
    r"^\s*(그거|그것|그건|이거|이것|이건|저거|저것|그|이|저)?\s*(목표|일정|거|것|계획|기록|내역)?\s*$"
)
# 함수 → 대상을 가리키는 인자. 고치기·지우기도 대상이 없으면 앱이 아무 기록이나 건드릴 수 있다.
_NEEDS_REFERENT = {
    "reschedule_goal": "goal_hint",
    "check_progress": "goal_hint",
    "edit_record": "target_hint",
    "delete_record": "target_hint",
}
_REFERENT_QUESTION = {
    "goal_hint": "어느 목표를 말씀하시는지 알려주세요.",
    "target_hint": "어떤 기록을 말씀하시는지 알려주세요.",
}


def guard_referent(functions_called: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """대상 없는 목표 호출만 되묻기로 바꾼다(같은 응답의 다른 호출은 그대로 둔다).

    비교 실험에서 '그거 다음 주로 미뤄줘'에 모델이 reschedule_goal 을 불렀다. 앱은
    대화 맥락을 넘기지 않으므로 '그거'가 무엇인지 서버도 앱도 모른다. 이때 목표를
    골라 미루면 문장에 없던 정보로 행동하는 것이다. 프롬프트 규칙과 별개로 코드가
    한 번 더 본다(LLM 은 고르고 코드는 검증한다).
    '커피 4500원 쓰고 그거 미뤄줘'처럼 다른 일이 섞이면 지출은 그대로 저장하고 미루기만
    묻는다 — 앱은 저장 문장과 되묻기 질문을 함께 보여 준다. 되묻기는 한 번만 넣는다.
    고치기·지우기(edit_record·delete_record)도 같다 — '그거 지워줘'의 '그거'를 고르면 문장에
    없던 기록을 지운다. 단 '방금 거 취소'(kind=last)는 앱이 아는 바로 앞 입력이 대상이고,
    날짜를 말한 '내일 일정 지워줘'는 앱이 그 날의 일정에서 찾거나 고르게 하므로 묻지 않는다.
    """
    out: List[Dict[str, Any]] = []
    asked = any(f.get("name") == "request_clarification" for f in functions_called)
    for f in functions_called:
        args = f.get("arguments") or {}
        field = _NEEDS_REFERENT.get(f.get("name") or "")
        hint = str(args.get(field) or "") if field else ""
        bare = field is not None and _BARE_REFERENT.match(hint) is not None
        if bare and field == "target_hint":
            bare = args.get("kind") != "last" and not str(args.get("target_date") or "").strip()
        if bare:
            if not asked:
                out.append(
                    {
                        "name": "request_clarification",
                        "arguments": {
                            "intent": f["name"],
                            "missing_fields": [field],
                            "question_ko": _REFERENT_QUESTION[field],
                        },
                    }
                )
                asked = True
            continue
        out.append(f)
    return out


# 무엇을 끝냈는지 말하지 않은 task_hint — '방금 끝냈어! 완료 처리 부탁해'.
_TASK_FILLER = re.compile(
    r"방금|아까|오늘|이미|그거|그것|이거|이것|저거|저것|할\s*일|태스크|작업|완료|처리|"
    r"끝낸|끝난|끝냈|다\s*한|했던|한\s*거|한\s*것|거|것|일|[그이저]\b"
)


def _bare_task_hint(hint: str) -> bool:
    rest = _TASK_FILLER.sub("", hint)
    return not re.sub(r"[\s.,!?~]", "", rest)


def guard_task_hint(functions_called: List[Dict[str, Any]], mode: str) -> List[Dict[str, Any]]:
    """대상 없는 complete_task 를 막는다.

    complete_task 는 힌트로 태스크를 찾아 닫는다. 힌트가 비면 앱은 오늘 예정된 아무
    태스크나 닫을 수 있다(파괴적 오작동). 10-03 재평가에서 '새 목표 + 오늘 분 완료'
    규칙을 넣은 뒤 '방금 끝냈어! 완료 처리 부탁해'에 모델이 두 번 다 complete_task 를
    불렀다. 입력바(coach)에서는 되묻기로 바꾸고, 일기(diary)는 묻지 않는 모드라 그
    호출만 버린다.
    """
    bare = [
        f for f in functions_called
        if f.get("name") == "complete_task"
        and _bare_task_hint(str((f.get("arguments") or {}).get("task_hint") or ""))
    ]
    if not bare:
        return functions_called
    if mode == functions.DIARY:
        return [f for f in functions_called if f not in bare]
    rest = [f for f in functions_called if f not in bare]
    if rest:
        # 다른 일은 그대로 하고, 완료 대상만 따로 묻지 않는다 — 한 응답에 되묻기와
        # 실행이 섞이면 앱이 되묻기 분기로 가서 나머지를 버린다. 대상 없는 완료만 뺀다.
        return rest
    return [
        {
            "name": "request_clarification",
            "arguments": {
                "intent": "complete_task",
                "missing_fields": ["task_hint"],
                "question_ko": "어떤 일을 끝내셨는지 알려주세요.",
            },
        }
    ]


# 일기 기분 어휘 — 앱의 오프라인 일기(diary_plan.dart 의 _moodLexicon)와 같은 사전·순서.
_MOOD_LEXICON = [
    (1, r"최악|우울|비참|슬펐|슬프|절망"),
    (5, r"최고|신났|신난|행복|너무 좋|완벽"),
    (2, r"힘들|지쳤|지친|피곤|짜증|속상|스트레스|별로"),
    (4, r"좋았|좋다|뿌듯|괜찮았|즐거|기뻤|기쁘|만족|상쾌"),
    (3, r"그저 그|무난|평범|그냥 그"),
]
_SEGMENT_SPLIT = re.compile(r",\s*|(?<=고)\s+|\.\s+")
_ADVERB_TAIL = re.compile(r"\s*(좀|너무|진짜|정말|조금|많이|기분)\s*$")
# 기분 말에 붙은 부정 — '별로 안 썼다'(별로가 부정 부사), '안 좋았다', '행복하지 않았다',
# '스트레스 없이'. 기분의 반대이거나 기분 말이 아니므로 사전으로 채우지 않는다.
_NEG_BEFORE = re.compile(r"(?:^|\s)(안|못)\s*$")
_NEG_AFTER = re.compile(r"^(\S*지)?\s*(안|않|못|없)")


def _negated(text: str, m: re.Match) -> bool:
    return bool(_NEG_BEFORE.search(text[: m.start()]) or _NEG_AFTER.match(text[m.end():]))


def backfill_diary_mood(
    functions_called: List[Dict[str, Any]], text: str, mode: str
) -> List[Dict[str, Any]]:
    """일기에 기분 표현이 분명한데 모델이 record_mood 를 빠뜨리면 사전으로 채운다.

    '오늘 카페에서 라떼 5500원, 기분 최고'에서 모델이 지출만 내는 일이 10-06 프리즈 회귀의
    두 번 실행에서 모두 나왔다(10-03 에는 통과). 프롬프트 규칙은 그대로 두고, 앱의 오프라인
    일기와 같은 사전으로 결정적으로 받친다. 모델이 이미 record_mood 를 냈으면 건드리지 않는다.
    """
    if mode != functions.DIARY:
        return functions_called
    if any(f.get("name") == "record_mood" for f in functions_called):
        return functions_called
    for level, pattern in _MOOD_LEXICON:
        m = next((x for x in re.finditer(pattern, text) if not _negated(text, x)), None)
        if not m:
            continue
        seg = next(
            (s for s in _SEGMENT_SPLIT.split(text) if m.group(0) in s), text
        )
        note = _ADVERB_TAIL.sub("", seg[: seg.find(m.group(0))]).strip()
        return functions_called + [
            {
                "name": "record_mood",
                "arguments": {"level": level, "note": note or m.group(0)},
            }
        ]
    return functions_called


EDIT_RULES = """
CHANGING OR REMOVING SAVED RECORDS (edit_record / delete_record):
- Use edit_record / delete_record ONLY when the user changes or removes something that is
  ALREADY saved: "치과 4시로 옮겨줘", "내일 회의 모레로 미뤄줘", "점심값 9천원 아니고 8천원이야",
  "금요일 회식 지워줘", "7시 알람 꺼줘". Words like 옮겨·미뤄·당겨·늦춰·바꿔·고쳐·수정·변경·
  아니고 mean edit; 지워·삭제·취소·빼·꺼 mean delete.
- A sentence that asks to CREATE something ("잡아줘", "넣어줘", "추가해줘", "기록해줘",
  "맞춰줘", "등록해줘") is an add_* call even when it names a time — never edit_record.
- kind: event (일정), expense (지출), income (수입), alarm (알람).
- target_hint = the user's words that identify the saved record: its title, merchant or alarm
  name, plus its OLD time or OLD amount if said ("점심값 9천원 아니고 8천원이야" →
  target_hint "점심값 9천원", new_amount 8000; "7시 알람 6시 반으로" → target_hint "7시 알람",
  new_time "6시 반"). The record's OLD date words go in target_date ("내일 회의" → "내일").
- Copy dates and times EXACTLY AS WRITTEN: new_date "모레", new_time "4시", target_date "금요일".
  Do NOT convert them to YYYY-MM-DD or HH:MM and do not add 오전/오후 the user did not say —
  the app computes them against the saved record (it keeps the event's length).
- Only an interval ("하루 미뤄줘", "30분 당겨줘", "1시간 늦춰줘") → shift with the words as written.
- Undo of the previous input ("방금 거 취소", "방금 거 지워줘", "방금 한 거 되돌려줘") →
  delete_record(kind="last", target_hint="방금 거"). Do not guess a kind for it.
- If the saved record is named only by a pronoun ("그거 지워줘") → request_clarification.
"""


DIARY_RULES = """
DIARY MODE — the input is a one-line diary entry about the user's day, not a command.
Extract EVERY distinct fact it contains, each as its own call, in the order written:
- Money already spent or received today (or on the day mentioned) → add_expense / add_income.
  "점심에 김밥 4천원" → add_expense(amount=4000, merchant/category from the words).
- Something the user finished or did that could be a planned task ("헬스 다녀왔다",
  "영어 단어 외웠다", "보고서 끝냈다") → complete_task(task_hint=<the activity noun>).
  The app ignores the call if no matching task exists, so call it for clear completions.
- A future plan with a date or time ("내일 3시 회의", "금요일에 치과") → add_calendar,
  following the date/time rules above. Never turn past events into calendar entries.
  The title is the plan as written, including words like 준비·발표·마감
  ("내일 9시 회의 준비" → title "회의 준비", not "회의").
  The AM/PM rules above apply unchanged: a 7–11시 hour with no cue on a future date
  is PM with ampm_inferred=1 ("내일 9시 회의 준비" → time "21:00", ampm_inferred=1);
  the app offers a one-tap fix to 오전. Words like 회의·준비 are NOT morning cues.
- The mood of the day if a feeling is expressed ("힘들다", "뿌듯했다", "최고였다")
  → record_mood(level 1~5, note = the reason phrase from the diary). At most ONE record_mood.
Never invent amounts, times or dates. Skip anything you are unsure of — do NOT ask questions.
Do not store the diary text itself anywhere.
"""


def build_parse_prompt(
    text: str,
    *,
    context_tab: str = "home",
    mode: str = "coach",
    user_notes: List[str] | None = None,
    correcting: str | None = None,
) -> str:
    """모델에 보내는 사용자 쪽 프롬프트.

    - user_notes: 사용자가 '근거 보기'에서 알려 준 자기 습관·규칙(11-26). 문장에 없는 값
      (평소 시각·길이·분류 등)을 채울 때만 참고하고, 문장과 다르면 문장을 따른다.
    - correcting: 방금 저장한 문장. 이번 입력은 그 해석을 고치는 말이다 — 고칠 것이 있으면
      edit_record·delete_record 로 그 기록만 고치고, 습관만 말했으면 아무 함수도 부르지 않는다.
    """
    lines = [f"Context tab: {context_tab}", f"Mode: {mode}"]
    if user_notes:
        lines.append(
            "Things the user told you about their own routine and preferences "
            "(use them only to fill details the input leaves out; if the input "
            "says otherwise, follow the input):"
        )
        lines.extend(f"- {n}" for n in user_notes)
    if correcting:
        lines.append(
            f"The user just saved this input: {correcting}\n"
            "The next message corrects how it was understood. If it changes a "
            "value of what was saved, fix only those records with edit_record "
            "(or delete_record). Never create new records. If it only describes "
            "a habit or preference, call no function."
        )
    lines.append(f"User input: {text}")
    return "\n".join(lines)


class LLMService:
    @staticmethod
    def resolve_now(now: str | None) -> str:
        """앱이 보낸 기기 시각(HH:MM)을 우선하고, 없거나 깨졌으면 한국 시각."""
        if now and re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", now):
            return now
        return datetime.now(ZoneInfo("Asia/Seoul")).strftime("%H:%M")

    def __init__(self, api_key: str | None = None):
        self.client = make_client(api_key)

    @staticmethod
    def resolve_today(today: str | None) -> date:
        """앱이 보낸 기기 날짜를 우선하고, 없거나 깨졌으면 서버 날짜."""
        if today:
            try:
                return date.fromisoformat(today)
            except ValueError:
                pass
        return date.today()

    @staticmethod
    def system_prompt(today: date, mode: str = "coach", now: str = "09:00") -> str:
        base = SYSTEM_PROMPT.format(
            today=today.isoformat(), weekday=today.strftime("%A"), now=now
        )
        # 일기 모드에는 고치기·지우기 함수가 없으니 그 규칙도 넣지 않는다.
        return base + (DIARY_RULES if mode == functions.DIARY else EDIT_RULES)

    def _config(
        self, mode: str, offline: bool, today: date, now: str = "09:00"
    ) -> types.GenerateContentConfig:
        return function_calling_config(
            system_instruction=self.system_prompt(today, mode, now),
            tools=[functions.get_tool(mode, offline=offline)],
            temperature=0,
        )

    async def _generate(
        self, prompt: str, mode: str, offline: bool, today: date, now: str = "09:00"
    ):
        # 라우팅·폴백·계량은 단일 관문(call_llm)이 처리한다.
        return await call_llm(
            feature="parse",
            contents=prompt,
            config=self._config(mode, offline, today, now),
            client=self.client,
        )

    async def call_function(
        self,
        text: str,
        context_tab: str = "home",
        mode: str = "coach",
        offline: bool = False,
        today: str | None = None,
        now: str | None = None,
        user_notes: List[str] | None = None,
        correcting: str | None = None,
    ) -> Dict[str, Any]:
        if correcting:
            mode = functions.CORRECT
        prompt = build_parse_prompt(
            text,
            context_tab=context_tab,
            mode=mode,
            user_notes=user_notes or [],
            correcting=correcting,
        )

        response = await self._generate(
            prompt, mode, offline, self.resolve_today(today), self.resolve_now(now)
        )

        functions_called: List[Dict[str, Any]] = extract_function_calls(response)
        functions_called = guard_referent(functions_called)
        functions_called = guard_task_hint(functions_called, mode)
        functions_called = backfill_diary_mood(functions_called, text, mode)

        # 되묻기 분기: request_clarification 이 호출되면 질문을 그대로 노출.
        clarification = next(
            (f for f in functions_called if f["name"] == "request_clarification"), None
        )
        if clarification:
            return {
                "functions_called": functions_called,
                "message": clarification["arguments"].get("question_ko", "조금 더 자세히 알려주세요."),
                "needs_clarification": True,
            }

        # 앱은 저장된 값으로 결과 문장을 만들고 이 일반 문구는 쓰지 않는다(앱 말투 해요체에 맞춤).
        if functions_called:
            message = DONE_MESSAGE
        else:
            # 텍스트 파트가 없으면 response.text 접근이 예외를 던질 수 있어 방어.
            try:
                message = (response.text or DONE_MESSAGE) if response.candidates else DONE_MESSAGE
            except Exception:  # noqa: BLE001
                message = DONE_MESSAGE

        return {
            "functions_called": functions_called,
            "message": message,
            "needs_clarification": False,
        }
