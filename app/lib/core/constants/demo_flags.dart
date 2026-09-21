/// 시연 빌드 플래그.
///
/// 데모에서는 탭을 오가면 관객이 결과를 한 번에 하나씩만 본다. `DEMO_STAGE` 가
/// 켜지면 네 탭을 한 창에 가로로 펼치고 하단 탭바를 뺀 레이아웃([DemoStage])을
/// 쓴다 — 같은 provider 를 공유하므로 입력 즉시 캘린더 칸과 가계부 칸에 결과가
/// 함께 나타난다. 일반 빌드에는 영향이 없다(컴파일 타임 상수).
///
///   flutter run -d macos --dart-define=DEMO_STAGE=true --dart-define=API_KEY=...
library;

const bool demoStage = bool.fromEnvironment('DEMO_STAGE');

/// 시연 레이아웃의 칸 하나 폭(폰 화면 폭). 창 폭이 이 값 × 칸 수보다 작으면
/// 칸을 줄이되 [demoPaneMinWidth] 아래로는 내려가지 않고 가로 스크롤한다.
const double demoPaneWidth = 430;
const double demoPaneMinWidth = 360;

/// 시연 창 크기 — 칸 4개 + 구분선. 데스크톱은 시작 시 이 크기로 창을 맞춘다.
const double demoWindowWidth = demoPaneWidth * 4 + 3;
const double demoWindowHeight = 900;
