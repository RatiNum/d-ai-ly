# -*- coding: utf-8 -*-
"""eval_model.py — 홀드아웃 셋으로 함수선택·필수인자 정확도 측정.

사용: python eval_model.py <model_dir> [n]
채점(포맷 불가지론):
  - name: 생성 텍스트에 기대 함수명이 호출 문맥으로 등장하는가
  - args: 기대 필수 인자 '값'들이 생성 텍스트에 모두 등장하는가
    (amount 는 정수 문자열, date/time 은 리터럴 매칭)
"""
import json
import re
import sys

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

REQUIRED = {
    "add_calendar": ["title", "date"],
    "set_alarm": ["label", "time"],
    "add_expense": ["amount"],
    "add_income": ["amount"],
}
ALL_NAMES = list(REQUIRED)


def arg_repr(v):
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    return str(v)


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
    fails = []
    for r in rows:
        user_msg = r["messages"][:1]
        expected = r["messages"][1]["tool_calls"][0]["function"]
        prompt = tokenizer.apply_chat_template(
            user_msg, tools=r["tools"], add_generation_prompt=True,
            tokenize=False,
            enable_thinking=False,  # Qwen3 계열 thinking 차단(타 템플릿은 무시)
        )
        inputs = tokenizer(prompt, return_tensors="pt").to("cuda")
        with torch.no_grad():
            out = model.generate(
                **inputs, max_new_tokens=128, do_sample=False,
                pad_token_id=tokenizer.eos_token_id,
            )
        gen = tokenizer.decode(
            out[0][inputs["input_ids"].shape[1]:], skip_special_tokens=False
        )

        n += 1
        per_fn[expected["name"]][1] += 1
        # 함수명: 다른 함수명이 아닌 기대 함수명이 등장해야 함
        hit = expected["name"] in gen and not any(
            o in gen for o in ALL_NAMES if o != expected["name"]
        )
        if hit:
            name_ok += 1
            per_fn[expected["name"]][0] += 1
            req = REQUIRED[expected["name"]]
            vals = [arg_repr(expected["arguments"][k]) for k in req]
            if all(v in gen for v in vals):
                args_ok += 1
            elif len(fails) < 8:
                fails.append((r["messages"][0]["content"], gen[:160], "ARGS"))
        elif len(fails) < 8:
            fails.append((r["messages"][0]["content"], gen[:160], "NAME"))

    print(f"\n=== {model_dir} (n={n}) ===")
    print(f"function-name acc : {name_ok}/{n} = {name_ok / n:.1%}")
    print(f"name+required-args: {args_ok}/{n} = {args_ok / n:.1%}")
    for k, (h, t) in per_fn.items():
        if t:
            print(f"  {k:13s}: {h}/{t}")
    if fails:
        print("\n--- sample failures ---")
        for u, g, kind in fails:
            print(f"[{kind}] {u}\n  -> {g!r}\n")


if __name__ == "__main__":
    main()
