/// 웹 사용자 테스트 빌드인가(`--dart-define=USERTEST=true`).
///
/// 이 빌드는 서버에 키 대신 공개 표시 [userTestClientHeader] 를 보낸다(빌드 결과가 커밋되고
/// 브라우저에서 누구나 열어 보므로 비밀을 넣지 않는다). 서버는 USERTEST_OPEN 이 켜져 있을
/// 때만 받고 하루 상한을 건다(backend/core/security.py).
const kUserTestBuild = bool.fromEnvironment('USERTEST');

const userTestClientHeader = 'usertest-web';
