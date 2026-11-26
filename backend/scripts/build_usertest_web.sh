#!/usr/bin/env bash
# 웹 사용자 테스트 빌드 → backend/usertest_web (백엔드가 /try/ 로 내려준다).
#
#   backend/scripts/build_usertest_web.sh
#
# 빌드에는 비밀이 들어가지 않는다 — 서버에는 키 대신 공개 표시(x-client: usertest-web)를
# 보내고, 서버의 USERTEST_OPEN=1 과 하루 상한이 받는다(backend/core/security.py).
# 같은 주소(/try/)에서 API 를 부르므로 API_SAME_ORIGIN 으로 빌드한다.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/backend/usertest_web"

cd "$ROOT/app"
# 기본은 사용 설명서만 보이고 바로 써 보는 빌드다(11-26). 동의·설문·과제 층과 사용 기록
# 보내기가 필요하면 USERTEST_TASKS=1 backend/scripts/build_usertest_web.sh 로 빌드한다.
flutter build web --release \
  --no-web-resources-cdn \
  --base-href /try/ \
  --dart-define=USERTEST=true \
  --dart-define=USERTEST_TASKS="${USERTEST_TASKS:+true}" \
  --dart-define=API_SAME_ORIGIN=true

rm -rf "$OUT"
cp -r build/web "$OUT"
# JS 빌드에서 쓰지 않는 렌더러(wasm 전용 skwasm, 실험용 webparagraph)는 뺀다 — 용량만 차지한다.
rm -rf "$OUT"/canvaskit/skwasm* "$OUT"/canvaskit/webparagraph \
  "$OUT"/canvaskit/chromium/*.symbols "$OUT"/canvaskit/*.symbols
du -sh "$OUT"
