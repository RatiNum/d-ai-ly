/// 웹 사용자 테스트 빌드인가(`--dart-define=USERTEST=true`).
///
/// 이 빌드는 서버에 키 대신 공개 표시 [userTestClientHeader] 를 보낸다(빌드 결과가 커밋되고
/// 브라우저에서 누구나 열어 보므로 비밀을 넣지 않는다). 서버는 USERTEST_OPEN 이 켜져 있을
/// 때만 받고 하루 상한을 건다(backend/core/security.py).
const kUserTestBuild = bool.fromEnvironment('USERTEST');

/// 웹 사용자 테스트에 동의·설문·과제 층을 씌울까(`--dart-define=USERTEST_TASKS=true`).
///
/// 11-26 부터 기본은 끔이다 — 지인에게 링크만 보내 의견을 직접 받으므로, 처음 열면 사용
/// 설명서만 보이고 바로 써 본다. 끄면 사용 기록도 서버로 보내지 않는다(층이 보내던 것이다).
const kUserTestTasks = bool.fromEnvironment('USERTEST_TASKS');

const userTestClientHeader = 'usertest-web';
