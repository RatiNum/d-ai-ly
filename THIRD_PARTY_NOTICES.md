# Third-Party Notices

이 프로젝트가 배포·번들하는 서드파티 구성요소의 고지 사항입니다.
(Dart/Flutter·Python 패키지 의존성 라이선스는 각 패키지 저장소 및 앱 내
'오픈소스 라이선스' 화면에서 확인할 수 있습니다.)

## FunctionGemma / Gemma (온디바이스 AI 모델)

앱의 오프라인 AI 모델(`functiongemma-ko` — 설정 화면에서 다운로드,
[RatiNum/d-ai-ly-models](https://github.com/RatiNum/d-ai-ly-models) 릴리스로 배포)은
Google의 FunctionGemma 270M을 한국어 함수 호출용으로 파인튜닝한 파생 모델입니다.

> **Built with Gemma.**
> Gemma is provided under and subject to the Gemma Terms of Use found at
> [ai.google.dev/gemma/terms](https://ai.google.dev/gemma/terms).

파생 모델을 이용·재배포할 때에는 Gemma Terms of Use 및
[Gemma Prohibited Use Policy](https://ai.google.dev/gemma/prohibited_use_policy)가
적용됩니다.

## Pretendard (앱 번들 폰트)

`app/assets/fonts/Pretendard-{Regular,Medium,SemiBold,Bold}.otf` (v1.3.9)

Copyright (c) 2021 Kil Hyung-jin, with Reserved Font Name Pretendard.
<https://github.com/orioncactus/pretendard>

SIL Open Font License 1.1 (OFL-1.1) 하에 배포됩니다.
전문: <https://openfontlicense.org/open-font-license-official-text/>
앱 내 '오픈소스 라이선스' 화면에도 전문이 포함되어 있습니다.

## Tesseract.js · Tesseract OCR (웹 빌드의 사진 글자 인식)

웹 사용자 테스트 빌드(`app/web/ocr`)는 브라우저 안에서 사진 글자를 읽으려고 다음을 번들합니다.
사진은 서버로 보내지 않습니다.

- tesseract.js 5.1.1, tesseract.js-core 5.1.1 — <https://github.com/naptha/tesseract.js>
- Tesseract OCR(WASM 빌드) — <https://github.com/tesseract-ocr/tesseract>
- 학습 데이터 kor·eng 4.0.0_best_int(@tesseract.js-data) — <https://github.com/tesseract-ocr/tessdata_best>

모두 Apache License 2.0 하에 배포됩니다. 라이선스 전문은 `app/web/ocr/LICENSE-*` 에 있습니다.

## ML Kit Text Recognition (한국어 OCR)

영수증 스캔은 Google ML Kit 온디바이스 텍스트 인식(한국어 모델 번들,
`com.google.mlkit:text-recognition-korean`)을 사용합니다. Google ML Kit 이용약관:
<https://developers.google.com/ml-kit/terms>

## Firebase Cloud Messaging

푸시 알림은 Firebase Cloud Messaging을 사용합니다. Firebase 약관:
<https://firebase.google.com/terms>
