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
    yield
