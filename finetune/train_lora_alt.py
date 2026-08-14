# -*- coding: utf-8 -*-
"""train_lora_alt.py — 대체 베이스 모델(HF id) LoRA SFT (오프라인 후보 비교용).

train_lora.py 와 동일한 데이터·하이퍼파라미터로 다른 베이스(Qwen3 등)를 학습해
FunctionGemma 270M 과 공정 비교한다. 차이점:
  - 베이스를 HF 허브 id 로 받음 (kagglehub 불요)
  - Qwen3 계열의 thinking 을 템플릿 인자로 비활성(enable_thinking=False)
  - 어시스턴트 완료부가 프롬프트 접두와 어긋나면 즉시 중단(포맷 검증)

    python train_lora_alt.py Qwen/Qwen3-0.6B out/qwen06
"""
import os
import sys

import torch
from datasets import load_dataset
from peft import LoraConfig, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer
from trl import SFTConfig, SFTTrainer

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    base = sys.argv[1]
    out = os.path.join(HERE, sys.argv[2])

    tokenizer = AutoTokenizer.from_pretrained(base)
    model = AutoModelForCausalLM.from_pretrained(
        base, torch_dtype=torch.bfloat16, attn_implementation="eager"
    ).to("cuda")

    def to_prompt_completion(ex):
        # enable_thinking=False: Qwen3 는 기본 thinking 모델 — 함수 라우팅 용도는
        # 사고 블록 없이 즉답하도록 학습·서빙 모두 비활성으로 고정한다.
        # (Gemma 등 이 인자를 모르는 템플릿은 조용히 무시하므로 무해)
        full = tokenizer.apply_chat_template(
            ex["messages"], tools=ex["tools"], tokenize=False,
            enable_thinking=False,
        )
        prompt = tokenizer.apply_chat_template(
            ex["messages"][:1], tools=ex["tools"], tokenize=False,
            add_generation_prompt=True, enable_thinking=False,
        )
        assert full.startswith(prompt), (
            "template prefix mismatch:\nPROMPT<<<%s>>>\nFULL<<<%s>>>" % (prompt[-200:], full[:len(prompt) + 200][-400:])
        )
        return {"prompt": prompt, "completion": full[len(prompt):]}

    train_files = [os.path.join(HERE, "data", "train.jsonl")]
    for extra in ("train_para.jsonl", "train_amount.jsonl"):
        p = os.path.join(HERE, "data", extra)
        if os.path.exists(p):
            train_files.append(p)
    ds = load_dataset("json", data_files={"train": train_files})
    train = ds["train"].map(
        to_prompt_completion, remove_columns=ds["train"].column_names
    )
    print("sample completion:\n", train[0]["completion"][:300])

    peft_cfg = LoraConfig(
        r=16,
        lora_alpha=32,
        lora_dropout=0.05,
        bias="none",
        task_type="CAUSAL_LM",
        target_modules=[
            "q_proj", "k_proj", "v_proj", "o_proj",
            "gate_proj", "up_proj", "down_proj",
        ],
    )
    model = get_peft_model(model, peft_cfg)
    model.print_trainable_parameters()

    args = SFTConfig(
        output_dir=os.path.join(out, "ckpt"),
        # 0.6B+ 는 270M 보다 크므로 배치를 절반으로(유효 배치 16 유지).
        per_device_train_batch_size=4,
        gradient_accumulation_steps=4,
        num_train_epochs=3,
        learning_rate=2e-4,
        lr_scheduler_type="cosine",
        warmup_ratio=0.05,
        logging_steps=20,
        save_strategy="no",
        bf16=True,
        # Qwen 템플릿은 tools JSON 이 장황해 프롬프트가 길다 — 여유 확보.
        max_length=1024,
        report_to=[],
        completion_only_loss=True,
    )
    trainer = SFTTrainer(
        model=model, args=args, train_dataset=train, processing_class=tokenizer
    )
    trainer.train()

    merged = trainer.model.merge_and_unload()
    merged_dir = os.path.join(out, "merged")
    merged.save_pretrained(merged_dir)
    tokenizer.save_pretrained(merged_dir)
    print("merged saved:", merged_dir)


if __name__ == "__main__":
    main()
