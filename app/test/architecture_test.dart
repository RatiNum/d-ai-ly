// 아키텍처 규칙을 문서가 아니라 테스트로 못 박는다.
//
// 이 저장소는 채점기↔앱 이탈(parity_golden)·iOS 설정 이탈(ios_config)을 전부
// 테스트로 감시하는데, 아키텍처 규칙만 doc 선언에 머물러 있었다 — 그래서 OCR
// 경로의 FunctionDispatcher 우회 재구현이 리뷰를 통과했다(구조 재감사에서 발견,
// 금액 문자열을 조용히 버리는 실동작 차이까지 갔다). 같은 우회가 다시 생기면
// 여기서 잡힌다.
//
// 각 규칙은 (a) 위반 0건 + (b) 패턴이 살아 있다는 전제 단언(가능한 경우)을
// 함께 건다 — API 이행으로 정규식이 0건 매칭이 되면 검사가 조용히 증발한다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// lib 전체 Dart 소스 (경로, 내용) 목록.
List<(String, String)> _libSources() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .map((f) => (f.path.replaceAll(r'\', '/'), f.readAsStringSync()))
    .toList();

void main() {
  final sources = _libSources();

  test('함수 실행 규칙은 FunctionDispatcher 단일 소유 — 화면 계층의 직접 쓰기 금지', () {
    // 화면 계층(presentation/·widgets/)에서 repository 쓰기를 직접 부르면
    // 금액 파싱·무효화 범위·저축 배분 규칙이 경로마다 갈라진다.
    // 예외는 수동 입력 폼 3종 — 폼은 LLM 호출 결과가 아니라 검증된 위젯 입력을
    // 저장하는 곳이라 디스패처의 관할이 아니다.
    const allowed = {
      'lib/features/expenses/widgets/expense_form.dart',
      'lib/features/expenses/widgets/income_form.dart',
      'lib/features/calendar/widgets/event_form.dart',
    };
    final writeCall = RegExp(r'\.(insertExpense|insertIncome|insertEvent)\(');

    final offenders = <String>[];
    var allowedMatches = 0;
    for (final (path, src) in sources) {
      final inScreenLayer =
          path.contains('/presentation/') || path.contains('/widgets/');
      if (!inScreenLayer) continue;
      if (!writeCall.hasMatch(src)) continue;
      if (allowed.contains(path)) {
        allowedMatches++;
      } else {
        offenders.add(path);
      }
    }
    // 전제: 허용 목록의 폼들이 실제로 매칭돼야 정규식이 살아 있는 것이다.
    expect(allowedMatches, allowed.length,
        reason: '수동 폼의 쓰기 호출을 못 찾음 — API 가 바뀌었는지 확인 후 규칙 갱신');
    expect(offenders, isEmpty,
        reason: '화면 계층의 직접 쓰기 — FunctionDispatcher(또는 repository 계층)를 지날 것');
  });

  test('Dio 생성은 dio_factory 단일 경로 — 인증 헤더(x-install-id·Bearer)가 붙는 곳', () {
    // buildDio() 를 우회한 생 Dio() 는 인증·타임아웃 정책을 잃는다.
    // 예외 2곳은 온디바이스 모델 다운로드(외부 CDN — 백엔드 헤더가 필요 없고
    // 대용량이라 타임아웃 정책도 다르다).
    const allowed = {
      'lib/core/services/function_gemma_llm.dart',
      'lib/features/settings/presentation/settings_screen.dart',
    };
    final rawDio = RegExp(r'\bDio\(\)');

    final offenders = <String>[];
    var allowedMatches = 0;
    for (final (path, src) in sources) {
      if (!rawDio.hasMatch(src)) continue;
      if (allowed.contains(path)) {
        allowedMatches++;
      } else {
        offenders.add(path);
      }
    }
    expect(allowedMatches, greaterThan(0),
        reason: '모델 다운로드의 Dio() 를 못 찾음 — 정리됐다면 허용 목록에서 지울 것');
    expect(offenders, isEmpty,
        reason: '생 Dio() 생성 — core/network/dio_factory.buildDio() 를 쓸 것');
  });

  test('날짜 키 조립은 date_keys 단일 경로 — substring 재조립 금지', () {
    // toIso8601String().substring 은 UTC DateTime 이 들어오는 순간 하루가
    // 어긋난다(과거 감사에서 3곳 회귀를 정리했다 — 재발 방지).
    final pattern = RegExp(r'\.toIso8601String\(\)\s*\.substring\(');
    final offenders = [
      for (final (path, src) in sources)
        if (pattern.hasMatch(src)) path,
    ];
    expect(offenders, isEmpty,
        reason: '날짜 키는 core/utils/date_keys.dart 의 ymd()/ym() 을 쓸 것');
  });

  test('강등 판정은 core/network/backend_failure 단일 정의', () {
    // 같은 분류가 두 벌이 되면(과거 thinking_off 사례처럼) 한쪽만 고쳐진다.
    final decl = RegExp(r'bool isBackendUnreachable\(');
    final declaringFiles = [
      for (final (path, src) in sources)
        if (decl.hasMatch(src)) path,
    ];
    expect(declaringFiles, ['lib/core/network/backend_failure.dart']);
  });
}
