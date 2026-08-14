"""
core/errors.py — 라우터 공통 예외 로깅.

라우터마다 `print("❌ ...")` + `traceback.print_exc()` 를 복붙하고 있었다. stdout
직접 출력은 운영에서 레벨·포맷 제어가 안 되고, 수집기에서 메시지와 스택이 서로
다른 레코드로 흩어진다. 표준 logging 으로 단일화해 한 레코드에 담는다.

응답 스키마와 error_code 문자열은 여기서 만들지 않는다 — 앱이 `PARSE_FAILED:` 같은
접두로 분기하므로 형식을 바꾸지 않기 위해 각 라우터에 그대로 남겨 둔다.
"""
import logging

# 라우터 계열 로그의 단일 로거 — 운영에서 이 이름 하나로 레벨을 조절할 수 있다.
logger = logging.getLogger("dai_ly.router")


def log_router_error(endpoint: str, exc: Exception) -> None:
    """라우터 예외를 스택과 함께 남긴다(logger.exception 이 traceback 을 포함)."""
    logger.exception("%s error: %s", endpoint, exc)
