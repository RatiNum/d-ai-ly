"""
firebase_app.py — firebase-admin 앱 1개를 공유한다.

FCM 발송과 소셜 로그인 토큰 검증이 **같은 Firebase 앱**을 쓴다.
`initialize_app()` 을 두 번 부르면 ValueError(이미 존재) 가 나므로, 초기화를
한 곳으로 모아 두 기능이 서로를 깨뜨리지 않게 한다.

자격증명(`FIREBASE_CREDENTIALS_JSON`)이 없으면 None 을 돌려준다 — 로컬 개발이나
Firebase 미구성 배포에서도 앱이 떠야 하기 때문이다. 그 경우 FCM 발송과 로그인이
비활성될 뿐, 나머지 기능은 그대로 동작한다.
"""
import json
import os
import threading
from typing import Any, Optional

from core.errors import logger

_app: Optional[Any] = None
_lock = threading.Lock()
_failed = False


def get_app() -> Optional[Any]:
    """공용 firebase-admin 앱. 미구성이거나 초기화 실패면 None."""
    global _app, _failed
    if _app is not None:
        return _app
    if _failed:
        return None  # 매 요청마다 같은 실패를 반복하지 않는다
    with _lock:
        if _app is not None:
            return _app
        creds_json = os.getenv("FIREBASE_CREDENTIALS_JSON")
        if not creds_json:
            return None
        try:
            import firebase_admin  # noqa: PLC0415 — 선택 의존성(미설치 허용)
            from firebase_admin import credentials

            cred = credentials.Certificate(json.loads(creds_json))
            _app = firebase_admin.initialize_app(cred)
            return _app
        except ValueError:
            # 이미 초기화된 앱이 있으면 그것을 쓴다(테스트·핫리로드 경로).
            try:
                import firebase_admin  # noqa: PLC0415

                _app = firebase_admin.get_app()
                return _app
            except Exception as e:  # noqa: BLE001
                logger.warning("firebase 앱 획득 실패: %s", e)
                _failed = True
                return None
        except Exception as e:  # noqa: BLE001
            logger.warning("firebase init 실패: %s", e)
            _failed = True
            return None


def _reset_for_test() -> None:
    global _app, _failed
    _app = None
    _failed = False
