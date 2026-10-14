"""
rate_limit.py — 분당 요청 한도(LLM10 무제한 소비 완화).

클라이언트별 슬라이딩 윈도우(60초). RATE_LIMIT_RPM<=0 이면 비활성.
인메모리라 단일 인스턴스 기준(Railway 무료 플랜에 충분). 다중 인스턴스 시 Redis 등으로 교체.

■ 분배 키(x-install-id > x-api-key > IP) + IP 병행 버킷(×20) — 둘 다 집계한다

앱에 박히는 BACKEND_API_KEY 는 `--dart-define` 값이라 APK 에서 추출 가능하다. 즉 전
사용자가 **같은 키 하나**를 쓰므로, 키를 한도 기준으로 삼으면 한 명이 전체 한도를
소진해 나머지 사용자가 429 를 맞는다. 앱이 최초 실행 때 만들어 보관하는 설치별 ID
(`x-install-id`)를 우선 기준으로 삼아 이 도미노를 끊는다.

한계(정직 기록): install-id 는 클라이언트가 보내는 값이라 **위조 가능**하다. 이건
정상 클라이언트 사이의 공정 분배와 우발적 독점을 막는 장치이지, 작정한 공격자를
막는 인증이 아니다. 그 방어는 서버 발급 토큰이나 Play Integrity 계층이 필요하다.

■ IP 는 어디서 오는가 — X-Forwarded-For 는 믿을 프록시가 붙인 것만
X-Forwarded-For 는 클라이언트도 마음대로 보낼 수 있다. 모든 접속자를 믿으면(예전
uvicorn --forwarded-allow-ips='*') 맨 앞 값을 클라이언트가 골라 IP 버킷을 매 요청 새로
얻는다. 그래서 직접 접속한 상대가 TRUSTED_PROXY_IPS(IP·CIDR 쉼표 목록)에 든 프록시일
때만 헤더를 읽고, 오른쪽(프록시가 덧붙인 쪽)부터 믿을 프록시를 건너뛴 첫 주소를 쓴다.
미설정이면 직접 접속한 상대를 쓴다(Railway 에선 에지 프록시 주소 = 전 사용자 공용 버킷).
uvicorn 쪽 해석은 Procfile 에서 끈다(--no-proxy-headers) — 해석은 여기 한 곳이다.
"""
import ipaddress
import os
import time
from collections import defaultdict, deque
from functools import lru_cache
from typing import Deque, Dict, Optional

from fastapi import HTTPException, Request

_hits: Dict[str, Deque[float]] = defaultdict(deque)

# 정리 주기·상한: _hits 는 키/IP 마다 항목을 만들기만 하고 지우지 않으면 계속 자란다
# (장기 구동 시 느린 메모리 누수). 주기적으로 만료된 항목을 걷어내고, 그래도 넘치면
# 가장 오래된 것부터 버려 상한을 지킨다.
_SWEEP_EVERY = 256
_MAX_KEYS = 10_000
_since_sweep = 0


def _rpm() -> int:
    try:
        return int(os.getenv("RATE_LIMIT_RPM", "120"))
    except ValueError:
        return 120


# IP 버킷은 공정 분배용 버킷보다 넉넉하게 잡는다 — NAT 뒤의 여러 정상
# 사용자가 한 IP 를 공유할 수 있어서다. 목적은 분배가 아니라 헤더 로테이션
# (매 요청 다른 install-id/api-key 로 새 버킷을 얻는 공격)의 차단이다.
_IP_LIMIT_MULTIPLIER = 20


@lru_cache(maxsize=8)
def _trusted_networks(raw: str) -> tuple:
    """TRUSTED_PROXY_IPS 해석. 잘못된 항목과 '*' 같은 와일드카드는 버린다."""
    nets = []
    for item in raw.split(","):
        try:
            nets.append(ipaddress.ip_network(item.strip(), strict=False))
        except ValueError:
            continue
    return tuple(nets)


def _is_trusted(host: str, nets: tuple) -> bool:
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        return False
    return any(ip in net for net in nets)


def client_ip(request: Request) -> str:
    """한도용 클라이언트 IP. 헤더는 믿을 프록시가 직접 접속했을 때만 읽는다(모듈 문서)."""
    peer = request.client.host if request.client else None
    nets = _trusted_networks(os.getenv("TRUSTED_PROXY_IPS", ""))
    if peer and nets and _is_trusted(peer, nets):
        hops = [
            hop.strip()
            for value in request.headers.getlist("x-forwarded-for")
            for hop in value.split(",")
            if hop.strip()
        ]
        # 프록시는 오른쪽에 덧붙인다 — 오른쪽부터 믿을 프록시를 건너뛴 첫 주소가 클라이언트.
        for hop in reversed(hops):
            if not _is_trusted(hop, nets):
                return hop[:64]
    return peer or "anon"


def _client_keys(request: Request) -> tuple[str, Optional[str]]:
    """(공정 분배 키, IP 병행 키). 헤더가 없어 IP 가 곧 분배 키면 병행 키는 None.

    분배 키는 클라이언트가 보내는 값에서 나오므로 위조 가능하다 — 분배 키만
    검사하면 헤더를 바꿔 보내는 것만으로 한도를 영원히 피할 수 있다. 그래서
    항상 IP 버킷을 병행 집계한다(주석의 '무차별 대입도 한도에 걸린다'는 주장을
    실제로 성립시키는 장치).
    """
    ip_key = f"ip:{client_ip(request)}"
    install_id = request.headers.get("x-install-id")
    if install_id:
        # 길이 제한: 헤더로 임의 길이 문자열이 들어와 키 공간을 부풀리지 않게 한다.
        return f"inst:{install_id[:64]}", ip_key
    api_key = request.headers.get("x-api-key")
    if api_key:
        return f"key:{api_key[:64]}", ip_key
    return ip_key, None


def _sweep(now: float) -> None:
    """만료된 항목 제거 + 상한 유지. 호출부에서 주기적으로만 부른다."""
    for key in [k for k, dq in _hits.items() if not dq or now - dq[-1] > 60]:
        del _hits[key]
    if len(_hits) > _MAX_KEYS:
        # 마지막 요청이 오래된 순으로 버린다(활성 클라이언트를 우선 보존).
        stale = sorted(_hits, key=lambda k: _hits[k][-1] if _hits[k] else 0)
        for key in stale[: len(_hits) - _MAX_KEYS]:
            del _hits[key]


async def rate_limit(request: Request) -> None:
    global _since_sweep
    limit = _rpm()
    if limit <= 0:
        return
    now = time.time()
    _since_sweep += 1
    if _since_sweep >= _SWEEP_EVERY:
        _since_sweep = 0
        _sweep(now)
    fair_key, ip_key = _client_keys(request)
    buckets = [(fair_key, limit)]
    if ip_key is not None:
        buckets.append((ip_key, limit * _IP_LIMIT_MULTIPLIER))
    # 판정을 전부 끝낸 뒤에 기록한다 — IP 버킷에서 거부된 요청이 분배 버킷의
    # 할당량을 갉아먹으면, NAT 이웃 때문에 막힌 사용자가 자기 한도까지 잃는다.
    queues = []
    for key, key_limit in buckets:
        dq = _hits[key]
        while dq and now - dq[0] > 60:
            dq.popleft()
        if len(dq) >= key_limit:
            raise HTTPException(
                status_code=429, detail="Rate limit exceeded. Try again later."
            )
        queues.append(dq)
    for dq in queues:
        dq.append(now)


def _reset() -> None:
    """테스트용 상태 초기화."""
    global _since_sweep
    _hits.clear()
    _since_sweep = 0
