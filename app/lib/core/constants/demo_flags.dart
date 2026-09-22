/// 시연 빌드 플래그.
///
/// 데모에서는 탭을 오가면 관객이 결과를 한 번에 하나씩만 본다. `DEMO_STAGE` 가
/// 켜지면 앱 셸(탭바·입력바 포함) 네 개를 한 창에 가로로 펼친다([DemoStage]) —
/// 각 칸이 홈·목표·캘린더·가계부로 시작하고, 같은 provider 를 공유하므로 한 칸의
/// 입력이 다른 칸에 즉시 나타난다. 어느 칸에서든 같은 기능을 쓸 수 있다는 것을
/// 보이는 구성이다. 일반 빌드에는 영향이 없다(컴파일 타임 상수).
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
