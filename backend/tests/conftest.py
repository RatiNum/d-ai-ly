"""전 테스트 공통: SQLite 3종을 tmp_path 로 강제 격리한다.

과거에 이 격리가 test_parse/test_gemini_retry 에 없어서, 테스트가 cwd 의
./usage.db 에 feature='unknown' 113행을 쌓았고 그 파일이 git 에 커밋됐다.
그 파일이 배포 이미지에 실리면 볼륨 미부착 시 운영 집계의 시작점이 되고,
/ops/usage 의 survived_restart 판정까지 거짓 양성을 낸다.

개별 테스트 파일의 픽스처(설정 reload, RAILWAY_VOLUME_MOUNT_PATH 삭제 등)는
이 위에 겹쳐도 무해하다 — 여기는 '경로가 절대 cwd 로 새지 않는다'만 보장한다.
"""
import pytest


@pytest.fixture(autouse=True)
def _isolate_databases(tmp_path, monkeypatch):
    monkeypatch.setenv("USAGE_DB_PATH", str(tmp_path / "usage.db"))
    monkeypatch.setenv("AUTH_DB_PATH", str(tmp_path / "auth.db"))
    monkeypatch.setenv("PUSH_DB_PATH", str(tmp_path / "push_tokens.db"))
    monkeypatch.setenv("INSIGHTS_DB_PATH", str(tmp_path / "insights.db"))
    monkeypatch.setenv("USERTEST_DB_PATH", str(tmp_path / "usertest.db"))
    # 셸에 남은 운영 값이 테스트를 바꾸지 않게 한다 — 10-06 프리즈 회귀에서 배포 확인용으로
    # 넣어 둔 BACKEND_API_KEY 때문에 인증 테스트가 켜진 채 돌아 실패했다. 이 값이 필요한
    # 테스트는 스스로 setenv 한다.
    for name in (
        "BACKEND_API_KEY",
        "ADMIN_TOKEN",
        "FEATURE_GATES_DISABLED",
        "USERTEST_OPEN",
        "USERTEST_DAILY_CAP",
        "USERTEST_ENABLED",
    ):
        monkeypatch.delenv(name, raising=False)
    # DB 는 파일마다 새것인데 auth 의 인메모리 캐시(토큰·사용자·설치→uid)는
    # 프로세스 전역이라 테스트 간에 샌다 — 같은 'inst-1' 을 쓰는 테스트가
    # 앞 테스트의 연결을 물려받는다. 경로 격리와 같은 자리에서 함께 비운다.
    # 분당 한도 버킷도 프로세스 전역이다 — TestClient 는 모두 'ip:testclient' 하나를
    # 쓰므로, 비우지 않으면 테스트가 늘어날수록 1분 안 120회를 넘겨 순서에 따라 429 가 난다.
    from core import auth, rate_limit, security  # noqa: PLC0415

    auth._reset_for_test()
    rate_limit._reset()
    security._reset_usertest_counter()
    yield
    auth._reset_for_test()
    rate_limit._reset()
    security._reset_usertest_counter()
