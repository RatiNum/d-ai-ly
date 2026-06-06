"""pytest 부트스트랩: backend 디렉터리를 import 경로에 추가하고 더미 키를 설정."""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
os.environ.setdefault("GEMINI_API_KEY", "test-key")
