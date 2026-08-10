# ML Kit 텍스트 인식 — 미사용 스크립트(중국어·데바나가리·일본어)는 번들하지 않음.
# 플러그인이 클래스를 참조만 하므로 R8 경고를 무시한다(한국어는 실제 의존성 추가됨).
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
