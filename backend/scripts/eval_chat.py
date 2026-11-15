"""
eval_chat.py — 대화 읽기(/chat/parse) 온라인 측정.

앱이 복원한 요청(docs/experiments/chat/chat_transcripts.json, app/test/chat_eval_test.dart 가
씀)을 서버의 대화 프롬프트로 그대로 보내고, 모델 응답을 responses_<날짜>.json 으로 남긴다.
채점은 앱 쪽에서 한다 — 앱 검증(chat_plan.dart)을 거친 값이 저장되는 값이기 때문이다.

    cd backend && python scripts/eval_chat.py            # GEMINI_API_KEY 필요
    cd ../app && flutter test test/chat_eval_test.dart   # 응답 파일을 읽어 점수를 출력

사례마다 한 번 부른다(무료 플랜 상한과 무관 — 서버 키로 직접 부른다).
"""
import asyncio
import json
import os
import sys
import tempfile
from datetime import date

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ.setdefault("USAGE_DB_PATH", os.path.join(tempfile.gettempdir(), "daily-eval-usage.db"))

from dotenv import load_dotenv  # noqa: E402

load_dotenv()
if not os.getenv("GEMINI_API_KEY"):
    print("GEMINI_API_KEY 가 필요해요.")
    sys.exit(1)

from services.chat_service import ChatService  # noqa: E402
from services.pii_masking import PIIMasking  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "docs", "experiments", "chat")


async def main() -> None:
    with open(os.path.join(ROOT, "chat_transcripts.json"), encoding="utf-8") as f:
        requests = json.load(f)
    svc = ChatService()
    out = {}
    for cid, req in requests.items():
        pii = PIIMasking()
        msgs = [{**m, "text": pii.mask(m["text"])} for m in req["messages"]]
        try:
            res = await svc.parse_chat(msgs, req.get("today"))
            for c in res["functions_called"]:
                for k, v in c["arguments"].items():
                    if isinstance(v, str):
                        c["arguments"][k] = pii.unmask(v)
            out[cid] = {"success": True, **res}
        except Exception as e:  # noqa: BLE001
            out[cid] = {"success": False, "functions_called": [], "message": str(e)}
        finally:
            pii.clear()
        names = ", ".join(c["name"] for c in out[cid]["functions_called"]) or "-"
        print(f"{cid}: {names}")
    path = os.path.join(ROOT, f"responses_{date.today().isoformat()}.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"저장: {os.path.relpath(path)}")


if __name__ == "__main__":
    asyncio.run(main())
