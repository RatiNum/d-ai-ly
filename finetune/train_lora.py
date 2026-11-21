# -*- coding: utf-8 -*-
"""train_lora.py — FunctionGemma 270M 한국어 BASIC 4함수 LoRA SFT.

베이스: Kaggle google/functiongemma/transformers/functiongemma-270m-it
포맷: tokenizer.apply_chat_template(messages, tools=...) — 공식 템플릿 그대로.
출력: out/adapter (LoRA), out/merged (병합 fp16/bf16 — 변환·평가용)
"""
import json
import os

import kagglehub
import torch
from datasets import load_dataset
from peft import LoraConfig, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer
from trl import SFTConfig, SFTTrainer

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")


def main():
    model_dir = kagglehub.model_download(
        "google/functiongemma/transformers/functiongemma-270m-it"
    )
    print("model_dir:", model_dir)

    tokenizer = AutoTokenizer.from_pretrained(model_dir)
    model = AutoModelForCausalLM.from_pretrained(
        model_dir,
        torch_dtype=torch.bfloat16,
        attn_implementation="eager",
    ).to("cuda")

    def to_prompt_completion(ex):
        full = tokenizer.apply_chat_template(
            ex["messages"], tools=ex["tools"], tokenize=False
        )
        prompt = tokenizer.apply_chat_template(
            ex["messages"][:1],
            tools=ex["tools"],
            tokenize=False,
            add_generation_prompt=True,
        )
        assert full.startswith(prompt), "template prefix mismatch"
        return {"prompt": prompt, "completion": full[len(prompt):]}

    train_files = [os.path.join(HERE, "data", "train.jsonl")]
    para = os.path.join(HERE, "data", "train_para.jsonl")
    if os.path.exists(para):  # 페르소나 패러프레이즈 증강분(라벨 상속)
        train_files.append(para)
    amount = os.path.join(HERE, "data", "train_amount.jsonl")
    if os.path.exists(amount):  # 압축 금액 표적 슬라이스(gen_amount_aug.py)
        train_files.append(amount)
    direction = os.path.join(HERE, "data", "train_direction.jsonl")
    if os.path.exists(direction):  # 수입/지출 방향 슬라이스(gen_direction_aug.py)
        train_files.append(direction)
    noisy = os.path.join(HERE, "data", "train_noisy.jsonl")
    if os.path.exists(noisy):  # 지저분한 입력 7유형 증강(noise_aug.py, 라벨 상속)
        train_files.append(noisy)
    exhibit = os.path.join(HERE, "data", "train_exhibit.jsonl")
    if os.path.exists(exhibit):  # 전시 관람객 입력(import_exhibit.py, 사람이 검토한 정답)
        train_files.append(exhibit)
    ds = load_dataset(
        "json",
        data_files={
            "train": train_files,
            "eval": os.path.join(HERE, "data", "eval.jsonl"),
        },
    )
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
        output_dir=os.path.join(OUT, "ckpt"),
        per_device_train_batch_size=8,
        gradient_accumulation_steps=2,
        num_train_epochs=3,
        learning_rate=2e-4,
        lr_scheduler_type="cosine",
        warmup_ratio=0.05,
        logging_steps=20,
        save_strategy="no",
        bf16=True,
        max_length=640,
        report_to=[],
        # 프롬프트(선언부) 토큰은 손실에서 제외 — declaration: 문법 누출 방지.
        completion_only_loss=True,
    )
    trainer = SFTTrainer(
        model=model,
        args=args,
        train_dataset=train,
        processing_class=tokenizer,
    )
    trainer.train()

    adapter_dir = os.path.join(OUT, "adapter")
    trainer.model.save_pretrained(adapter_dir)
    print("adapter saved:", adapter_dir)

    merged = trainer.model.merge_and_unload()
    merged_dir = os.path.join(OUT, "merged")
    merged.save_pretrained(merged_dir)
    tokenizer.save_pretrained(merged_dir)
    print("merged saved:", merged_dir)

    with open(os.path.join(OUT, "base_dir.json"), "w", encoding="utf-8") as f:
        json.dump({"base_model_dir": model_dir}, f)


if __name__ == "__main__":
    main()
