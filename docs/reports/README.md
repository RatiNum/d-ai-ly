# 제출 문서 원본 (Word 조판)

수업 제출용 Word 문서의 원본은 여기의 간이 마크다운이고, `mdbuild.js`(docx-js)로
조판한다. Notion 초안이 사람이 읽는 원본이고, 여기 파일은 조판 직전 확정본이다.

```bash
cd docs/reports && npm i docx @mermaid-js/mermaid-cli          # 1회
# 다이어그램: Mermaid → PNG (한글 폰트 필요 — 나눔고딕 등)
cd 2026-2-w02/mmd && for f in archTB seq fallback coach; do
  npx mmdc -p puppeteer.json -c cfg.json -i $f.mmd -o $f.png -b white -s 2 -w 1200; done
cd .. && node ../mdbuild.js proposal.md 제안서.docx "AIML 응용프로젝트2  |  제안서·요구사항 분석보고서  |  이윤수 (C235303)"
node ../mdbuild.js weekly.md 주간보고서.docx "AIML 응용프로젝트2  |  주간보고서 (2주차)  |  이윤수 (C235303)"
```

마크다운 방언: `TITLE:`/`SUBTITLE:` · `#`/`##`/`###` · `- ` 불릿 · `1. ` 번호 ·
`| a | b |` 표(첫 행 머리글, 앞줄 `WIDTHS: dxa,dxa,...` 로 열 너비) · `![w=640 h=300](path.png)` ·
`> ` 주석 · `PAGEBREAK` · `**굵게**`. 폰트는 맑은 고딕(환경변수 `DOC_FONT` 로 교체).

| 주차 | 문서 | 비고 |
|------|------|------|
| 2026-2 2주차 (9/20) | 제안서·요구사항 분석보고서, 주간보고서 | 교수 요구 3항목(다이어그램·1/2학기·차별점) 대응 |
| 2026-2 3주차 (9/27) | 설계보고서, 주간보고서 | 설계보고서는 현재 코드의 설계를 절 ↔ 파일 대응으로 기술, 다이어그램 12종 |
| 2026-2 4주차 (10/4) | 주간보고서 | 새 구성(제목 → 개요 → 비교표) 첫 적용. 50문장 비교 실험 결과 |
| 2026-2 5주차 (10/11) | 주간보고서 | 사진 → 일정·하루 한 줄 일기 실측, 함수 선택 정확도 130케이스 |

## 4주차부터의 보고서 구성

첫 장부터 제목 → 개요(3~5줄) → 비교표 순서로 시작한다. 배경·방법·절차는 표 뒤에
둔다. 비교 실험은 [experiments/compare_50.md](../experiments/compare_50.md) 의 종합
비교표를 그대로 옮긴다.
