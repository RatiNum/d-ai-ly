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

  test('LLM 함수 호출을 저장으로 바꾸는 삽입 4종은 화면 계층에서 직접 부르지 않는다', () {
    // 대상은 LLM 이 만들어 낼 수 있는 레코드(지출·수입·일정·목표·무드)의 삽입이다.
    // 화면 계층(presentation/·widgets/)에서 이걸 직접 부르면 금액 파싱·무효화
    // 범위·저축 배분 규칙이 경로마다 갈라진다. 예외는 수동 입력 폼 — 폼은 LLM
    // 호출 결과가 아니라 검증된 위젯 입력을 저장하는 곳이라 디스패처 관할이 아니다.
    // (수정·삭제는 화면이 직접 부르는 것이 정상 경로라 이 규칙의 대상이 아니다.)
    const allowed = {
      'lib/features/expenses/widgets/expense_form.dart',
      'lib/features/expenses/widgets/income_form.dart',
      'lib/features/calendar/widgets/event_form.dart',
      'lib/features/goals/widgets/goal_form.dart',
      'lib/features/home/widgets/hero_card.dart', // 무드 기록은 히어로 카드의 직접 입력
    };
    final writeCall = RegExp(
      r'\.(insertExpense|insertIncome|insertEvent|insertGoal|insertMood)\(',
    );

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
    // 전제: 허용 목록 전부가 실제로 매칭돼야 정규식·목록이 살아 있는 것이다
    // (매칭 안 되는 허용 항목은 조용히 죽은 규칙이다).
    expect(
      allowedMatches,
      allowed.length,
      reason: '허용 목록과 실제 매칭이 다르다 — API 가 바뀌었거나 목록이 낡았다',
    );
    expect(
      offenders,
      isEmpty,
      reason: '화면 계층의 직접 삽입 — FunctionDispatcher(또는 repository 계층)를 지날 것',
    );
  });

  test('LLM 호출 결과(name/arguments)를 화면 계층이 직접 해석하지 않는다', () {
    // OCR 우회 재구현이 통과했던 정확한 형태 — 화면이 `f['arguments']` 를 열어
    // 직접 저장 로직을 짰다. 삽입 함수명 규칙만으로는 새 함수·새 저장 경로를
    // 못 잡으므로, '호출 결과를 여는 행위' 자체를 화면 계층에서 금지한다.
    // 예외: 입력바의 초안 라벨(표시 전용 — 저장하지 않는다).
    const allowed = {'lib/features/input/widgets/bottom_input_bar.dart'};
    final opensArguments = RegExp(r"\[\s*'arguments'\s*\]");

    final offenders = <String>[];
    var allowedMatches = 0;
    for (final (path, src) in sources) {
      final inScreenLayer =
          path.contains('/presentation/') || path.contains('/widgets/');
      if (!inScreenLayer || !opensArguments.hasMatch(src)) continue;
      if (allowed.contains(path)) {
        allowedMatches++;
      } else {
        offenders.add(path);
      }
    }
    expect(
      allowedMatches,
      allowed.length,
      reason: '초안 라벨의 arguments 접근을 못 찾음 — 표시 코드가 바뀌었는지 확인',
    );
    expect(
      offenders,
      isEmpty,
      reason: '화면 계층이 함수 호출 인자를 직접 해석 — 디스패처에 옵션으로 위임할 것',
    );
  });

  test('Dio 생성은 dio_factory 단일 경로 — 인증 헤더(x-install-id·Bearer)가 붙는 곳', () {
    // sharedDio 를 우회한 생 Dio() 는 인증·타임아웃 정책과 공용 연결 풀을 잃는다.
    // 예외 2곳은 온디바이스 모델 다운로드(외부 CDN — 백엔드 헤더가 필요 없고
    // 대용량이라 타임아웃 정책도 다르다).
    // 다운로드는 FunctionGemmaLlm.downloadModel 단일 구현(설정 화면의 복제본 제거).
    const allowed = {
      'lib/core/network/dio_factory.dart',
      'lib/core/services/function_gemma_llm.dart',
    };
    // `Dio()` 만 잡으면 `Dio(BaseOptions(...))` 형태의 우회를 놓친다 — 생성자
    // 호출 전부를 잡고 허용 목록으로 거른다.
    final rawDio = RegExp(r'\bDio\(');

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
    expect(
      allowedMatches,
      allowed.length,
      reason: '허용 목록과 실제 매칭이 다르다 — 정리됐다면 허용 목록에서 지울 것',
    );
    expect(
      offenders,
      isEmpty,
      reason: '생 Dio() 생성 — core/network/dio_factory.sharedDio 를 쓸 것',
    );
  });

  test('날짜 키 조립은 date_keys 단일 경로 — substring 재조립 금지', () {
    // toIso8601String().substring 은 UTC DateTime 이 들어오는 순간 하루가
    // 어긋난다(과거 감사에서 3곳 회귀를 정리했다 — 재발 방지).
    final pattern = RegExp(r'\.toIso8601String\(\)\s*\.substring\(');
    final offenders = [
      for (final (path, src) in sources)
        if (pattern.hasMatch(src)) path,
    ];
    expect(
      offenders,
      isEmpty,
      reason: '날짜 키는 core/utils/date_keys.dart 의 ymd()/ym() 을 쓸 것',
    );
  });

  test('게이트 거부(402) 판정은 core/network/gate_denied 단일 정의', () {
    // 402 파싱이 catch 지점마다 복제되면 중첩/평면 본문 처리가 한쪽만 고쳐진다.
    final decl = RegExp(r'static GateDenied\? tryParse\(');
    final declaringFiles = [
      for (final (path, src) in sources)
        if (decl.hasMatch(src)) path,
    ];
    expect(declaringFiles, ['lib/core/network/gate_denied.dart']);
    // 402 를 statusCode 로 직접 분기하는 곳이 있으면 이 단일 정의를 우회한 것이다.
    final rawCheck = RegExp(r'statusCode\s*==\s*402');
    final bypass = [
      for (final (path, src) in sources)
        if (rawCheck.hasMatch(src) &&
            path != 'lib/core/network/gate_denied.dart')
          path,
    ];
    expect(bypass, isEmpty, reason: '402 는 GateDenied.tryParse 로만 판정할 것');
  });

  test("미분류 카테고리 리터럴 '기타' 는 정규화 모듈 밖에 없다", () {
    // DB 엔 NULL 만 저장하고 표시는 l10n(otherCategory)이 맡는다 — 리터럴이 다시
    // 저장 경로에 들어오면 로케일 혼재가 재발한다. 목표 템플릿의 '기타' 는 지출
    // 카테고리가 아니라 템플릿 분류(자격증/어학/운동)라 별개 이름 공간이다.
    const allowed = {
      'lib/core/utils/category.dart',
      'lib/features/goals/data/template_service.dart',
      // v10 마이그레이션은 과거 행을 NULL 로 바꾸기 위해 옛 리터럴을 이름해야 한다.
      'lib/core/database/database_helper.dart',
    };
    final literal = RegExp("'기타'");
    final offenders = [
      for (final (path, src) in sources)
        if (!path.startsWith('lib/l10n/') &&
            !allowed.contains(path) &&
            literal.hasMatch(src) &&
            // 주석 속 언급은 허용 — 코드 토큰으로 쓰인 경우만 잡는다.
            src
                .split('\n')
                .any(
                  (line) =>
                      literal.hasMatch(line) &&
                      !line.trimLeft().startsWith('//'),
                ))
          path,
    ];
    expect(
      offenders,
      isEmpty,
      reason: "미분류는 NULL 로 저장할 것(normalizeCategory) — '기타' 리터럴 금지",
    );
  });

  test('플랫폼 판정(Platform.isX)은 core/platform/platform_caps 단일 정의', () {
    // 네 서비스가 각자 `Platform.isAndroid || Platform.isIOS` 를 들고 있다가
    // macOS 를 추가할 때 한 곳씩 찾아 고쳐야 했다. 가용성 표는 한 파일에 두고
    // 호출부는 PlatformCaps.<기능> 만 본다. 예외는 생성 파일(firebase_options —
    // 생성기가 같은 판정을 찍는다).
    const allowed = {
      'lib/core/platform/platform_caps.dart',
      'lib/firebase_options.dart',
    };
    final platformCheck = RegExp(r'\bPlatform\.is[A-Z]\w*');
    final offenders = <String>[];
    var allowedMatches = 0;
    for (final (path, src) in sources) {
      if (!platformCheck.hasMatch(src)) continue;
      if (allowed.contains(path)) {
        allowedMatches++;
      } else {
        offenders.add(path);
      }
    }
    expect(
      allowedMatches,
      allowed.length,
      reason: '허용 목록과 실제 매칭이 다르다 — 정리됐다면 허용 목록에서 지울 것',
    );
    expect(
      offenders,
      isEmpty,
      reason:
          'Platform.isX 직접 판정 — core/platform/platform_caps.dart 의 PlatformCaps 를 쓸 것',
    );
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
