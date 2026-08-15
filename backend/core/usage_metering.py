"""
usage_metering.py — LLM 호출 1건당 1행 적재 + 집계.

■ 왜 `user_id` 가 아니라 `subject_type` + `subject_id` 인가 (지시서와의 의도적 차이)

지시서는 `user_id` 를 요구하지만 **이 백엔드에는 유저 개념이 아직 없다.** 인증도
계정 테이블도 없고, 클라이언트를 구분하는 유일한 값은 `x-install-id`(앱이 최초 실행
때 만든 난수)와 공유 API 키뿐이다. 그 상태에서 컬럼 이름만 `user_id` 로 두면
"유저별 사용량"이라는 집계가 실제로는 설치별 집계인데도 그렇게 보이지 않는다 —
가격 정책을 여기에 얹는 순간 잘못된 근거가 된다.

그래서 **무엇을 세고 있는지 이름에 남긴다**:
  · `subject_type = 'install'` — 현재. 설치별 난수 ID. **위조 가능**하다.
  · `subject_type = 'user'`    — 계정 도입 후. 그때는 이 값만 바뀌고 스키마·집계
                                 쿼리는 그대로 쓴다(마이그레이션 SQL 도 아래 주석에).

■ 저장 위치의 한계 (반드시 알고 쓸 것)

push_tokens 와 같은 SQLite 파일이고, Railway 볼륨이 붙어 있지 않으면
**재배포 때마다 초기화된다**. 사용량 데이터는 누적이 곧 가치라 이건 치명적이다.
가격 산정 근거로 쓰려면 볼륨 부착이 선행돼야 한다(README 에도 적어 둠).
"""
import os
import sqlite3
from contextlib import contextmanager
from typing import Any, Dict, Iterator, List, Optional

from core.errors import logger

_SCHEMA = """
CREATE TABLE IF NOT EXISTS llm_usage (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    subject_type  TEXT NOT NULL DEFAULT 'install',
    subject_id    TEXT NOT NULL DEFAULT 'anonymous',
    feature       TEXT NOT NULL,
    model         TEXT NOT NULL,
    input_tokens  INTEGER NOT NULL DEFAULT 0,
    output_tokens INTEGER NOT NULL DEFAULT 0,
    -- NULL = 단가 미등록(0 과 구분해야 '공짜로 썼다'는 거짓 집계를 피한다)
    estimated_cost REAL,
    latency_ms    INTEGER NOT NULL DEFAULT 0,
    success       INTEGER NOT NULL DEFAULT 1,
    error_code    TEXT,
    created_at    TEXT NOT NULL DEFAULT (datetime('now'))
);
-- 집계는 '주체 + 기간' 과 '기능 + 기간' 두 축으로만 돈다.
CREATE INDEX IF NOT EXISTS idx_llm_usage_subject
    ON llm_usage (subject_type, subject_id, created_at);
CREATE INDEX IF NOT EXISTS idx_llm_usage_feature
    ON llm_usage (feature, created_at);
"""

# 계정 도입 시 마이그레이션(참고):
#   UPDATE llm_usage SET subject_type='user', subject_id=:user_id
#    WHERE subject_type='install' AND subject_id IN (:install_ids_of_that_user);
# 집계 쿼리는 subject_type 을 인자로 받으므로 수정이 필요 없다.


def db_path() -> str:
    explicit = os.getenv("USAGE_DB_PATH")
    if explicit:
        return explicit
    volume = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    return os.path.join(volume or ".", "usage.db")


@contextmanager
def connect() -> Iterator[sqlite3.Connection]:
    conn = sqlite3.connect(db_path())
    conn.row_factory = sqlite3.Row
    try:
        conn.executescript(_SCHEMA)
        yield conn
        conn.commit()
    finally:
        conn.close()


def record(
    *,
    feature: str,
    model: str,
    input_tokens: int = 0,
    output_tokens: int = 0,
    estimated_cost: Optional[float] = None,
    latency_ms: int = 0,
    success: bool = True,
    error_code: Optional[str] = None,
    subject_type: str = "install",
    subject_id: str = "anonymous",
) -> None:
    """1행 적재. **호출부에서 직접 부르지 말 것** — 래퍼가 자동으로 부른다.

    계량 실패가 요청을 실패시키면 안 된다. 어떤 예외도 삼키고 로그만 남긴다
    (디스크 가득 참·볼륨 분리 등으로 쓰기가 막혀도 서비스는 계속돼야 한다).
    """
    try:
        with connect() as conn:
            conn.execute(
                "INSERT INTO llm_usage (subject_type, subject_id, feature, model,"
                " input_tokens, output_tokens, estimated_cost, latency_ms,"
                " success, error_code) VALUES (?,?,?,?,?,?,?,?,?,?)",
                (
                    subject_type,
                    subject_id,
                    feature,
                    model,
                    int(input_tokens or 0),
                    int(output_tokens or 0),
                    estimated_cost,
                    int(latency_ms or 0),
                    1 if success else 0,
                    error_code,
                ),
            )
    except Exception as e:  # noqa: BLE001
        logger.warning("usage metering 기록 실패(무시): %s", e)


# ── 집계 ────────────────────────────────────────────────────────────────
#
# 기간은 SQLite 의 로컬 표현을 피해 UTC(datetime('now'))로 통일한다. 'day' 는
# YYYY-MM-DD, 'month' 는 YYYY-MM 로 잘라 쓴다.

_PERIOD_FORMAT = {"day": "%Y-%m-%d", "month": "%Y-%m"}


def _period_expr(period: str) -> str:
    fmt = _PERIOD_FORMAT.get(period)
    if fmt is None:
        raise ValueError(f"period 는 {sorted(_PERIOD_FORMAT)} 중 하나여야 합니다: {period}")
    return f"strftime('{fmt}', created_at)"


def usage_by_subject(
    period: str = "day",
    *,
    subject_type: Optional[str] = None,
    subject_id: Optional[str] = None,
    limit: int = 100,
) -> List[Dict[str, Any]]:
    """주체별 일/월 사용량. 인자를 주면 그 주체만, 없으면 전체를 훑는다."""
    bucket = _period_expr(period)
    where, params = [], []
    if subject_type:
        where.append("subject_type = ?")
        params.append(subject_type)
    if subject_id:
        where.append("subject_id = ?")
        params.append(subject_id)
    clause = f"WHERE {' AND '.join(where)}" if where else ""
    sql = f"""
        SELECT subject_type, subject_id, {bucket} AS period,
               COUNT(*)                          AS calls,
               SUM(success)                      AS ok_calls,
               SUM(input_tokens)                 AS input_tokens,
               SUM(output_tokens)                AS output_tokens,
               SUM(COALESCE(estimated_cost, 0))  AS cost_usd,
               -- 단가 미등록이 섞였는지 함께 보여 준다(비용 과소 집계 경고)
               SUM(CASE WHEN estimated_cost IS NULL THEN 1 ELSE 0 END) AS unpriced_calls
          FROM llm_usage
          {clause}
         GROUP BY subject_type, subject_id, period
         ORDER BY period DESC, cost_usd DESC
         LIMIT ?
    """
    with connect() as conn:
        rows = conn.execute(sql, (*params, limit)).fetchall()
    return [dict(r) for r in rows]


def cost_by_feature(
    period: str = "month", *, limit: int = 100
) -> List[Dict[str, Any]]:
    """기능별 비용 합계 — '어떤 기능이 돈을 먹는가'에 답하는 쿼리."""
    bucket = _period_expr(period)
    sql = f"""
        SELECT feature, model, {bucket} AS period,
               COUNT(*)                          AS calls,
               SUM(input_tokens)                 AS input_tokens,
               SUM(output_tokens)                AS output_tokens,
               SUM(COALESCE(estimated_cost, 0))  AS cost_usd,
               ROUND(AVG(latency_ms))            AS avg_latency_ms,
               SUM(CASE WHEN success = 0 THEN 1 ELSE 0 END) AS failed_calls,
               SUM(CASE WHEN estimated_cost IS NULL THEN 1 ELSE 0 END) AS unpriced_calls
          FROM llm_usage
         GROUP BY feature, model, period
         ORDER BY period DESC, cost_usd DESC
         LIMIT ?
    """
    with connect() as conn:
        rows = conn.execute(sql, (limit,)).fetchall()
    return [dict(r) for r in rows]


def count_in_period(
    *, subject_type: str, subject_id: str, feature: Optional[str], period: str
) -> int:
    """사용량 게이트가 쓸 카운터 — 이번 일/월의 **성공한** 호출 수.

    실패한 호출까지 세면 서버 장애가 사용자 한도를 깎는 셈이 된다.
    """
    bucket = _period_expr(period)
    # 같은 포맷을 '지금' 에도 적용해 현재 버킷과 비교한다.
    now_bucket = bucket.replace("created_at", "'now'")
    where = [
        "subject_type = ?",
        "subject_id = ?",
        "success = 1",
        f"{bucket} = {now_bucket}",
    ]
    params: List[Any] = [subject_type, subject_id]
    if feature:
        where.append("feature = ?")
        params.append(feature)
    sql = f"SELECT COUNT(*) FROM llm_usage WHERE {' AND '.join(where)}"
    with connect() as conn:
        return int(conn.execute(sql, params).fetchone()[0])
