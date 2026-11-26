/// 색 팔레트 — 기본(에메랄드, D-AI-LY 마크 색)과 사용자가 고르는 '코랄·모카', 그리고 레벨
/// 보상으로 열리는 테마 색(보라·하늘·노을·체리·먹). 밝기(ThemeChoice)와는 직교한다: 어느 팔레트든 라이트·다크
/// 한 쌍이 있다.
///
/// 테마(core/theme)가 쓰는 값이라 여기 둔다. 설정 상태(providers/settings_provider)는
/// 이 파일을 다시 내보낸다. 보상 팔레트를 여는 레벨은 core/services/rewards_service.dart.
enum ThemePalette { classic, coralMocha, violet, sky, sunset, cherry, ink }
