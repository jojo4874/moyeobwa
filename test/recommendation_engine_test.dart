import 'package:flutter_test/flutter_test.dart';
import 'package:moyeobwa/models/meeting_condition.dart';
import 'package:moyeobwa/services/recommendation_engine.dart';

void main() {
  // 2030-01-07은 월요일
  final monday = DateTime(2030, 1, 7);
  final now = DateTime(2030, 1, 1);

  BusyBlock busy(String uid, int startHour, int endHour, {DateTime? day}) {
    final d = day ?? monday;
    return BusyBlock(
      userId: uid,
      start: d.add(Duration(hours: startHour)),
      end: d.add(Duration(hours: endHour)),
    );
  }

  MeetingCondition oneDay({
    int start = 9,
    int end = 18,
    int minDuration = 60,
    int buffer = 0,
  }) => MeetingCondition(
    startDate: monday,
    endDate: monday,
    dayStartMinute: start * 60,
    dayEndMinute: end * 60,
    minimumDuration: minDuration,
    bufferMinutes: buffer,
  );

  test('모두 비어 있으면 가능 시간 전체가 1순위', () {
    final r = RecommendationEngine.recommend(
      memberIds: ['a', 'b'],
      busyBlocks: [],
      condition: oneDay(),
      now: now,
    );
    expect(r.first, hasLength(1));
    expect(r.first.single.startMinute, 9 * 60);
    expect(r.first.single.endMinute, 18 * 60);
    expect(r.second, isEmpty);
    expect(r.third, isEmpty);
  });

  test('1순위/2순위/3순위 분류와 불참자 표시', () {
    // a: 9-12 바쁨, b: 9-14 바쁨, c: 15-18 바쁨
    final r = RecommendationEngine.recommend(
      memberIds: ['a', 'b', 'c'],
      busyBlocks: [busy('a', 9, 12), busy('b', 9, 14), busy('c', 15, 18)],
      condition: oneDay(),
      now: now,
    );

    // 14-15 전원 가능
    expect(r.first.map((s) => (s.startMinute, s.endMinute)), [
      (14 * 60, 15 * 60),
    ]);

    // 12-14 b만 불가, 15-18 c만 불가
    expect(
      r.second.map(
        (s) => (s.startMinute, s.endMinute, s.unavailableIds.join(',')),
      ),
      [(12 * 60, 14 * 60, 'b'), (15 * 60, 18 * 60, 'c')],
    );

    // 9-12 a, b 불가 → 3순위
    expect(r.third.single.unavailableIds, ['a', 'b']);
    expect(r.third.single.availableIds, ['c']);
  });

  test('최소 모임 시간보다 짧은 구간은 제외', () {
    final r = RecommendationEngine.recommend(
      memberIds: ['a'],
      busyBlocks: [busy('a', 10, 17)],
      condition: oneDay(minDuration: 90),
      now: now,
    );
    // 9-10 (60분) 제외, 17-18 (60분) 제외
    expect(r.isEmpty, isTrue);
  });

  test('완충 시간은 일정 앞뒤로 바쁜 시간을 늘린다', () {
    final r = RecommendationEngine.recommend(
      memberIds: ['a'],
      busyBlocks: [busy('a', 12, 13)],
      condition: oneDay(buffer: 30),
      now: now,
    );
    expect(r.first.map((s) => (s.startMinute, s.endMinute)), [
      (9 * 60, 11 * 60 + 30),
      (13 * 60 + 30, 18 * 60),
    ]);
  });

  test('전날 밤 일정의 완충 시간이 다음 날로 넘어온다', () {
    final sunday = monday.subtract(const Duration(days: 1));
    final r = RecommendationEngine.recommend(
      memberIds: ['a'],
      busyBlocks: [
        BusyBlock(
          userId: 'a',
          start: sunday.add(const Duration(hours: 23)),
          end: monday,
        ),
      ],
      condition: oneDay(start: 0, end: 3, buffer: 60),
      now: now,
    );
    expect(r.first.single.startMinute, 60);
  });

  test('허용 요일이 아니면 추천하지 않음', () {
    final c = MeetingCondition(
      startDate: monday,
      endDate: monday.add(const Duration(days: 6)),
      weekdays: {DateTime.saturday},
      dayStartMinute: 9 * 60,
      dayEndMinute: 12 * 60,
    );
    final r = RecommendationEngine.recommend(
      memberIds: ['a'],
      busyBlocks: [],
      condition: c,
      now: now,
    );
    expect(r.first, hasLength(1));
    expect(r.first.single.date.weekday, DateTime.saturday);
  });

  test('3순위는 참석 인원 많은 순으로 최대 5개', () {
    // 5명 중 매일 3명이 하루 종일 바쁨 → 매일 2명 가능 구간 (3순위)
    final days = List.generate(7, (i) => monday.add(Duration(days: i)));
    final blocks = <BusyBlock>[
      for (final d in days)
        for (final uid in ['a', 'b', 'c']) busy(uid, 9, 18, day: d),
    ];
    final r = RecommendationEngine.recommend(
      memberIds: ['a', 'b', 'c', 'd', 'e'],
      busyBlocks: blocks,
      condition: MeetingCondition(
        startDate: monday,
        endDate: days.last,
        dayStartMinute: 9 * 60,
        dayEndMinute: 18 * 60,
      ),
      now: now,
    );
    expect(r.first, isEmpty);
    expect(r.second, isEmpty);
    expect(r.third, hasLength(RecommendationEngine.thirdPriorityLimit));
  });

  test('오늘은 현재 시각 이후만 추천', () {
    final r = RecommendationEngine.recommend(
      memberIds: ['a'],
      busyBlocks: [],
      condition: oneDay(),
      now: monday.add(const Duration(hours: 13, minutes: 3)),
    );
    expect(r.first.single.startMinute, 13 * 60 + 10);
  });

  test('불가능한 날(종일 블록)이면 그날은 그 팀원이 전 시간 불가', () {
    final r = RecommendationEngine.recommend(
      memberIds: ['a', 'b'],
      busyBlocks: [
        BusyBlock(
          userId: 'b',
          start: monday,
          end: DateTime(monday.year, monday.month, monday.day + 1),
        ),
      ],
      condition: oneDay(buffer: 30),
      now: now,
    );
    expect(r.first, isEmpty);
    expect(r.second, hasLength(1));
    expect(r.second.single.startMinute, 9 * 60);
    expect(r.second.single.endMinute, 18 * 60);
    expect(r.second.single.unavailableIds, ['b']);
  });
}
