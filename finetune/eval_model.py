# -*- coding: utf-8 -*-
"""eval_model.py — 홀드아웃 셋으로 함수선택·필수인자 정확도 측정.

사용: python eval_model.py <model_dir> [n]
채점: challenge_eval.score 재사용 —
  - name: 생성된 함수명 **멀티셋** == 기대 멀티셋
  - full: name 일치 + 기대 호출별 필수 인자 일치

주의(2026-08-15 교정): 이전 채점기는 `expected = tool_calls[0]` 만 정답으로 보고
"다른 함수명이 생성문에 등장하면 오답"으로 처리했다. 홀드아웃 165행 중 서로 다른
함수를 2개 호출하는 15행은 **정답을 내도 반드시 오답**이 되어, 달성 가능한 최대가
150/165 = 90.9% 로 못박혀 있었다. 실제로 v6·v7·v8 세 모델이 전부 150/165 =
90.9% 를 기록했다 — 회귀를 잡아내는 안전망이 아니라 포화된 상수였다.
교정 이후 절대 점수는 이전 판과 직접 비교할 수 없다(계측기 교정이지 회귀가 아님).
"""
import json
import sys

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

from challenge_eval import parse_calls, score

REQUIRED = {
    "add_calendar": ["title", "date"],
    "set_alarm": ["label", "time"],
    "add_expense": ["amount"],
    "add_income": ["amount"],
}
ALL_NAMES = list(REQUIRED)


def expected_calls(row):
    return [
        {"name": c["function"]["name"], "arguments": c["function"]["arguments"]}
        for c in row["messages"][1]["tool_calls"]
    ]


def main():
    model_dir = sys.argv[1]
    limit = int(sys.argv[2]) if len(sys.argv) > 2 else 10 ** 9

    tokenizer = AutoTokenizer.from_pretrained(model_dir)
    model = AutoModelForCausalLM.from_pretrained(
        model_dir, torch_dtype=torch.bfloat16, attn_implementation="eager"
    ).to("cuda")
    model.eval()

    rows = [
        r
        for r in (json.loads(l) for l in open("data/eval.jsonl", encoding="utf-8"))
        if "tool_calls" in r["messages"][1]  # 무호출(음성) 예시는 challenge 쪽에서 채점
    ][:limit]

    n = name_ok = args_ok = 0
    per_fn = {k: [0, 0] for k in ALL_NAMES}  # name_hit, total
    multi_n = multi_ok = 0
    fails = []
    for r in rows:
        exp = expected_calls(r)
        prompt = tokenizer.apply_chat_template(
            r["messages"][:1], tools=r["tools"], add_generation_prompt=True,
            tokenize=False,
            enable_thinking=False,  # Qwen3 계열 thinking 차단(타 템플릿은 무시)
        )
        inputs = tokenizer(prompt, return_tensors="pt").to("cuda")
        with torch.no_grad():
            out = model.generate(
                # 멀티 호출 정답행이 128 토큰을 넘길 수 있어 challenge 와 맞춘다.
                **inputs, max_new_tokens=256, do_sample=False,
                pad_token_id=tokenizer.eos_token_id,
            )
        gen = tokenizer.decode(
            out[0][inputs["input_ids"].shape[1]:], skip_special_tokens=False
        )

        got = parse_calls(gen)
        nm, fl = score(exp, got)

        n += 1
        # per_fn 은 첫 기대 호출 기준(행 단위 집계라 멀티행은 대표 함수로 계산).
        per_fn[exp[0]["name"]][1] += 1
        if nm:
            name_ok += 1
            per_fn[exp[0]["name"]][0] += 1
        if fl:
            args_ok += 1
        if len(exp) >= 2:
            multi_n += 1
            multi_ok += fl
        if not fl and len(fails) < 8:
            fails.append((
                r["messages"][0]["content"],
                json.dumps(exp, ensure_ascii=False),
                json.dumps(got, ensure_ascii=False),
                "NAME" if not nm else "ARGS",
            ))

    print(f"\n=== {model_dir} (n={n}) ===")
    print(f"function-name acc : {name_ok}/{n} = {name_ok / n:.1%}")
    print(f"name+required-args: {args_ok}/{n} = {args_ok / n:.1%}")
    if multi_n:
        print(f"  (그중 멀티 호출행: {multi_ok}/{multi_n} = {multi_ok / multi_n:.1%})")
    for k, (h, t) in per_fn.items():
        if t:
            print(f"  {k:13s}: {h}/{t}")
    if fails:
        print("\n--- sample failures ---")
        for u, e, g, kind in fails:
            print(f"[{kind}] {u}\n  기대: {e}\n  출력: {g}\n")


if __name__ == "__main__":
    main()
