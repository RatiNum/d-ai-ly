TITLE: D-AI-LY
TITLE2: LLM Function Calling 기반 통합 일상·목표 관리 모바일 AI 코치 앱
SUBTITLE: 2학기 설계보고서  ·  AIML 응용프로젝트2  ·  2026년 9월 27일

# 0. 문서 정보

WIDTHS: 1800,8180
| 항목 | 내용 |
| 과제명 | D-AI-LY — LLM Function Calling 기반 통합 일상·목표 관리 모바일 AI 코치 앱 |
| 과목 | AIML 응용프로젝트2 |
| 담당자 | 컴퓨터공학과 4학년 이윤수 (C235303), 1인 풀스택 |
| 제출일 | 2026년 9월 27일 |
| 기준 코드 | 저장소 RatiNum/d-ai-ly, 앱 DB 스키마 v10, 자동 테스트 339종 (백엔드 128 · 앱 211) |

# 1. 설계 개요

## 1.1 목적과 범위

이 문서는 제안서·요구사항 분석보고서의 FR 23·NFR 13을 어떻게 구현하는지 구조 수준에서 적습니다. 1학기 설계는 MVP를 위한 청사진이었고, 여름에 정식 버전을 완성하면서 설계가 코드와 함께 바뀌었습니다. 그래서 이 문서는 계획이 아니라 현재 동작하는 코드의 설계를 기술하고, 2학기에 새로 넣을 기능은 같은 구조 위에서 어디를 바꾸는지로 적습니다. 각 절의 내용은 저장소의 실제 파일과 대응하며, 그 대응 관계를 1.3에 표로 두었습니다.

## 1.2 설계 원칙

WIDTHS: 2400,7580
| 원칙 | 설계에서의 의미 |
| 개인 데이터는 기기 안에 | 일정·지출·목표·기록은 기기 SQLite에만 있습니다. 서버는 PII를 치환한 문장과 집계 숫자만 잠시 지나며, 저장하는 것은 사용량 원장·계정·푸시 토큰뿐입니다 |
| 모든 LLM 호출은 단일 관문으로 | 백엔드의 call_llm 하나가 모델 라우팅·폴백·계량·사용자 키 우선순위를 처리합니다. 기능이 늘어도 이 관문은 하나입니다 |
| LLM은 고르고, 코드는 계산한다 | 모델은 함수와 인자만 고릅니다. 상대 날짜·시각·압축 금액의 해석, 금액 0 차단, 실제 DB 레코드 매칭은 앱의 결정적 코드가 맡아 할루시네이션이 저장으로 이어지지 않게 합니다 |
| 온라인·오프라인은 같은 실행 규칙 | 클라우드 응답과 온디바이스 결과가 같은 모양의 함수 호출로 합류해 하나의 FunctionDispatcher를 지납니다. 경로가 달라도 저장 규칙은 하나입니다 |
| 플랫폼 차이는 한 파일에 | OS별 기능 가용성은 platform_caps 한 곳에 정의하고, 없는 OS에서는 같은 계약을 채우는 대체 구현을 둡니다. 화면과 서비스는 OS를 직접 묻지 않습니다 |
| 검증 가능한 구조 | 흐름의 소유자를 위젯 밖 클래스로 빼고 협력자를 주입해, 백엔드 없이도 강등·게이트·정정 흐름을 자동 테스트합니다. 아키텍처 규칙도 테스트로 고정합니다 |

## 1.3 문서 구성과 코드 대응

WIDTHS: 2600,7380
| 절 | 대응 코드 |
| 2. 시스템 아키텍처 | app/lib/main.dart, app.dart, backend/main.py, .github/workflows/ci.yml |
| 3. 데이터 설계 | app/lib/core/database/database_helper.dart, backend/core/usage_metering.py · auth.py |
| 4. 인터페이스 설계 | backend/functions.py, routers/*, schemas/* |
| 5. 핵심 흐름 설계 | app/lib/features/input/data/*, core/services/*, backend/services/* |
| 6. 화면 설계 | app/lib/features/*/presentation, widgets |
| 7. 온디바이스 모델 | finetune/*, app/lib/core/services/function_gemma_llm.dart |
| 8. 보안·프라이버시 | backend/services/pii_masking.py, core/security.py, app/lib/features/backup |
| 9. 플랫폼 설계 | app/lib/core/platform/platform_caps.dart, macos/, windows/ |
| 10. 품질·검증 설계 | app/test, backend/tests, finetune/parity_golden.py |

# 2. 시스템 아키텍처

## 2.1 4계층 구조

![w=620 h=560](mmd/archTB.png)

① 네이티브 계층은 OS가 제공하는 기능을 감싼 서비스입니다. ② 앱 계층은 Flutter와 Riverpod으로 화면·상태·로컬 저장을 맡고, 온디바이스 모델과 규칙 파서를 함께 품습니다. ③ 백엔드 계층은 FastAPI 하나가 인증·마스킹·게이트·LLM 호출을 순서대로 처리하는 관문이고, ④ LLM 계층은 설정 파일이 정한 모델 체인입니다. 화살표의 방향이 곧 의존 방향이며, 아래 계층은 위 계층을 모릅니다.

## 2.2 배포 구조

![w=640 h=260](mmd/deploy.png)

WIDTHS: 2200,4400,3380
| 구성 요소 | 배치 | 비고 |
| Flutter 앱 | Android 릴리스 서명 빌드, iOS·macOS·Windows 빌드 | 데스크톱은 sqflite FFI, 온디바이스 모델은 Apple Silicon·x64 |
| 온디바이스 모델 | GitHub Release에서 최초 1회 다운로드(284MB), 앱 지원 디렉터리에 저장 | 앱 패키지에 번들하지 않아 설치 용량을 지킵니다. iOS는 iCloud 백업 제외 속성 |
| FastAPI 백엔드 | Railway Hobby, 루트 디렉터리 backend, 볼륨에 SQLite 3개 | 콜드 스타트는 입력창 포커스 시 프리웜 핑으로 선지불 |
| Gemini API | Google AI 개발자 API, 서버 키 또는 사용자 키 | 2.5 세대 단종에 대비해 설정 파일 교체만으로 이행 |
| Firebase | Auth(Google·Apple 로그인), FCM(서버 발신 공지) | 로그인은 선택, 없어도 전 기능 동작 |
| CI | GitHub Actions 6잡: 백엔드 테스트, 채점기·앱 정합, 앱 분석·테스트, iOS·macOS·Windows 빌드 | Windows는 컴파일 통과 확인 단계 |

## 2.3 앱 모듈 구조

![w=640 h=240](mmd/modules.png)

앱은 core, features, providers, shared 네 묶음입니다. 의존 방향은 화면 → provider → data → core로 한 방향이며, 화면이 저장소를 직접 부르는 예외는 아키텍처 테스트가 막습니다. 기능 묶음(features)은 calendar, expenses, goals, home, input, insights, mood, nudge, onboarding, recurrence, rewards, search, settings, backup 열네 개이고, 각 묶음이 data(저장소·서비스)와 presentation(화면·위젯)을 갖습니다.

WIDTHS: 2200,7780
| 묶음 | 책임 |
| core/database | DatabaseHelper 하나가 스키마 생성·마이그레이션을 소유합니다(v10) |
| core/services | 온디바이스 모델, 규칙 파서, 결정적 날짜·시각·금액 해석, 알림, OCR 캡처, 앱 잠금, 백그라운드 워커, 백엔드 API 클라이언트 4종 |
| core/network | Dio 인스턴스와 헤더, 백엔드 실패 분류, 게이트 거부 파싱 |
| core/platform | OS별 기능 가용성 단일 정의 |
| features/input/data | 제출 흐름의 소유자(InputSubmissionController), 함수 실행 규칙(FunctionDispatcher), 시각 정정 서비스 |
| providers | 화면이 구독하는 상태와 변경 시 무효화 헬퍼(home_refresh) |

## 2.4 백엔드 요청 파이프라인

![w=640 h=70](mmd/pipeline.png)

모든 LLM 라우터는 같은 의존성 순서를 지납니다. 분당 한도, API 키, 사용자 키, 호출자 신원, 기능 게이트가 차례로 판정하고, 통과한 요청만 마스킹을 거쳐 단일 관문으로 갑니다. 게이트 거부는 402와 사유·초기화 시각을 돌려주고, 앱은 이를 오류가 아니라 기기 처리로의 강등 신호로 읽습니다.

WIDTHS: 2400,7580
| 모듈 | 역할 |
| core/rate_limit | 분당 요청 한도(기본 120). IP와 설치 ID 두 키로 집계 |
| core/security | x-api-key 검증. 미설정이면 로컬 개발용으로 인증 비활성 |
| core/request_context | 설치 ID와 사용자 키를 요청 범위 ContextVar에 싣는 의존성 |
| core/auth | Firebase ID 토큰 검증, users·user_installs 테이블, 설치 → 계정 승격 |
| core/feature_gate | 기능 on/off, 일·월 상한, 킬스위치. 설정은 config/feature_gates.json |
| services/pii_masking | 이메일·주민번호·카드·전화·이름 5종 치환과 응답 복원 |
| services/llm_call | 단일 관문. 기능별 모델 체인, 백오프 재시도, thinking 비활성, 키 우선순위 |
| core/usage_metering | 호출마다 토큰·지연·추정 비용 기록. 단가 미등록은 NULL로 남겨 0과 구분 |

# 3. 데이터 설계

## 3.1 로컬 데이터베이스 ERD

![w=640 h=420](mmd/erdA.png)

목표·코칭·기록 묶음입니다. 아래는 가계부·일정 묶음으로, 정기 생성 원장이 세 테이블을 종류와 템플릿 id로 가리킵니다.

![w=640 h=400](mmd/erdB.png)

## 3.2 테이블 명세

기기 SQLite는 테이블 12개와 검색용 가상 테이블 1개로 구성됩니다. 제안서 4.5의 10테이블은 상호작용 로그 2개를 한 묶음으로 센 수치이며, 여기서는 물리 테이블 기준으로 적습니다.

WIDTHS: 1700,3100,5180
| 테이블 | 역할 | 주요 컬럼과 관계 |
| goals | 목표. 습관·저축·프로젝트 3유형 | title, type, status, deadline, progress, target_value, current_value, template_key, blocked_dates, priority, parent_id(하위 목표), alloc_strategy·alloc_ratio(저축 배분) |
| tasks | 목표의 주차별 태스크 | goal_id, title, scheduled_date, is_done, week_number, source(ai_recommended·rescheduled), is_rescheduled, completed_at |
| nudge_log | 발송한 넛지 | goal_id, message, sent_at, is_read. 하루 1회 규칙의 근거 |
| calendar | 일정 | title, date, time, alarm_yn, memo, repeat(none·daily·weekly·monthly) |
| expenses | 지출 | amount, category, merchant, date, memo, source(manual·ocr), is_recurring, recur_day |
| incomes | 수입 | amount, category, date, is_recurring, recur_day, memo |
| budgets | 월 예산 | category(NULL이면 전체 예산), amount. 이력 없이 현재 설정 1세트 |
| recurrence_log | 정기 항목 생성 원장 | (kind, template_id, occ_date) 복합 키. 지운 인스턴스를 되살리지 않기 위한 기록 |
| mood_log | 무드 기록 | mood_level, recorded_at, note |
| user_rewards | 배지·보상 | reward_type, reward_key, is_unlocked, is_active, unlocked_at |
| interaction_log | 자연어 입력 원문과 실행 결과 | session_id, occurred_at, input_text, context_tab, source(backend·ondevice·ampm_correction), functions_json, sync_state(local_only·pending·synced) |
| interaction_meta | 원문에서 추출한 메타데이터 | interaction_id(1:1), emotion, sentiment_score, topics_json, goals_json, extractor. 추출 실패가 원문 저장을 되돌리지 않도록 분리 |
| search_fts | 통합 검색 색인 | FTS5 trigram 가상 테이블. 미지원 환경은 LIKE 폴백 |

카테고리는 미분류를 리터럴 대신 NULL로 저장합니다. 한/영 로케일에서 기타와 Other가 섞여 집계가 갈라지던 문제를 v10에서 끊은 결정입니다. 예산 테이블만은 NULL이 전체 예산이라는 다른 뜻이라 그대로 둡니다.

## 3.3 스키마 버전과 마이그레이션

WIDTHS: 1000,3200,5780
| 버전 | 변경 | 이유 |
| v1 | 기본 8테이블과 인덱스 4개 | 1학기 ERD |
| v2 | calendar.repeat | 정기 일정 |
| v3 | goals.priority | 저축 목표 배분 순서 |
| v4 | goals.parent_id, alloc_strategy, alloc_ratio | 계층형 하위 목표와 분배 방식 |
| v5 | expenses.is_recurring, recur_day | 월세·구독 같은 정기 지출 |
| v6 | search_fts | 한국어 부분 일치 검색 |
| v7 | recurrence_log | 정기 생성 원장 |
| v8 | budgets | 월 예산 |
| v9 | interaction_log, interaction_meta | 상호작용 기록과 메타데이터 |
| v10 | 미분류 카테고리 NULL 정규화 | 로케일 중립 집계 |

마이그레이션은 버전 순서대로 누적 적용되며, 인메모리 DB로 옛 버전을 만든 뒤 열어 보는 자동 테스트가 각 단계를 고정합니다.

## 3.4 서버 저장소

서버는 개인 기록을 갖지 않습니다. 볼륨의 SQLite 3개는 운영에 필요한 최소 정보만 담습니다.

WIDTHS: 2000,4200,3780
| 테이블 | 컬럼 | 용도 |
| llm_usage | subject_type·subject_id(설치 또는 계정), feature, model, input_tokens, output_tokens, estimated_cost, latency_ms, success, error_code, created_at | 사용량 계량과 상한 판정. 주체·기간과 기능·기간 두 축 인덱스 |
| users, user_installs | uid, provider, 설치 ID 연결 | 로그인 시 설치를 계정으로 승격. 로그아웃으로 상한을 우회하는 경로 차단 |
| push_tokens | 설치 ID, FCM 토큰 | 서버 발신 공지 |

## 3.5 데이터 경계

WIDTHS: 3300,6680
| 서버로 가는 것 | 서버로 가지 않는 것 |
| PII를 치환한 입력 문장(요청 동안만 메모리), 목표 제목·마감·주수 같은 분해 입력, 영수증 OCR 텍스트, 이탈 판정용 목표별 무활동 일수, 사용량 계량 | 일정·지출·수입·태스크 레코드, 영수증 이미지, 백업 파일, 무드 기록, 상호작용 원문(동의 전), 온디바이스 추론 입력 전부 |

# 4. 인터페이스 설계

## 4.1 함수 스키마 9종

함수 선언의 단일 진실은 backend/functions.py 하나입니다. 함수는 자연어에서 단서만 뽑고, 실제 DB 레코드는 앱이 매칭합니다. 그래서 함수 파라미터와 DB 컬럼은 같지 않습니다.

WIDTHS: 1900,1100,3600,3380
| 함수 | 분류 | 인자 (괄호는 선택) | 앱 실행 |
| add_calendar | 기본 | title, date, (time, alarm_yn, ampm_inferred) | calendar INSERT, 알람 예약, 추정 시각이면 정정 대상 등록 |
| set_alarm | 기본 | label, time, (repeat, ampm_inferred) | 로컬 알림 예약(요일 반복은 id·요일 조합) |
| add_expense | 기본 | amount, (category, merchant, date) | 금액 0 이하 차단 후 expenses INSERT, 해당 월 무효화 |
| add_income | 기본 | amount, (category, is_recurring, recur_day) | incomes INSERT, 저축 목표 자동 배분 |
| create_goal | COACH | title, type(habit·saving·project), (deadline, target_value) | 템플릿 매칭이면 즉시 분해, 아니면 /coach/decompose, 확정 시트 |
| complete_task | COACH | task_hint | 미완료 태스크를 제목 부분 일치로 매칭해 완료, 진행률 재계산 |
| reschedule_goal | COACH | goal_hint, (mode: sprint·extend·redistribute) | 목표 탭 재조정 시트 |
| check_progress | COACH | goal_hint | 달성률·남은 태스크 표시 |
| request_clarification | 입력 보조 | intent, missing_fields, question_ko | 저장 없이 질문을 표시 |

Gemini 변환 규칙을 스키마에 고정했습니다. 정수 enum을 쓰지 않고 정수 타입에 설명으로 0·1을 제약하며, 배열은 항목 타입을 명시하고, 다른 공급자 전용 속성은 쓰지 않습니다. 노출 집합은 모드에 따라 다릅니다. 온라인 coach 모드는 9종 전부, basic 모드는 기본 4종과 되묻기, 온디바이스는 기본 4종만입니다.

## 4.2 REST API

WIDTHS: 2500,1300,3100,3080
| 엔드포인트 | 인증 | 요청 | 응답 |
| POST /parse | 키 + 신원 | text, context_tab, mode, offline | success, functions_called, message, needs_clarification, error_code |
| POST /coach/decompose | 키 + 신원 | title, type, deadline, target_value, start_date, blocked_dates, template_key, frequency | success, total_weeks, tasks[week_number, title, scheduled_date] |
| POST /coach/reschedule | 키 + 신원 | title, type, mode, remaining_tasks, deadline, new_deadline, blocked_dates, today | success, mode, tasks, new_deadline |
| POST /nudge/check | 키 + 신원 | goals[goal_id, title, frequency, days_inactive], already_nudged_today | deviating[goal_id, days_inactive, threshold]. LLM 없음 |
| POST /nudge/generate | 키 + 신원 | title, type, days_inactive, frequency, progress, deadline, tone | message |
| POST /ocr/parse | 키 + 신원 | text | functions_called(add_expense·add_income만) |
| POST /push/register, /push/send | 키 | 설치 ID, 토큰 | success |
| GET /account/me, DELETE /account | 키 + ID 토큰 | — | 계정 정보, 삭제 결과 |
| GET /ops/usage | 관리 토큰 | 기간 | 주체·기능별 집계(마스킹). 토큰 미설정이면 404 |
| GET /health | 없음 | — | 상태. 프리웜 대상 |

응답 규약은 한 가지입니다. HTTP 200에 success 필드를 싣고, 실패는 success=false와 error_code로 알립니다. 예외는 게이트 거부(402, GATE_DENIED와 사유)와 인증 실패(401·403)뿐이며, 앱의 실패 분류기가 이 구분으로 강등 여부를 정합니다.

## 4.3 헤더와 신원

WIDTHS: 2600,7380
| 헤더 | 의미 |
| x-api-key | 앱 공통 키. 빌드 시 dart-define으로 주입하며 소스에 두지 않습니다 |
| x-install-id | 최초 실행 시 만든 설치 난수. 익명 계량과 상한 분배의 기본 단위 |
| Authorization: Bearer | Firebase ID 토큰. 검증되면 설치가 계정으로 승격되어 상한이 계정 단위로 묶입니다 |
| x-llm-api-key | 사용자 자기 키(BYOK). 서버 키보다 우선하고 서버에 저장하지 않으며, 비용은 NULL로 계량합니다 |

# 5. 핵심 흐름 설계

## 5.1 자연어 입력 처리

![w=640 h=300](mmd/seq.png)

제출 한 건의 흐름은 InputSubmissionController가 소유합니다. 위젯은 문구와 애니메이션만 갖고, 컨트롤러가 온라인 호출·강등·초안 경합·상호작용 로깅을 결정합니다. 결과는 여덟 가지 중 하나로 끝나며 위젯은 이를 문구로 바꿀 뿐입니다.

WIDTHS: 2600,7380
| 결과 | 조건과 사용자에게 보이는 것 |
| backendDone | 서버가 처리. 서버 안내 문장이 있으면 그것을 표시 |
| backendRejected | 서버가 응답했으나 거절(success=false). 입력은 소비됨 |
| offlineDone | 연결 없음 → 온디바이스 체인이 처리 |
| offlineFallback | 서버 장애 → 온디바이스 체인이 처리 |
| offlineUnavailable, offlineFallbackFailed | 체인도 빈손. 입력 문장은 입력창에 남깁니다 |
| gateFallback | 402 거부 → 온디바이스 체인이 처리. 상한의 목적이 서버 비용이므로 기기 처리로 충분 |
| gateDenied | 402 거부 + 체인 빈손. 사유와 초기화 시각을 안내(오류 색 없음) |

온디바이스 선행 초안 옵션을 켜면 서버 응답을 기다리는 동안 기기 모델의 결과를 초안 띠로 먼저 보여 주고, 서버 결과가 오면 그것으로 대체합니다. 초안은 DB에 쓰지 않습니다.

## 5.2 오프라인 폴백과 온디바이스 후처리

![w=640 h=120](mmd/fallback.png)

강등 판정은 연결 상태가 아니라 실패 종류로 합니다. 연결 실패·타임아웃·5xx·429·402는 기기로 넘기고, 400·401·403은 기기에서 해결할 수 없으므로 그대로 보여 줍니다. 온디바이스 결과에는 네 가지 결정적 후처리가 붙습니다.

WIDTHS: 2600,7380
| 후처리 | 내용 |
| 절 분할 재추론 | 복합 문장은 절로 나눠 절별로 추론하고, 절 수와 호출 수가 같을 때만 절 문맥으로 보정합니다. 행동 동사가 없는 선행 조각은 뒤 절에 병합합니다 |
| 날짜·시각·금액 보정 | 월말·연말 롤오버, "만 2천원" 같은 압축 금액을 코드가 다시 계산합니다. 단일 호출이고 해당 표현이 문장에 정확히 하나일 때만 덮어씁니다 |
| 근거 없는 금액 호출 제거 | 문장에 없는 금액으로 만든 지출·수입 호출을 버립니다 |
| 오전·오후 추정 표식 | 규칙이 오전·오후를 골랐으면 ampm_inferred=1을 붙여 원탭 정정 대상으로 넘깁니다 |

## 5.3 COACH 목표 코칭

![w=640 h=130](mmd/coach.png)

WIDTHS: 2200,7780
| 단계 | 설계 |
| 분해 | 시작일과 마감으로 주수를 계산(최소 1주, 마감 없으면 기본 주수)하고, 자격증 같은 표준 커리큘럼은 template_key로 서버 없이 즉시 분해합니다. 분해 결과는 확정 시트에서 선택한 것만 goals·tasks에 저장합니다 |
| 이탈 감지 | /nudge/check는 LLM 없이 순수 규칙입니다. 무활동 일수가 기준(매일 2일, 주 3회 4일, 주 1회 7일) 이상이면 이탈로 판정하고, 같은 날 이미 넛지한 목표는 제외합니다 |
| 넛지 문구 | 이탈 목표만 /nudge/generate로 맞춤 문구를 받아 로컬 알림과 넛지함에 남깁니다 |
| 재조정 | sprint(남은 기간 집중), extend(마감 연장), redistribute(균등 재분배) 3모드. 미완료 태스크만 지우고 다시 넣습니다 |
| 진척과 보상 | 완료 태스크 10XP, 달성 목표 100XP, 300XP당 1레벨. 습관 목표는 연속 달성 스트릭. 저축 목표는 수입 등록 시 우선순위 순으로 자동 배분 |

## 5.4 영수증 OCR

![w=640 h=280](mmd/seqOcr.png)

인식 엔진은 OS별로 다르지만 계약은 하나입니다. 이미지 경로를 넣으면 줄바꿈 텍스트가 나오고, 텍스트만 서버로 갑니다. 서버는 add_expense·add_income 두 함수만 노출하며, 앱 디스패처도 같은 두 함수만 허용하고 영수증 날짜 대신 오늘로 기록합니다. 촬영본은 인식 직후 지우고, 사용자가 고른 원본 파일은 앱의 것이 아니므로 건드리지 않습니다.

## 5.5 시각 모호성 3계층

![w=640 h=215](mmd/ampm.png)

저장 뒤의 정정과 학습 고리는 다음과 같습니다.

![w=640 h=70](mmd/ampmFix.png)

규칙(①)은 앱의 korean_datetime과 채점기의 파이썬 미러가 같은 판정을 내며 골든 파일로 대조됩니다. 되묻기(②)는 온라인 프롬프트 규칙이고, 정정(③)은 저장 직후 스낵바의 원탭 액션입니다. 정정 이력은 상호작용 로그에 출처 ampm_correction으로 남고, 시(1~11)별 다수결로 다음 기본값을 덮습니다. 사용자가 명시한 시각은 어느 층도 건드리지 않습니다.

## 5.6 백그라운드 작업과 정기 생성

WIDTHS: 2400,7580
| 작업 | 설계 |
| 넛지 점검 | 모바일은 workmanager가 매일 1회 별도 isolate에서, 데스크톱은 앱 실행 중 타이머(20초 뒤 첫 실행, 6시간 주기)가 같은 함수를 부릅니다. 하루 1회 규칙을 스스로 지켜 자주 돌아도 결과가 같습니다 |
| 자동 백업 | 매일 1회, 기기 내 최근 7개 로테이션. 비밀번호가 설정돼 있으면 암호화 |
| 메타 추출 배치 | 상호작용 원문에서 감정·주제를 뽑아 interaction_meta에 채웁니다. 입력 응답 경로에 끼우지 않는 이유는 632ms의 체감을 지키기 위해서입니다 |
| 정기 생성 | 앱 시작 시 정기 일정·수입·지출을 원장 기준으로 정확히 1회 만듭니다. 템플릿 행 자체가 등록 달의 실제 항목을 겸해 이중 계상을 막습니다 |

# 6. 화면 설계

## 6.1 화면 목록

WIDTHS: 2200,4000,3780
| 화면 | 구성 | 진입 |
| 홈 | 인사·무드 히어로 카드, 오늘 일정 카드, 밀림 배너, XP 카드 | 첫 탭 |
| 목표 | 진행 목표 목록, 진척 링, 스트릭, 아카이브 | 탭. 상세 시트, 재조정 시트, 저축 배분 화면 |
| 캘린더 | 월 그리드(공휴일), 날짜별 일정 목록, 일정 폼 | 탭 |
| 가계부 | 예산 카드, 카테고리 파이, 6개월 추이, 지출·수입 폼, 영수증 스캔 | 탭 |
| 온보딩 | 4단계 안내 | 최초 실행 |
| 설정 | 테마·언어, 온보딩 다시 보기, 계정, 백업, 앱 잠금, 오프라인 모델, 초안 옵션, 동기화 동의, 백엔드 주소, 진단 로그, 시연용 데이터, 버전·라이선스 | 홈 상단 |
| 검색 | 통합 검색 결과 | 홈 상단 |
| 넛지함, 보상, 무드 추이, 아카이브 목표, 진단 로그 | 목록·차트 | 각 탭·설정에서 |

시트는 목표 상세, 태스크 확정, 재조정, 폼(일정·지출·수입·목표) 네 종류이며 창 전체에 뜹니다.

## 6.2 단일 입력바와 결과 표시 규칙

입력바는 네 탭 위에 고정된 한 레이어이고, 현재 탭을 컨텍스트로 함께 보냅니다. 결과는 스낵바 한 줄로 알리고, 오류는 붉은 배경, 게이트 안내는 보통 배경으로 구분합니다. 추정 시각이 있으면 스낵바에 뒤집기 액션을 붙이고 6초 동안 둡니다. 초안 옵션이 켜져 있으면 입력바 위에 초안 띠가 뜹니다. 입력창 포커스는 서버 프리웜 신호입니다.

## 6.3 시연 레이아웃

데모에서는 탭을 오가면 관객이 결과를 한 번에 하나씩만 봅니다. 시연 빌드는 빌드 플래그로 앱 셸 네 개를 한 창에 가로로 펼칩니다. 칸마다 탭바와 입력바가 그대로 있고 홈·목표·캘린더·가계부로 시작하므로, 어느 화면에서나 같은 기능을 쓸 수 있다는 것과 한 칸의 입력이 다른 칸에 즉시 나타나는 것을 함께 보입니다. 같은 provider를 공유하기 때문에 별도 동기화가 없고, 칸마다 스낵바 메신저를 분리해 결과 안내는 입력한 칸에만 뜹니다. 창을 나누는 방식은 창마다 엔진과 상태가 분리되어 즉시 반영이 되지 않으므로 택하지 않았습니다.

## 6.4 접근성과 다국어

아이콘 버튼에 라벨, 탭 영역 48dp, 텍스트 200% 확대에서 잘림 없음을 테스트로 고정했습니다. 문구는 한/영 ARB 파일에서 생성하며 언어는 설정에서 고릅니다. 카테고리 미분류가 로케일에 묶이지 않도록 저장은 NULL, 표시만 언어별 문구로 합니다.

# 7. 온디바이스 모델 설계

## 7.1 모델과 런타임

WIDTHS: 2400,7580
| 항목 | 설계 |
| 모델 | FunctionGemma 270M. 한국어 LoRA(r16) 파인튜닝 후 병합, q8 양자화 284MB |
| 런타임 | LiteRT-LM. 앱 시작 시 엔진을 등록하고 사용 시점에 초기화를 기다립니다 |
| 노출 함수 | 기본 4종(일정·알람·지출·수입). COACH와 되묻기는 온라인 전용 |
| 활성 조건 | 모델 파일이 앱 지원 디렉터리에 있을 때만. 없거나 초기화 실패면 빈 결과를 돌려 규칙 파서로 넘깁니다 |
| 플랫폼 | Android, iOS, macOS(Apple Silicon). Windows x64는 런타임 배포본이 있어 실측 후 결정 |

## 7.2 학습 데이터 파이프라인

WIDTHS: 2000,7980
| 단계 | 내용 |
| 데이터 합성 | 한국어 슬롯 템플릿으로 기본 4함수 문장과 범위 밖 무호출 120문장, 월말 롤오버 케이스를 seed 고정으로 생성 |
| 패러프레이즈 증강 | 6종 말투로 바꾸되 금액·시각·날짜 토큰 보존을 검증해 통과한 것만 병합 |
| 학습 | LoRA r16, 프롬프트 손실 제외(completion only), 로컬 GPU 약 3.5분 |
| 평가 | 표준 홀드아웃 165문장과 도전 세트 52문장(멀티 의도·구어체·방해 문장). 후처리 정책 실험은 원시 출력을 덤프해 CPU에서 재적용 |
| 변환·배포 | .litertlm(q8)으로 변환해 GitHub Release에 올리고, 앱 설정에서 다운로드 |

## 7.3 채점기와 앱의 교차 검증

앱의 보정 함수(날짜·시각·금액, 근거 없는 금액 제거, 오전·오후 규칙)는 채점기에 파이썬으로 옮겨져 있습니다. 두 벌이 갈라지면 채점 수치가 앱 실동작과 무관해지므로, 파이썬이 만든 골든 파일을 앱 테스트가 읽어 같은 값을 내는지 대조합니다. 앱을 고치면 앱 테스트가, 채점기를 고치면 골든 검사가 깨지고, CI의 정합 잡이 이를 매 푸시마다 확인합니다.

# 8. 보안·프라이버시 설계

WIDTHS: 2400,7580
| 위협 | 설계 요소 |
| 개인정보의 서버 노출 | 마스킹 7패턴 5종(이메일, 주민번호, 카드, 전화 2형, 호칭·조사 앞 이름)을 구체적인 것부터 적용하고 응답에서 복원. 기록은 기기 SQLite에만 |
| 프롬프트 인젝션 | 출력은 9개 함수와 타입 파라미터로 제약. OCR 텍스트도 데이터로만 취급 |
| 부적절한 출력 | 앱이 함수명·인자를 스키마로 대조하고 금액 0·필수값 누락을 차단. 날짜·금액은 코드가 재계산 |
| 키 유출 | LLM 키는 서버에만. 앱 키는 빌드 주입, 관리 토큰은 앱 키와 분리, 사용자 키는 서버 미저장 |
| 무제한 소비 | 분당 한도, 설치·계정 계량, 기능별 일·월 상한, 환경변수 킬스위치 |
| 기기 분실 | 앱 잠금(생체·기기 잠금, 60초 재잠금), 캡처 차단(Android FLAG_SECURE, macOS 창 공유 차단), 백업은 PBKDF2 + AES-GCM으로 비밀번호 암호화, 비밀번호는 단방향 검증값만 |
| 릴리스 장애 파악 | 외부 크래시 리포터 대신 기기 내 진단 로그. 공유는 사용자가 누를 때만 |

# 9. 플랫폼 설계

기능 가용성은 platform_caps 한 파일의 순수 함수가 OS 문자열로 판정합니다. 호출부가 OS를 직접 묻는 것은 아키텍처 테스트가 막습니다.

WIDTHS: 2200,1400,1400,1600,3380
| 기능 | Android | iOS | macOS | Windows (8주차) |
| 온디바이스 모델 | ✓ | ✓ | ✓ Apple Silicon | 런타임 x64 배포본 있음, 실측 후 결정 |
| 영수증 OCR | ML Kit, 카메라 | ML Kit | Apple Vision, 파일 선택 | Windows OCR API 채널 예정 |
| 앱 잠금 | ✓ | ✓ | Touch ID | Windows Hello 플러그인 링크됨, 판정 확대 예정 |
| 백그라운드 작업 | workmanager | workmanager | 앱 내 타이머 | 앱 내 타이머 |
| 로컬 알림 | ✓ | ✓ | ✓ | 플러그인 업그레이드 필요 |
| 푸시 | FCM | FCM | 로컬 알림 대체 | 로컬 알림 대체 |
| 홈 위젯 | ✓ | — | — | — |
| SQLite | sqflite | sqflite | FFI | FFI |
| 빌드 검증 | 릴리스 서명 빌드 | CI 빌드 | CI 빌드 + 동작 확인 | CI 컴파일 통과 |

# 10. 품질·검증 설계

WIDTHS: 2400,4200,3380
| 계층 | 내용 | 수 |
| 백엔드 단위 | 함수 스키마 SOT, 마스킹, 게이트 배선, 라우팅, 계량, 오전·오후 프롬프트 규칙 | 128 |
| 앱 단위 | 날짜·시각·금액 해석, 디스패처 금액 가드·정정 대상, 제출 흐름 강등, 게이트 파싱, 정정 서비스, 시드, 시연 레이아웃, 마이그레이션, 접근성, 아키텍처 규칙 8종, 플랫폼 설정 정합(iOS·macOS) | 211 |
| 앱 통합 | 실제 SQLite로 저장소 5파일 | 5 |
| 교차 검증 | 채점기 ↔ 앱 골든(헬퍼 79, 근거 없는 금액 79, 보정 632) | 1 잡 |
| 모델 평가 | 클라우드 100케이스 하네스, 온디바이스 홀드아웃 165·도전 52 | 스크립트 |
| CI | 백엔드, 정합, 앱 분석·테스트, iOS·macOS·Windows 빌드 | 6잡 |

아키텍처 규칙 테스트는 화면의 저장소 직접 호출, OS 직접 판정, 함수 실행 규칙의 위젯 내 복제 같은 구조 붕괴를 코드로 막습니다. 문서의 수치(정확도·지연·비용)는 저장소에 커밋된 실측 스크립트와 결과 파일에서 나옵니다.

# 11. 2학기 신규 기능 설계

새 기능은 모두 같은 구조로 들어갑니다. 함수 선언 추가, 디스패처 분기 추가, 필요하면 라우터 하나. 아래는 변경 지점을 미리 적은 것입니다.

WIDTHS: 2000,3300,4680
| 기능 | 인터페이스 | 변경 지점 |
| A. 사진 → 일정 여러 개 | OCR 텍스트 → add_calendar 다건. 새 라우터 /ocr/parse_schedule 또는 /ocr/parse에 mode | OCR 캡처 서비스 재사용, 미리보기 시트에서 선택 저장, 디스패처 허용 함수에 add_calendar. 시간표처럼 격자인 이미지는 텍스트만으로는 요일·시각이 사라지므로 기기에서 격자 해석을 먼저 한다: OCR 상자 좌표로 요일 열과 시간 행 앵커를 잡고, 색칠 칸의 세로 범위로 시작·종료 시각을 구한 뒤 "월 10:00~12:00 소프트웨어공학" 형태의 문장으로 서버에 보낸다. 12 다음에 1로 돌아가는 시간 행은 오후로 읽는다. 첫 버전은 화면 캡처와 정면 사진 대상, 기울기 보정은 범위 밖 |
| B. 하루 한 줄 일기 | 기존 /parse에 mode=diary. 지출·complete_task·일정·무드를 한 문장에서 | 무드 함수 record_mood 추가(10번째), 일기 원문은 interaction_log에만 |
| C. 맥락 인식 분해 | /coach/decompose 요청에 busy_dates·완료율 추가 | 앱이 캘린더와 태스크 통계를 숫자로 넘김. 분해 프롬프트 확장 |
| D. 주간 회고 리포트 | 새 라우터 /insights/report. 집계 숫자만 전송 | 준비된 insights_report 게이트 사용, 일요일 저녁 백그라운드 작업 추가 |
| 뷰 선택 | 캘린더 4뷰, 가계부 4뷰 | 상단 토글, 설정 저장, 위젯 연동. 데이터 재로드 없이 전환 |
| BYOK 설정 UI | x-llm-api-key | 키는 기기 보안 저장소에, 설정 화면 한 항목 |

# 12. 설계 결정 기록

WIDTHS: 2600,3700,3680
| 결정 | 대안과 이유 | 결과 |
| LLM 호출을 FastAPI 단일 관문으로 | 1학기 계획은 앱이 firebase_ai로 직접 호출. 마스킹·계량·게이트·라우팅·BYOK를 한곳에 두고 키를 클라이언트에 두지 않기 위해 변경 | 라운드트립 한 단계가 늘었지만 632ms로 목표 안 |
| 함수는 hint만, id 해소는 앱 | 모델에 DB id를 알려 주면 개인 데이터가 서버로 가고 오답 시 엉뚱한 행을 고침 | complete_task·reschedule_goal은 부분 일치 매칭 |
| 정수 enum 금지 | Gemini 변환이 400을 냄 | 정수 타입 + 설명으로 0·1 제약 |
| 상호작용 원문과 메타를 두 테이블로 | 한 테이블이면 추출 실패가 원문 저장을 되돌리거나 반쯤 찬 행을 남김 | 원문은 즉시, 메타는 배치 |
| 넛지·정기 생성을 서버가 아니라 앱에서 | 서버가 개인 데이터를 모르므로 이탈 판정과 정기 등록은 기기에서만 가능 | 서버 스케줄러 제거, FCM은 공지용 |
| 강등 판정을 연결 상태가 아니라 실패 종류로 | 연결은 있어도 서버가 죽은 경우와, 인증 오류처럼 기기에서 못 고치는 경우를 구분해야 함 | 400·401·403은 그대로 표시 |
| 미분류 카테고리는 NULL | 리터럴 기타는 로케일마다 달라 집계가 갈라짐 | v10 정규화, 예산은 예외 |
| 시연용 시드에 표식 | 사용자 데이터와 섞여도 시드만 지워야 함 | memo·template_key 표식, 예산은 남김 |
| 시각 모호성은 규칙 + 선별 되묻기 + 원탭 정정 | 매번 되물으면 단일 입력창의 장점이 사라지고, 항상 기본값이면 알람이 위험 | 정정 이력 학습으로 사용자별 기본값 |
| 플랫폼 판정 단일화 | 네 서비스가 각자 OS를 묻다 macOS 추가 때 빠뜨림이 런타임에야 드러남 | platform_caps + 아키텍처 테스트 |

# 13. 참고 자료

- 제안서·요구사항 분석보고서(2026년 9월 20일), 1학기 최종보고서(2026년 6월)
- Google AI for Developers, Gemini API Function Calling 문서 · Google AI Edge, FunctionGemma 모델 카드 · LiteRT-LM 문서
- OWASP Top 10 for LLM Applications (2025)
- 프로젝트 저장소 RatiNum/d-ai-ly — app/README.md, backend/README.md, finetune/README.md, docs/DEMO_SCRIPT.md, docs/WINDOWS_TARGET.md
