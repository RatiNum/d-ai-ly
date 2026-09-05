"""
ops.py — 운영 확인용 읽기 엔드포인트(사용량 요약·볼륨 상태).

■ 왜 필요한가
계량 집계(usage_by_subject 등)는 파이썬 함수라 서버 밖에서 읽을 방법이 없었다.
볼륨을 붙였는지, 재배포 후 데이터가 살아남았는지, 계량이 실제로 쌓이는지를
**배포본에 curl 한 번으로** 확인할 수 있어야 한다. (관리자 대시보드 UI 는 범위 밖 —
이건 화면이 아니라 JSON 한 장이다.)

■ 보호 — 앱 API 키와 분리된 ADMIN_TOKEN
x-api-key 는 APK 에 박혀 추출 가능하므로 운영 데이터 조회에 쓸 수 없다.
별도 환경변수 ADMIN_TOKEN 으로 보호하고, **미설정이면 404 로 감춘다**(fail-closed).
기능 게이트의 fail-open 과 반대인 이유: 그쪽은 '사용자 기능이 잠기는 사고'가 최악
이지만, 여기는 '운영 데이터가 새는 사고'가 최악이다.

■ 지속성 판정 로직
프로세스 시작 시각(_PROCESS_STARTED)보다 **오래된 행**이 usage.db 에 있으면,
그 데이터는 현재 프로세스 이전부터 존재했다는 뜻 = 재시작을 살아남았다.
volume_mounted 와 함께 보면 "볼륨이 붙었고 실제로 지속된다"를 객관적으로 판정한다.
"""
import os
import secrets
from datetime import datetime, timezone
from typing import Any, Dict, Literal, Optional

from fastapi import APIRouter, Header, HTTPException

from core import usage_metering

router = APIRouter(prefix="/ops")

# 프로세스가 뜬 시각 — 이보다 오래된 데이터가 있으면 재시작을 살아남은 것이다.
# 초 단위로 자른다: SQLite datetime('now') 도 초 단위라, 같은 초의 행이
# 마이크로초 때문에 기동 전처럼 보이는 함정을 피한다(테스트가 잡은 함정).
_PROCESS_STARTED_AT = datetime.now(timezone.utc).replace(microsecond=0)
_PROCESS_STARTED = _PROCESS_STARTED_AT.isoformat()


def _parse_sqlite_utc(value: str) -> datetime:
    """SQLite datetime('now') 의 'YYYY-MM-DD HH:MM:SS'(UTC, 공백 구분)를 파싱한다.

    과거엔 문자열 치환으로 ISO 포맷에 맞춰 **문자열 비교**를 했는데, 그 경계에서
    버그가 두 번 났다(공백<'T' 정렬, 같은 초의 '+'<'.'). 포맷을 흉내 내지 말고
    datetime 객체로 비교하면 세 번째 사고가 안 난다.
    """
    return datetime.fromisoformat(value.replace(" ", "T")).replace(
        tzinfo=timezone.utc
    )


def _require_admin(x_admin_token: Optional[str]) -> None:
    expected = os.getenv("ADMIN_TOKEN")
    if not expected:
        # 미설정 = 이 표면 자체가 없는 것처럼 — 존재를 드러내지 않는다.
        raise HTTPException(status_code=404, detail="Not Found")
    if not x_admin_token or not secrets.compare_digest(
        x_admin_token.encode("utf-8"), expected.encode("utf-8")
    ):
        raise HTTPException(status_code=401, detail="Invalid admin token")


@router.get("/usage")
async def usage_summary(
    period: Literal["day", "month"] = "day",
    x_admin_token: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    """사용량 요약 + 볼륨·지속성 상태.

    subject_id 는 뒤 4자만 남기고 가린다 — 요약 확인에 전체 ID 가 필요 없고,
    응답이 로그·스크린샷으로 흘러도 개별 설치를 특정할 수 없게 한다.
    """
    _require_admin(x_admin_token)

    volume = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    with usage_metering.connect() as conn:
        total = conn.execute("SELECT COUNT(*) FROM llm_usage").fetchone()[0]
        oldest = conn.execute(
            "SELECT MIN(created_at) FROM llm_usage"
        ).fetchone()[0]

    def _mask(row: Dict[str, Any]) -> Dict[str, Any]:
        sid = str(row.get("subject_id") or "")
        row["subject_id"] = f"…{sid[-4:]}" if len(sid) > 4 else sid
        return row

    return {
        "volume_mounted": volume is not None,
        "volume_path": volume,
        "db_path": usage_metering.db_path(),
        "process_started_at": _PROCESS_STARTED,
        "total_rows": total,
        "oldest_row_at": oldest,
        # oldest 가 프로세스 시작보다 이르면 데이터가 재시작을 살아남았다.
        "survived_restart": bool(
            oldest and _parse_sqlite_utc(oldest) < _PROCESS_STARTED_AT
        ),
        "by_subject": [_mask(r) for r in usage_metering.usage_by_subject(period)],
        "by_feature": usage_metering.cost_by_feature(period),
    }
