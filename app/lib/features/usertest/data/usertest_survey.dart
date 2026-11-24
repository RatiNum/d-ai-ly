/// 웹 사용자 테스트의 설문 — 표준 SUS 10문항과 이 앱에 맞춘 문항.
///
/// SUS(System Usability Scale)는 홀수 문항이 긍정, 짝수 문항이 부정이다. 문항 순서와
/// 방향을 바꾸면 점수가 틀어지므로 고치지 않는다(국문 번역만 다듬는다).
const susItems = [
  '이 앱을 자주 쓰고 싶다.',
  '이 앱은 쓸데없이 복잡하다.',
  '이 앱은 쓰기 쉽다.',
  '이 앱을 쓰려면 다른 사람의 도움이 필요할 것 같다.',
  '이 앱의 여러 기능이 잘 어우러져 있다.',
  '이 앱에는 앞뒤가 맞지 않는 부분이 많다.',
  '대부분의 사람이 이 앱을 금방 익힐 것 같다.',
  '이 앱은 쓰기 번거롭다.',
  '이 앱을 쓰면서 자신 있게 다룰 수 있었다.',
  '이 앱을 쓰기 전에 배워야 할 것이 많았다.',
];

/// 1(전혀 아니다) ~ 5(매우 그렇다).
const likertLabels = ['전혀 아니다', '아니다', '보통', '그렇다', '매우 그렇다'];

/// SUS 점수(0~100). 10문항 모두 1~5 로 답했을 때만 계산한다.
double? susScore(List<int?> answers) {
  if (answers.length != susItems.length) return null;
  var sum = 0;
  for (var i = 0; i < answers.length; i++) {
    final a = answers[i];
    if (a == null || a < 1 || a > 5) return null;
    sum += i.isEven ? a - 1 : 5 - a;
  }
  return sum * 2.5;
}

/// 이 앱에 맞춘 1~5 문항 — 키는 분석 스크립트가 읽는다.
const customItems = <(String, String)>[
  ('accurate', '입력한 내용이 내가 뜻한 대로 저장됐다.'),
  ('trust', '저장된 결과를 믿고 맡길 수 있었다.'),
  ('one_sentence', '문장 하나로 여러 기록을 한 번에 넣는 것이 편했다.'),
  ('faster', '지금 쓰는 방법(다른 앱·메모 등)보다 기록이 빨랐다.'),
  ('evidence', '[근거 보기]가 결과를 이해하는 데 도움이 됐다.'),
];

/// [근거 보기] 문항에만 있는 '안 써 봤어요' 값.
const notUsed = 0;

/// 가장 편했던 입력 방법.
const bestMethods = <(String, String)>[
  ('sentence', '문장 입력'),
  ('quick', '간편 입력(버튼)'),
  ('photo', '사진'),
  ('voice', '음성'),
  ('form', '직접 입력 화면'),
  ('unsure', '잘 모르겠어요'),
];

/// 시작할 때 묻는 것.
const ageGroups = ['14~19세', '20대', '30대', '40대 이상'];

const currentTools = <(String, String)>[
  ('calendar_app', '캘린더 앱'),
  ('budget_app', '가계부 앱'),
  ('memo', '메모 앱'),
  ('paper', '종이·다이어리'),
  ('none', '따로 기록 안 함'),
];

const recordFrequency = ['거의 매일', '일주일에 몇 번', '가끔', '거의 안 함'];

/// 과제마다 묻는 쉬움 정도(SEQ, 1~7).
const seqLow = '매우 어려움';
const seqHigh = '매우 쉬움';
