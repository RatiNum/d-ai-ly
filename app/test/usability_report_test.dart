// 사용성 측정 — CSV 모양과 입력 방식별 평균·중앙값.
import 'package:daily_app/features/usability/data/usability_models.dart';
import 'package:daily_app/features/usability/data/usability_report.dart';
import 'package:flutter_test/flutter_test.dart';

UsabilityAttempt _a(
  String p,
  String task,
  UsabilityMethod m,
  int taps,
  int ms, {
  AttemptEnd end = AttemptEnd.saved,
  bool corrected = false,
  int wrong = 0,
  int startMinute = 0,
}) {
  final start = DateTime(2026, 11, 26, 14, startMinute, 5, 250);
  return UsabilityAttempt(
    participant: p,
    taskId: task,
    method: m,
    taps: taps,
    startedAt: start,
    endedAt: start.add(Duration(milliseconds: ms)),
    end: end,
    corrected: corrected,
    wrongSaves: wrong,
  );
}

void main() {
  group('CSV', () {
    test('머리줄과 한 줄의 열이 기록지와 같은 순서다', () {
      final csv = usabilityCsv([
        _a('P1', 'T2', UsabilityMethod.quick, 7, 12340, corrected: true),
      ]);
      final lines = csv.trimRight().split('\n');
      expect(
        lines.first,
        'participant,task_id,task,expected_kind,method,taps,seconds,corrected,'
        'success,end,wrong_saves,started_at,ended_at',
      );
      expect(
        lines[1],
        'P1,T2,내일 오후 3시 치과 일정,calendar,quick,7,12.3,1,1,saved,0,'
        '2026-11-26T14:00:05,2026-11-26T14:00:17',
      );
      expect(csv.endsWith('\n'), isTrue);
    });

    test('쉼표·따옴표가 든 칸은 따옴표로 감싸고 따옴표는 두 번 쓴다', () {
      final csv = usabilityCsv([
        _a('P"1', 'T1', UsabilityMethod.sentence, 3, 4000),
      ]);
      final row = csv.trimRight().split('\n')[1];
      // T1 의 과제 문장에는 쉼표('4,500원')가 있다.
      expect(row, startsWith('"P""1",T1,"오늘 스타벅스 4,500원 지출 기록",expense,'));
    });

    test('실패한 시도는 success 0 과 끝난 방식을 남긴다', () {
      final row = usabilityCsv([
        _a('P2', 'T3', UsabilityMethod.none, 9, 30000, end: AttemptEnd.skipped),
      ]).trimRight().split('\n')[1].split(',');
      expect(row[4], 'none');
      expect(row[8], '0');
      expect(row[9], 'skipped');
    });

    test('파일 내보내기는 BOM 을 붙이고 복사는 붙이지 않는다', () {
      expect(usabilityCsv(const [], bom: true), startsWith('﻿participant'));
      expect(usabilityCsv(const []), startsWith('participant'));
    });
  });

  group('입력 방식별 요약', () {
    test('성공한 시도만 방식별로 평균·중앙값을 낸다', () {
      final stats = statsByMethod([
        _a('P1', 'T1', UsabilityMethod.sentence, 4, 10000),
        _a('P2', 'T1', UsabilityMethod.sentence, 6, 20000),
        _a('P3', 'T1', UsabilityMethod.sentence, 11, 9000),
        _a('P1', 'T2', UsabilityMethod.quick, 8, 15000),
        _a('P2', 'T2', UsabilityMethod.quick, 10, 25000),
        // 실패는 빠진다.
        _a(
          'P3',
          'T2',
          UsabilityMethod.none,
          30,
          90000,
          end: AttemptEnd.stopped,
        ),
        _a(
          'P3',
          'T3',
          UsabilityMethod.tile,
          50,
          90000,
          end: AttemptEnd.stopped,
        ),
      ]);
      expect(stats.map((s) => s.method), [
        UsabilityMethod.sentence,
        UsabilityMethod.quick,
      ]);
      final sentence = stats.first;
      expect(sentence.count, 3);
      expect(sentence.meanTaps, 7);
      expect(sentence.medianTaps, 6);
      expect(sentence.meanSeconds, 13);
      expect(sentence.medianSeconds, 10);
      final quick = stats.last;
      expect(quick.medianTaps, 9); // 짝수 개는 가운데 둘의 평균
      expect(quick.medianSeconds, 20);
    });

    test('기록이 없으면 빈 목록', () {
      expect(statsByMethod(const []), isEmpty);
    });

    test('참가자별로 묶고 시작 순서로 놓는다', () {
      final grouped = attemptsByParticipant([
        _a('P2', 'T1', UsabilityMethod.quick, 1, 1000, startMinute: 5),
        _a('P1', 'T2', UsabilityMethod.quick, 1, 1000, startMinute: 9),
        _a('P1', 'T1', UsabilityMethod.quick, 1, 1000, startMinute: 1),
      ]);
      expect(grouped.keys, ['P2', 'P1']);
      expect(grouped['P1']!.map((a) => a.taskId), ['T1', 'T2']);
    });

    test('숫자는 정수면 소수점 없이, 아니면 한 자리', () {
      expect(formatStat(7), '7');
      expect(formatStat(6.25), '6.3');
      expect(formatStat(12.04), '12.0');
    });
  });
}
