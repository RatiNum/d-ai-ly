# FunctionGemma 270M 한국어 파인튜닝 파이프라인

앱의 오프라인 폴백용 온디바이스 모델을 만드는 전 과정. 로컬 RTX 5070 Ti(16GB)로
학습하고 WSL 에서 `.litertlm` 으로 변환해 GitHub Release 로 배포한다(Colab 불필요).

## 환경

- Windows: `uv venv .venv`(Python 3.12) + torch 2.11 cu128(Blackwell) + TRL/PEFT/transformers
- 베이스 모델: Kaggle `google/functiongemma/transformers/functiongemma-270m-it`
  (라이선스 동의 후 kagglehub — Gemma Terms of Use 적용, 루트 THIRD_PARTY_NOTICES.md 참조)
- 변환: WSL Ubuntu + `litert-torch`(구 ai-edge-torch 가 개명됨 — **구 패키지는 세그폴트**),
  `~/fgconv/bin/python`
- 증강: `backend/.env` 의 `GEMINI_API_KEY` 사용(flash-lite, 503 시 flash 폴백)

## 재현 절차 (순서대로)

```powershell
cd C:\D-AI-LY\finetune
.venv\Scripts\activate

# 1) 데이터 합성 — 한국어 슬롯 템플릿(BASIC 4함수·무호출 120·월말 롤오버), seed 고정
python gen_dataset.py                # data/train.jsonl · eval 홀드아웃

# 2) (선택) 페르소나 패러프레이즈 증강 — 6종 말투, 금액·시각·날짜 토큰 보존 검증
python paraphrase.py                 # data/train_para.jsonl (train_lora 가 자동 병합)

# 3) LoRA 학습 — r16, completion_only_loss=True(프롬프트 손실 제외), ~3.5분
python train_lora.py                 # out/adapter + out/merged

# 4) 평가 — 표준 홀드아웃 + 도전 52케이스(시스템 보정 포함 채점)
python eval_model.py out/merged
python challenge_eval.py out/merged  # data/challenge.jsonl (git 커밋 — 회귀 기준)

# 5) .litertlm 변환 (WSL에서)
wsl ~/fgconv/bin/python convert_litertlm.py   # out/litertlm/*.litertlm (q8, ekv1024)

# 6) 온디바이스 검증 — 앱 FG_SMOKE/FG_EVAL 훅(app/README.md 참조)
#    실배포 q8 채점: python score_device_eval.py device_eval.log
```

## 서빙 일치 3원칙 (학습·앱 불일치가 성능을 죽인다)

1. 프롬프트에 `Today is YYYY-MM-DD.` 접두(앱 function_gemma_llm.dart 와 동일)
2. Tool 스키마는 앱 정의와 1:1
3. 공식 chat_template(apply_chat_template + tools)로 포맷

## 결과 기록 (시스템 고정 채점)

| 지표 | v1 fp16 | v1 q8 실측 | v2 fp16 | v2 q8 실측 |
|---|---|---|---|---|
| 표준 홀드아웃 | 90.9% | — | 90.9% | — |
| 도전 name / full | 80.8 / 63.5 | 67.3 / 48.1 | 80.8 / 65.4 | **69.2 / 57.7** |
| 범위 밖(무호출) | 100% | 100% | 100% | **100%** |
| 방해 name / full | 72.7 / 63.6 | 45 / 36 | 72.7 / 63.6 | **73 / 64** |

- **v2 = 금액 코드 보정(korean_datetime.extractKoreanAmount) + 압축 금액 균형 증강**
  (gen_amount_aug.py: 표적 60 + 반례 40). 단방향 160개(v6)는 돈 함수 편향으로 도전
  name 73.1%까지 회귀해 기각 — **반례 없는 표적 증강은 위험**이 재확인된 교훈.
- v2 q8 실측(2026-08-11): 실배포 .litertlm 기준 **full +9.6pt·방해 +28pt** 개선,
  무호출 100% 유지. 멀티 name 은 62→44% 하락(양자화가 멀티에 최다 타격 — 온라인
  기본 경로가 담당). 실패 상세: challenge_q8_device_v2.txt (v1: challenge_q8_device.txt)
- 배포: `RatiNum/d-ai-ly-models` 릴리스 `functiongemma-ko-v2` (앱 기본 URL)

- 베이스라인(파인튜닝 전, 한국어): 함수선택 34% — add_calendar 편향
- 날짜 산술(월말/연말 롤오버)은 모델이 아닌 앱 코드(korean_datetime.dart)가 보정
- 교훈: 데이터 추가는 공짜가 아님 — 모호 압축 금액 표기 추가가 전반 회귀를 유발해 제외.
  모델·시스템(절 분할·보정)은 함께 고정해 평가할 것

## 산출물·배포

- `out/merged`(fp16, 평가용) · `out/litertlm/functiongemma-ko_q8_ekv1024.litertlm`(284MB, 배포본)
- 배포: 공개 저장소 `RatiNum/d-ai-ly-models` 릴리스 `functiongemma-ko-v1`
  ("Built with Gemma" 고지 포함). 앱 기본 다운로드 URL 이 이 릴리스를 가리킨다.
- `data/` 는 challenge*.jsonl 만 git 포함(회귀 기준), 나머지는 재생성 가능이라 gitignore
