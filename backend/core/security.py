"""
security.py — API Key 인증(인가는 API 계층).

BACKEND_API_KEY 환경변수가 설정돼 있으면 보호 엔드포인트는 x-api-key 헤더를
요구한다. 미설정이면 인증을 비활성화해 로컬 개발을 막지 않는다.
(키는 환경변수로만 주입하고 코드/시스템 프롬프트에 넣지 않는다.)

■ 웹 사용자 테스트(USERTEST_OPEN)
웹 테스트 빌드는 브라우저에서 돌아 그 안에 넣은 값은 누구나 꺼낼 수 있고, 빌드 결과는
저장소에 커밋된다. 그래서 빌드에 비밀을 넣지 않는다. 빌드는 공개 표시
`x-client: usertest-web` 만 보내고, 서버는 USERTEST_OPEN=1 일 때만 그 표시를 키 대신
받는다. 대신 하루 요청 수 상한(USERTEST_DAILY_CAP, 기본 3000)을 건다 — 표시는 누구나
흉내 낼 수 있으므로 비용을 막는 것은 상한이다. 테스트가 끝나면 USERTEST_OPEN 을 지운다.
"""
import os
import secrets
import threading
from datetime import datetime, timezone
from typing import Optional

from fastapi import Header, HTTPException


def _expected_key() -> Optional[str]:
    # 매 요청 시 읽어 테스트/런타임 토글이 쉽도록 한다.
    return os.getenv("BACKEND_API_KEY")


def _same(given: Optional[str], expected: Optional[str]) -> bool:
    # 상수 시간 비교 — 짧은 비교로 키를 한 글자씩 좁히는 타이밍 관측을 막는다.
    # bytes 로 비교한다 — compare_digest 는 비ASCII str 을 받으면 TypeError 를 낸다.
    if not given or not expected:
        return False
    return secrets.compare_digest(given.encode("utf-8"), expected.encode("utf-8"))


_usertest_lock = threading.Lock()
_usertest_day = ""
_usertest_count = 0


USERTEST_CLIENT = "usertest-web"


def _usertest_cap() -> int:
    try:
        return max(0, int(os.getenv("USERTEST_DAILY_CAP", "3000")))
    except ValueError:
        return 3000


def _count_usertest_request() -> bool:
    """오늘(UTC) 사용자 테스트 키 요청을 하나 센다. 상한을 넘으면 False."""
    global _usertest_day, _usertest_count
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    with _usertest_lock:
        if today != _usertest_day:
            _usertest_day, _usertest_count = today, 0
        if _usertest_count >= _usertest_cap():
            return False
        _usertest_count += 1
        return True


def _reset_usertest_counter() -> None:
    """테스트용."""
    global _usertest_day, _usertest_count
    with _usertest_lock:
        _usertest_day, _usertest_count = "", 0


def usertest_open() -> bool:
    """USERTEST_OPEN 이 켜져 있나. 1·true·yes·on 을 모두 켬으로 본다(대소문자·앞뒤 공백 무시).

    Railway 화면에서 true 로 적어도 '1 이 아니라서' 조용히 꺼져 있지 않게 한다(11-26).
    웹 테스트 페이지(/try/)를 여는 것과 공개 표시를 받는 것이 같은 값을 본다(main.py).
    """
    return (os.getenv("USERTEST_OPEN") or "").strip().lower() in {"1", "true", "yes", "on"}


async def verify_api_key(
    x_api_key: Optional[str] = Header(default=None),
    x_client: Optional[str] = Header(default=None),
) -> None:
    expected = _expected_key()
    if not expected:
        return  # 키 미설정 → 인증 비활성(개발 모드)
    if _same(x_api_key, expected):
        return
    if usertest_open() and x_client == USERTEST_CLIENT:
        if not _count_usertest_request():
            raise HTTPException(status_code=429, detail="User test daily cap reached")
        return
    raise HTTPException(status_code=401, detail="Invalid or missing API key")
