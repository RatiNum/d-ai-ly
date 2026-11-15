"""
chat_service.py — 대화(카톡·DM 스크린샷, 붙여 넣은 대화) → 일정·지출 후보.

입력창(/parse)은 사용자가 직접 한 말을 읽는다. 대화는 다르다. 여러 사람이 말하고, 제안이
오가다 바뀌거나 거절되고, 남이 쓴 돈 이야기도 섞인다. 그래서 대화 전용 프롬프트와 함수
두 개를 따로 둔다.

  chat_event — 최종으로 합의된 약속 하나
  chat_money — 사용자(나)가 내거나 보낸 돈, 또는 사용자에게 들어온 돈

두 함수 모두 근거 메시지 번호(evidence)와 날짜를 가리키는 말 그대로(date_phrase)를 함께
돌려준다. 앱은 모델이 계산한 날짜를 믿지 않고, 그 말을 근거 메시지가 오간 날 기준으로 다시
계산하며, 근거 메시지에 없는 시각과 금액은 지운다(app/lib/features/chat/data/chat_plan.dart).
"""
from datetime import date
from typing import Any, Dict, List, Optional

from google.genai import types

from services.llm_call import call_llm
from services.llm_common import (
    KOREAN_EXTRACTED_VALUES_NOTE,
    KOREAN_POLITE_RULE,
    extract_function_calls,
    function_calling_config,
    make_client,
)

_T = types.Type

_EVIDENCE = types.Schema(
    type=_T.ARRAY,
    items=types.Schema(type=_T.INTEGER),
    description="근거 메시지 번호들(대화 줄 앞의 [번호]). 합의·결제를 말한 메시지를 모두 넣는다. 필수.",
)
_DATE_PHRASE = types.Schema(
    type=_T.STRING,
    description=(
        "날짜를 가리키는 말을 대화에 적힌 그대로 (예: '토요일', '다음 주 금요일', '11월 20일', "
        "'내일'). 대화에 날짜를 가리키는 말이 없으면 빈 문자열."
    ),
)
_DATE = types.Schema(
    type=_T.STRING,
    description="날짜 YYYY-MM-DD. 상대 표현은 그 말이 나온 메시지의 날짜 기준으로 환산한다.",
)

CHAT_EVENT = types.FunctionDeclaration(
    name="chat_event",
    description="대화에서 최종으로 합의된 약속·일정 하나를 캘린더 후보로 낸다.",
    parameters=types.Schema(
        type=_T.OBJECT,
        properties={
            "title": types.Schema(
                type=_T.STRING,
                description="일정 제목. 짧게, 대화에 나온 말로 (예: '강남 저녁', '민지 생일 파티').",
            ),
            "date_phrase": _DATE_PHRASE,
            "date": _DATE,
            "time": types.Schema(
                type=_T.STRING,
                description=(
                    "합의된 시각 HH:MM 24시간제. 대화 본문에 시각이 적혀 있을 때만. "
                    "메시지를 보낸 시각(줄 머리의 시각)은 약속 시각이 아니다."
                ),
            ),
            "evidence": _EVIDENCE,
        },
        required=["title", "date_phrase", "evidence"],
    ),
)

CHAT_MONEY = types.FunctionDeclaration(
    name="chat_money",
    description="대화에서 사용자(나)가 내거나 보낸 돈, 또는 사용자가 받은 돈 하나를 가계부 후보로 낸다.",
    parameters=types.Schema(
        type=_T.OBJECT,
        properties={
            "kind": types.Schema(
                type=_T.STRING,
                enum=["expense", "income"],
                description="expense = 내가 낸 돈·보낸 돈, income = 내가 받은 돈.",
            ),
            "amount": types.Schema(
                type=_T.NUMBER,
                description="금액(원). 숫자만. 대화에 적힌 금액이어야 한다. 나눠 내면 내 몫.",
            ),
            "title": types.Schema(
                type=_T.STRING,
                description="무엇에 쓴 돈인지 짧게 (예: '저녁 더치페이', '콘서트 티켓').",
            ),
            "category": types.Schema(
                type=_T.STRING,
                description="분류 (예: 식비, 카페, 교통, 쇼핑, 문화, 생활, 용돈).",
            ),
            "date_phrase": _DATE_PHRASE,
            "date": _DATE,
            "evidence": _EVIDENCE,
        },
        required=["kind", "amount", "title", "evidence"],
    ),
)

CHAT_TOOL = types.Tool(function_declarations=[CHAT_EVENT, CHAT_MONEY])

CHAT_SYSTEM = """You are D-AI-LY's chat reader. The user pasted or screenshotted a messenger
conversation (KakaoTalk, Instagram DM, SMS). Each line is one message:
  [number] speaker · date time: text
"나" is the user. "상대 A", "상대 B" are other people. "?" means the speaker is unknown.
The date/time at the head of a line is when the message was SENT, not an appointment time.
Today is {today} ({weekday}).

Find only what the user would want in their own calendar and money book:

chat_event — an appointment that was finally AGREED.
- Agreed means the other side accepted ("좋아", "콜", "ㅇㅋ", "그래", "그때 봐") or the user
  confirmed it. A proposal nobody accepted is NOT an event.
- If the plan changed ("토요일 어때?" → "토요일은 안 돼, 일요일은?" → "ㅇㅋ"), output only the final
  version once. A plan that was cancelled is nothing.
- One event per distinct appointment. Never output the same appointment twice.
- date_phrase: copy the words that name the day exactly as written. date: resolve that phrase
  against the date of the message where it was said (NOT today), Korean weeks run Mon–Sun.
- time: only a clock time written in a message body ("7시", "저녁 7시 반" → 19:30). Times without
  오전/오후 that are 1–6 are afternoon unless the chat says otherwise. Never use the sending time
  at the head of a line. No clock time agreed → omit time.

chat_money — money with an explicit amount written in the chat.
- expense: money the user (나) paid, sent, or agreed to pay ("내가 낼게 3만원", "15,000원 보냈어"
  said by 나, or 나 agreeing to "1인당 12,000원씩 보내줘"). For a split bill use the user's share.
- income: money sent TO the user ("방금 15,000원 보냈어" said by 상대 to 나).
- Money other people spent for themselves, prices merely mentioned, and amounts nobody paid
  are NOT money records.

evidence: the message numbers that state the agreement or the payment (include the accepting
message). Always give at least one.
Ignore links, ads, system messages ("사진", "이모티콘", "삭제된 메시지"), and read receipts.
If nothing qualifies, call nothing and reply with one short Korean sentence.
""" + KOREAN_POLITE_RULE + "\n" + KOREAN_EXTRACTED_VALUES_NOTE

_WEEKDAYS_KO = "월화수목금토일"


def _weekday_ko(ymd: Optional[str]) -> str:
    try:
        return _WEEKDAYS_KO[date.fromisoformat(ymd).weekday()] if ymd else ""
    except ValueError:
        return ""


def render_transcript(messages: List[Dict[str, Any]]) -> str:
    """메시지 목록 → 모델이 읽는 대화 줄. 이름은 없고 '나'·'상대 A' 꼬리표만 쓴다."""
    lines = []
    for m in messages:
        who = m.get("who") or "unknown"
        if who == "me":
            speaker = "나"
        elif who == "other":
            speaker = f"상대 {m['tag']}" if m.get("tag") else "상대"
        else:
            speaker = "?"
        day = m.get("day")
        head = " ".join(
            p for p in [
                f"{day}({_weekday_ko(day)})" if day else "",
                m.get("time") or "",
            ] if p
        )
        text = " ".join(str(m.get("text", "")).split())
        lines.append(f"[{m['i']}] {speaker}" + (f" · {head}" if head else "") + f": {text}")
    return "\n".join(lines)


class ChatService:
    def __init__(self, api_key: Optional[str] = None):
        self.client = make_client(api_key)

    async def parse_chat(
        self, messages: List[Dict[str, Any]], today: Optional[str] = None
    ) -> Dict[str, Any]:
        try:
            day = date.fromisoformat(today) if today else date.today()
        except ValueError:
            day = date.today()
        config = function_calling_config(
            system_instruction=CHAT_SYSTEM.format(
                today=day.isoformat(), weekday=day.strftime("%A")
            ),
            tools=[CHAT_TOOL],
            temperature=0,
        )
        response = await call_llm(
            feature="chat_parse",
            contents=f"Conversation:\n{render_transcript(messages)}",
            config=config,
            client=self.client,
        )
        known = {m["i"] for m in messages}
        calls = []
        for c in extract_function_calls(response):
            if c["name"] not in ("chat_event", "chat_money"):
                continue
            args = c["arguments"]
            # 없는 메시지 번호는 근거가 아니다. 남는 근거가 없으면 앱이 확인할 수 없으니 버린다.
            ev = [int(x) for x in args.get("evidence") or [] if _is_int(x) and int(x) in known]
            if not ev:
                continue
            args["evidence"] = sorted(set(ev))
            calls.append(c)
        if calls:
            message = f"대화에서 기록할 것 {len(calls)}개를 찾았어요."
        else:
            message = (response.text or "").strip() or "대화에서 기록할 약속이나 돈을 찾지 못했어요."
        return {"functions_called": calls, "message": message}


def _is_int(x: Any) -> bool:
    try:
        int(x)
        return True
    except (TypeError, ValueError):
        return False
