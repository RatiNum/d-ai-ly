"""
model_routing.py — 기능 → 모델 매핑 · 단가 · 폴백 체인 (설정 주도).

원가가 바뀌거나 더 싼 모델이 나왔을 때 **코드를 고치지 않고** 갈아탈 수 있어야 한다.
그래서 매핑과 단가를 `config/model_routing.json` 으로 뺐다.

■ 우선순위 (탈출구를 위쪽에 둔다)
  1. 환경변수 `GEMINI_MODEL` / `GEMINI_FALLBACK_MODEL`
  2. 설정의 features[feature].chain
  3. 설정의 default.chain
환경변수를 최우선으로 두는 이유는 장애 상황에서 **재배포 없이** 되돌릴 수단이
필요하기 때문이다(기존 배포 동작도 그대로 보존된다).

■ 단가가 없는 모델
`estimated_cost` 를 0 이 아니라 None 으로 남긴다. 0 으로 적으면 '공짜로 썼다'는
거짓 집계가 되고 단가 등록을 잊은 사실이 영영 묻힌다.
"""
import json
import os
from dataclasses import dataclass
from functools import lru_cache
from typing import Dict, List, Optional

_CONFIG_PATH = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "config",
    "model_routing.json",
)


@dataclass(frozen=True)
class Pricing:
    input_per_1m: float
    output_per_1m: float

    def cost(self, input_tokens: int, output_tokens: int) -> float:
        return (
            input_tokens * self.input_per_1m + output_tokens * self.output_per_1m
        ) / 1_000_000


@lru_cache(maxsize=1)
def _config() -> Dict:
    with open(_CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def reload_config() -> None:
    """테스트·핫리로드용 — 캐시를 비운다."""
    _config.cache_clear()


def chain_for(feature: Optional[str]) -> List[str]:
    """해당 기능의 모델 폴백 체인.

    환경변수가 설정돼 있으면 그것이 이긴다(장애 시 재배포 없는 탈출구).
    """
    env_primary = os.getenv("GEMINI_MODEL")
    env_fallback = os.getenv("GEMINI_FALLBACK_MODEL")
    if env_primary or env_fallback:
        cfg_chain = _chain_from_config(feature)
        primary = env_primary or (cfg_chain[0] if cfg_chain else "")
        fallback = env_fallback or (cfg_chain[1] if len(cfg_chain) > 1 else primary)
        # 같은 모델이 연달아 오면 의미 없는 재시도가 되므로 접는다.
        return [m for i, m in enumerate([primary, fallback]) if m and (i == 0 or m != primary)]
    return _chain_from_config(feature)


def _chain_from_config(feature: Optional[str]) -> List[str]:
    cfg = _config()
    features = cfg.get("features", {})
    entry = features.get(feature) if feature else None
    chain = (entry or {}).get("chain") or cfg.get("default", {}).get("chain") or []
    return list(chain)


def pricing_for(model: str) -> Optional[Pricing]:
    entry = _config().get("pricing", {}).get(model)
    if not entry:
        return None
    return Pricing(
        input_per_1m=float(entry["input_per_1m"]),
        output_per_1m=float(entry["output_per_1m"]),
    )


def estimate_cost(model: str, input_tokens: int, output_tokens: int) -> Optional[float]:
    """USD 추정 비용. 단가 미등록 모델은 None(0 이 아니다)."""
    pricing = pricing_for(model)
    if pricing is None:
        return None
    return pricing.cost(input_tokens, output_tokens)


def known_models() -> List[str]:
    """설정에 등장하는 모든 모델(체인 + 단가) — 정합성 점검용."""
    cfg = _config()
    models = set(cfg.get("pricing", {}))
    models.update(cfg.get("default", {}).get("chain", []))
    for entry in cfg.get("features", {}).values():
        models.update(entry.get("chain", []))
    return sorted(models)
