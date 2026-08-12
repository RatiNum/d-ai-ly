# -*- coding: utf-8 -*-
"""paraphrase.py — Gemini 페르소나 패러프레이즈 증강.

원리: 템플릿 문장의 '표현'만 페르소나별 실사용 말투로 변환하고 라벨은 상속.
안전장치: 금액·시각·날짜 토큰이 글자 그대로 보존됐는지 검증 후 통과분만 채택.
출력: data/train_para.jsonl (train.jsonl 과 동일 스키마)
사용: python paraphrase.py [n_target=600] [n_neg=80]
"""
import json
import os
import random
import re
import sys
import time

from dotenv import load_dotenv
from google import genai

HERE = os.path.dirname(os.path.abspath(__file__))
load_dotenv(os.path.join(HERE, "..", "backend", ".env"))

client = genai.Client(api_key=os.environ["GEMINI_API_KEY"])
random.seed(20260811)

PERSONAS = [
    "20대 대학생이 친구에게 카톡 보내듯(ㅋㅋ, 초성, 축약어 사용)",
    "바쁜 30대 직장인이 이동 중에 급하게(명사형 축약, 조사 생략)",
    "정중한 존댓말을 쓰는 사용자(부드러운 요청형)",
    "무심하고 건조한 반말(짧고 퉁명스럽게)",
    "가끔 오타를 내는 사용자(받침 실수 1~2곳, 의미는 유지)",
    "말끝을 흐리며 망설이는 사용자(그... 아무튼, ~였나?)",
]

_CRIT_RES = [
    re.compile(r"\d[\d,]*\s*원"),
    re.compile(r"\d+\s*만(?:\s*\d+\s*천)?\s*원"),
    re.compile(r"\d+\s*천\s*원"),
    re.compile(r"만\s*[\d오]\S*원"),
    re.compile(r"\d{1,2}\s*시(?:\s*반|\s*\d{1,2}\s*분)?"),
    re.compile(r"\d{1,2}\s*월\s*\d{1,2}\s*일"),
]
_CRIT_WORDS = ["오늘", "내일", "모레", "어제", "그저께", "매일", "평일", "매월", "매달",
               "오전", "오후", "아침", "저녁", "밤", "낮"]


def critical_tokens(text):
    toks = set()
    for rx in _CRIT_RES:
        toks.update(m.group(0).replace(" ", "") for m in rx.finditer(text))
    for w in _CRIT_WORDS:
        if w in text:
            toks.add(w)
    return toks


def preserved(orig, para):
    p = para.replace(" ", "")
    return all(t.replace(" ", "") in p for t in critical_tokens(orig))


def strip_prefix(content):
    return content.split(". ", 1)


def call_gemini(batch):
    lines = "\n".join(f"{i+1}. [{p}] {t}" for i, (p, t) in enumerate(batch))
    prompt = f"""아래 한국어 문장들을 각 항목에 지정된 페르소나의 실제 말투로 자연스럽게 바꿔라.

절대 규칙:
- 금액(예: 4500원, 3만 5천원), 시각(예: 오후 3시 반), 날짜 표현(오늘/내일/모레/어제, N월 N일), 반복 표현(매일/평일/매월)은 **글자 그대로** 유지한다. 다른 표기로 바꾸지 마라.
- 문장의 의도(무엇을 해달라는지)와 정보는 그대로, 말투·어순·군더더기만 바꾼다.
- 각 문장당 1개 결과. JSON 배열만 출력: ["문장1", "문장2", ...]

{lines}"""
    # 2.5 세대 단종(2026-10) 대비 3.5 세대로 갱신 — 503 시 상위 폴백 패턴 유지.
    for model in ("gemini-3.5-flash-lite", "gemini-3.5-flash"):
        try:
            res = client.models.generate_content(
                model=model, contents=prompt,
                config={"temperature": 0.9, "response_mime_type": "application/json"},
            )
            out = json.loads(res.text)
            if isinstance(out, list) and len(out) == len(batch):
                return [str(x) for x in out]
        except Exception as e:  # noqa: BLE001
            print(f"  ({model} 실패: {str(e)[:80]})")
            time.sleep(1)
    return None


def main(n_target=600, n_neg=80):
    rows = [json.loads(l) for l in open(os.path.join(HERE, "data", "train.jsonl"), encoding="utf-8")]
    fn_rows = [r for r in rows if "tool_calls" in r["messages"][1]]
    neg_rows = [r for r in rows if "tool_calls" not in r["messages"][1]]
    picked = random.sample(fn_rows, min(n_target, len(fn_rows))) + \
        random.sample(neg_rows, min(n_neg, len(neg_rows)))

    out_rows, rejected = [], 0
    B = 20
    for i in range(0, len(picked), B):
        chunk = picked[i:i + B]
        batch = []
        for r in chunk:
            prefix, text = strip_prefix(r["messages"][0]["content"])
            batch.append((random.choice(PERSONAS), text))
        paras = call_gemini(batch)
        if paras is None:
            print(f"batch {i//B}: 전체 실패 — 건너뜀")
            continue
        for r, (_, orig), para in zip(chunk, batch, paras):
            para = para.strip()
            if not para or not preserved(orig, para):
                rejected += 1
                continue
            prefix, _ = strip_prefix(r["messages"][0]["content"])
            nr = json.loads(json.dumps(r, ensure_ascii=False))
            nr["messages"][0]["content"] = f"{prefix}. {para}"
            out_rows.append(nr)
        print(f"batch {i//B + 1}/{(len(picked)+B-1)//B}: 누적 {len(out_rows)} 채택 / {rejected} 반려")
        time.sleep(0.3)

    with open(os.path.join(HERE, "data", "train_para.jsonl"), "w", encoding="utf-8") as f:
        for r in out_rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(f"\n채택 {len(out_rows)} / 반려 {rejected} → data/train_para.jsonl")
    for r in out_rows[:5]:
        print(" 예:", r["messages"][0]["content"])


if __name__ == "__main__":
    main(*(int(a) for a in sys.argv[1:3]))
