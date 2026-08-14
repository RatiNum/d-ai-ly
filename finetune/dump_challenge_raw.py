# -*- coding: utf-8 -*-
"""dump_challenge_raw.py — 도전 세트 원시 모델 출력 덤프(후처리 정책 오프라인 실험용).

challenge_eval.py 는 채점까지 한 번에 하므로, 후처리(절 분할 재시도 채택 규칙 등)를
바꿔 볼 때마다 GPU 추론을 다시 돌려야 한다. 정책만 바꾸는 실험은 모델 출력이 동일하니
낭비다. 이 스크립트는 케이스별로

  - 전체 문장에 대한 생성 텍스트
  - action_clauses 로 쪼갠 각 절에 대한 생성 텍스트

를 한 번만 뽑아 JSON 으로 저장한다. 이후 replay_policy.py 가 CPU 만으로 임의의
후처리 정책을 재적용해 채점할 수 있다.

사용: python dump_challenge_raw.py <model_dir> [challenge.jsonl] [out.json]
"""
import json
import sys

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

from challenge_eval import TODAY, action_clauses
from gen_dataset import TOOLS


def main():
    model_dir = sys.argv[1]
    path = sys.argv[2] if len(sys.argv) > 2 else "data/challenge.jsonl"
    out_path = sys.argv[3] if len(sys.argv) > 3 else "data/challenge_raw.json"

    tokenizer = AutoTokenizer.from_pretrained(model_dir)
    model = AutoModelForCausalLM.from_pretrained(
        model_dir, torch_dtype=torch.bfloat16, attn_implementation="eager"
    ).to("cuda")
    model.eval()

    def gen_text(text):
        """challenge_eval.gen_calls 와 동일한 프롬프트·디코딩(파싱 전 원문 반환)."""
        prompt = tokenizer.apply_chat_template(
            [{"role": "user", "content": f"Today is {TODAY.isoformat()}. {text}"}],
            tools=TOOLS,
            add_generation_prompt=True,
            tokenize=False,
            enable_thinking=False,
        )
        inputs = tokenizer(prompt, return_tensors="pt").to("cuda")
        with torch.no_grad():
            out = model.generate(
                **inputs, max_new_tokens=256, do_sample=False,
                pad_token_id=tokenizer.eos_token_id,
            )
        return tokenizer.decode(
            out[0][inputs["input_ids"].shape[1]:], skip_special_tokens=False
        )

    rows = [json.loads(l) for l in open(path, encoding="utf-8")]
    dumped = []
    for i, r in enumerate(rows):
        text = r["input"]
        clauses = action_clauses(text)
        dumped.append({
            "input": text,
            "category": r["category"],
            "expected": r["expected"],
            "whole_raw": gen_text(text),
            # 절이 1개면 전체 문장과 같아 재시도 경로가 의미 없지만, 정책 실험이
            # 자유롭도록 항상 채워 둔다(비용은 케이스당 수 초).
            "clauses": [{"text": c, "raw": gen_text(c)} for c in clauses],
        })
        print(f"  [{i + 1}/{len(rows)}] {text[:34]}… 절 {len(clauses)}개", flush=True)

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump({"model_dir": model_dir, "cases": dumped}, f, ensure_ascii=False, indent=1)
    print(f"\n저장: {out_path} ({len(dumped)}케이스)")


if __name__ == "__main__":
    main()
