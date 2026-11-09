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

# 2b) (선택) 지저분한 입력 증강 — 띄어쓰기·두벌식 오타·줄임말·어순·한글 수사·받아쓰기·복합 7유형.
#     날짜·시각·금액이 같은 값으로 읽히는 변형만 채택하고(라벨 상속), 벤치마크
#     docs/experiments/noisy 의 문장은 원본·증강 모두 뺀다. 1·2 뒤, 3 앞에 돌린다.
python noise_aug.py --self-test      # 모델·GPU 없이 수 초(CI parity 잡에서도 돈다)
python noise_aug.py 1                # data/train_noisy.jsonl (train_lora 가 자동 병합)
#     패러프레이즈분까지 비틀려면: python noise_aug.py 1 --src data/train.jsonl data/train_para.jsonl

# 3) LoRA 학습 — r16, completion_only_loss=True(프롬프트 손실 제외), ~3.5분
python train_lora.py                 # out/adapter + out/merged

# 4) 평가 — 표준 홀드아웃 + 도전 52케이스(시스템 보정 포함 채점)
python eval_model.py out/merged
python challenge_eval.py out/merged  # data/challenge.jsonl (git 커밋 — 회귀 기준)
#    지저분한 입력 224문장(원문·정규화 전후): docs/experiments/noisy/README.md
#    (오프라인은 앱 test/tool/noisy_eval_test.dart, 온라인은 noisy_online_eval.py, 채점 noisy_score.py)

# 5) .litertlm 변환 (WSL에서)
wsl ~/fgconv/bin/python convert_litertlm.py   # out/litertlm/*.litertlm (q8, ekv1024)

# 6) 온디바이스 검증 — 앱 FG_SMOKE/FG_EVAL 훅(app/README.md 참조)
#    실배포 q8 채점: python score_device_eval.py device_eval.log
```

### 후처리 정책만 바꿔 볼 때는 추론을 다시 돌리지 말 것

절 분할 재시도 채택 규칙 같은 **후처리 정책** 실험은 모델 출력이 그대로이므로
GPU/기기 재실행이 낭비다. 원시 출력을 한 번 덤프해 두고 CPU 로 재적용한다
(정책 하나당 수 분 → 0.1초).

```powershell
# fp16: 케이스별 '전체 문장 생성문' + '절별 생성문' 덤프 → 정책 비교표
python dump_challenge_raw.py out/merged data/challenge.jsonl data/challenge_raw_v3.json
python replay_policy.py data/challenge_raw_v3.json          # 전 정책 비교
python replay_policy.py data/challenge_raw_v3.json fixed    # 한 정책 + 실패 전문

# q8 기기: FG_EVAL 훅이 calls(최종값) + whole/clauses(중간 산출)를 함께 남긴다
python replay_device_policy.py <fg_eval.log>
```

리플레이는 실제 추론과 일치함이 검증됐다 — `current` 정책이 커밋된 fp16
82.7/67.3 과 q8 71.2/57.7 을 소수점까지 재현한다. 새 정책을 채택하기 전에
반드시 이 재현성부터 확인할 것(하네스를 못 믿으면 실험 전부가 무의미하다).

### 채점기 ↔ 앱 미러 일치 (수치가 앱 실동작을 뜻하려면)

`challenge_eval.py` 의 보정·가드 함수는 앱 Dart 코드의 **손 옮김**이다. 조용히 갈라지면
아래 표는 앱이 실제로 내는 값이 아니게 되는데, 양쪽 단위 테스트는 각자 자기 구현만 보므로
그걸 잡지 못한다. 그래서 교차 대조를 고정했다(모델·GPU 불필요, 수 초).

```powershell
python parity_golden.py            # 골든 재생성 → app/test/fixtures/parity_golden.json
python parity_golden.py --check    # 채점기 변경 시 스테일 감지(커밋 전)
cd ..\app; flutter test test\parity_golden_test.dart   # 앱이 같은 값을 내는지 대조
```

대조 범위: 절 분할·행동 절·꼬리 절 판정·금액/날짜/시각 카운트와 추출·
`dropGhostAmountCalls`·`fixDateTime` — 도전 52문장 + 경계 겨냥 17문장에 대해
helpers 69 · ghost 69 · fix 552 케이스. 2026-08-15 최초 실행에서 **전 케이스 일치**
(=v3+수정 수치는 앱 실동작 기준으로 유효). `challenge_eval.py` 는 이 대조가 GPU 없는
환경에서 돌도록 torch/transformers 임포트를 `main()` 안으로 내렸다.

## 서빙 일치 3원칙 (학습·앱 불일치가 성능을 죽인다)

1. 프롬프트에 `Today is YYYY-MM-DD.` 접두(앱 function_gemma_llm.dart 와 동일)
2. Tool 스키마는 앱 정의와 1:1
3. 공식 chat_template(apply_chat_template + tools)로 포맷

## 결과 기록 (시스템 고정 채점)

| 지표 | v1 fp16 | v1 q8 | v2 fp16 | v2 q8 | v3 fp16 | v3 q8 | **v3+수정 fp16** | v3+수정 q8† |
|---|---|---|---|---|---|---|---|---|
| 도전 name / full | 80.8 / 63.5 | 67.3 / 48.1 | 80.8 / 65.4 | 69.2 / 57.7 | 82.7 / 67.3 | 71.2 / 57.7 | **90.4 / 75.0** | 78.8 / 65.4 |
| 범위 밖(무호출) | 100% | 100% | 100% | 100% | 100% | 100% | **100%** | 100% |
| 구어체 name / full | — | — | 88.9 / 83.3 | 78 / 72 | 88.9 / 83.3 | 77.8 / 72.2 | **94.4 / 88.9** | 83.3 / 77.8 |
| 멀티 name / full | 75.0 / 37.5 | 62 / 19 | 68.8 / 31.2 | 44 / 19 | 81.2 / 43.8 | 62.5 / 31.2 | **81.2 / 43.8** | 62.5 / 31.2 |
| 방해 name / full | 72.7 / 63.6 | 45 / 36 | 72.7 / 63.6 | 73 / 64 | 63.6 / 54.5 | 54.5 / 45.5 | **90.9 / 81.8** | 81.8 / 72.7 |

† v3+수정 q8 은 기기 계측 로그 리플레이 값이다(수정 효과의 **하한**). 확정 수치는
수정본으로 기기 재실행 필요 — 직전 시도는 에뮬레이터가 47/52 에서 죽어 미완이다.

**표준 홀드아웃(2026-08-15 계측기 교정)**: 이전 판은 v1·v2·v3 모두 90.9% 로 찍혔는데,
이는 모델 성능이 아니라 채점기 천장이었다. 옛 `eval_model.py` 는 `tool_calls[0]` 만
정답으로 보고 "다른 함수명이 생성문에 등장하면 오답" 처리해, 서로 다른 함수를 2개
호출하는 15/165 행을 **맞혀도 반드시 오답**으로 만들었다(최대 150/165 = 90.9%).
멀티셋 채점(`challenge_eval.score`)으로 교체 후 v3 실측은 **165/165 = 100%**
(필수 인자 포함 164/165 = 99.4%). 다만 이 홀드아웃은 학습과 같은 생성기에서 나온
분포 내 데이터라 포화 상태다 — **회귀 안전망 역할은 도전 세트가 한다.**

- **v2 = 금액 코드 보정(korean_datetime.extractKoreanAmount) + 압축 금액 균형 증강**
  (gen_amount_aug.py: 표적 60 + 반례 40). 단방향 160개(v6)는 돈 함수 편향으로 도전
  name 73.1%까지 회귀해 기각 — **반례 없는 표적 증강은 위험**이 재확인된 교훈.
- **v3 = 수입/지출 '방향' 표적 증강**(gen_direction_aug.py: 표적 85 + 반례 75).
  출발점은 *대안 모델과의 케이스 대조* — Qwen3.5-0.8B 가 맞히고 현행이 틀리는 11건을
  뽑아 보니 **4건이 '판매·과외 등 비급여 수입을 지출로 뒤집는' 오류**였고, 원인은
  학습 데이터의 add_income 이 급여·용돈·이자에 갇혀 있던 것. 같은 어휘(당근·과외)가
  수입/지출/무호출 양방향에 등장하도록 반례를 함께 넣어 편향을 막았다.
  결과: 목표한 뒤집힘 2건 해결, 멀티 +12.4pt, 총점 +1.9pt. 홀드아웃·무호출 무회귀.
  **트레이드오프(정직 기록)**: 방해 카테고리 72.7→63.6%(1건 감소) — 순증 +1건이라
  채택했으나, 소형 모델에서 한 능력을 올리면 다른 능력이 눌리는 현상이 또 관측됐다.
- **v3+수정 = 재학습 0회, 파이프라인 가드 2종**(2026-08-15). 위 방해 회귀를 파고들어
  진단한 결과, 당시 커밋 메시지의 원인 지목("절 분할이 방해 절까지 행동 절로 인식")은
  **틀렸다**. 저장소에 이미 통제 실행이 있었다 — `challenge_clausefix.txt` /
  `challenge_mergefix.txt` 는 *v2 가중치 + 최종 절 분할 하네스* 결과인데 방해
  72.7/63.6 으로 v2 와 동일하다. 즉 절 분할 코드 변경분은 **0.0pt** 이고, 회귀는
  가중치 탓이었다. 게다가 회귀 실체는 fp16 1건·q8 2건 — 11케이스 버킷이라 1건이
  9.1pt 로 보였을 뿐이다.
  회귀보다 큰 **선재 결함**이 따로 있었다: 절 재시도가 정답 단일 호출을 유령 2콜로
  덮어썼다. 두 가드로 해결(둘 다 채점기·앱 동시 적용).
  1. `dropGhostAmountCalls` — 금액 호출이 2개 이상일 때 본문 금액 표현에 근거가
     없는 호출을 제거('5시에 나온' → amount 5000). 본문에 금액 표현이 없거나 전부
     지워지는 경우엔 적용하지 않는다(최소 1콜 보존).
  2. `clauseHasContent` — 이미 호출을 얻었으면 금액·시각·날짜가 없는 꼬리 절
     ('수입으로 넣어줘')은 모델에 다시 묻지 않는다. 전체 문장이 아무것도 못 냈을
     때만 전 절을 질의해 무호출을 구제한다.
  결과: 방해 63.6→**90.9%**(v2 의 72.7% 보다도 높음), 구어체 88.9→94.4%,
  **멀티는 81.2% 그대로** — v3 의 멀티 이득을 한 톨도 반납하지 않았다.
  무호출 100% 유지. q8 리플레이에서도 4건 해결·새로 깨진 것 0건.
- v2 q8 실측(2026-08-11): 실배포 .litertlm 기준 **full +9.6pt·방해 +28pt** 개선,
  무호출 100% 유지. 멀티 name 은 62→44% 하락(양자화가 멀티에 최다 타격 — 온라인
  기본 경로가 담당). 실패 상세: challenge_q8_device_v2.txt (v1: challenge_q8_device.txt)
- 배포: `RatiNum/d-ai-ly-models` 릴리스 **`functiongemma-ko-v3`** (앱 기본 URL)
- **시스템 보정 개선(모델과 별개, 2026-08-14)**: 멀티 호출 문장은 전체 문장 기준으로
  날짜·시각·금액 표현이 2개 이상이라 보정 가드에 전부 막혔다 → 절 수와 호출 수가 같을
  때 **절 문맥으로 좁혀 호출별 보정**을 되살리고, 행동 동사 없는 선행 조각을 버리지 않고
  뒤 절에 병합(`actionClauses`)해 '밤 11시 반에 … 알람 만들어주고' 의 시각이 잘려나가던
  문제를 해결했다(22:30→23:30). 점수 변동은 0이지만 출력은 실제로 더 정확해진다.

- 베이스라인(파인튜닝 전, 한국어): 함수선택 34% — add_calendar 편향
- 날짜 산술(월말/연말 롤오버)은 모델이 아닌 앱 코드(korean_datetime.dart)가 보정
- 오전/오후 단서 없는 시각('8시 약속')도 모델이 아닌 규칙이 정한다 — 1~6시 오후, 12시 낮,
  7~11시는 단어 단서(약속·회식·영화… 오후 / 출근·수업·기상… 오전), 없으면 일정 오후·알람
  오전에 `inferred` 표시. `extract_korean_time_info`·`ampm_inferred_for` 가 앱 미러이며
  골든(`timeIntent`·`timeInferred`·`ampmInferred`)으로 대조된다. `fix_datetime` 출력은
  그대로이고 플래그는 별도 필드라 도전 세트 점수는 바뀌지 않는다
- 교훈: 데이터 추가는 공짜가 아님 — 모호 압축 금액 표기 추가가 전반 회귀를 유발해 제외.
  모델·시스템(절 분할·보정)은 함께 고정해 평가할 것

## 산출물·배포

- `out/merged`(fp16, 평가용) · `out/litertlm/functiongemma-ko_q8_ekv1024.litertlm`(284MB, 배포본)
- 배포: 공개 저장소 `RatiNum/d-ai-ly-models` 릴리스 `functiongemma-ko-v1`
  ("Built with Gemma" 고지 포함). 앱 기본 다운로드 URL 이 이 릴리스를 가리킨다.
- `data/` 는 challenge*.jsonl 만 git 포함(회귀 기준), 나머지는 재생성 가능이라 gitignore
