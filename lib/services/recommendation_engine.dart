import '../models/meeting_condition.dart';
import '../utils/date_utils.dart';

/// 추천 계산에 사용하는 "바쁜 시간" 한 덩어리
class BusyBlock {
  final String userId;
  final DateTime start;
  final DateTime end;

  const BusyBlock({
    required this.userId,
    required this.start,
    required this.end,
  });
}

/// 추천된 모임 가능 시간대
class MeetingSlot {
  final DateTime date;
  final int startMinute;
  final int endMinute;
  final List<String> availableIds;
  final List<String> unavailableIds;

  /// 1: 전원 가능, 2: 1명만 불가, 3: 그 외 상위 추천
  final int priority;

  const MeetingSlot({
    required this.date,
    required this.startMinute,
    required this.endMinute,
    required this.availableIds,
    required this.unavailableIds,
    required this.priority,
  });

  int get duration => endMinute - startMinute;
  int get availableCount => availableIds.length;
  int get totalMembers => availableIds.length + unavailableIds.length;

  DateTime get start => date.add(Duration(minutes: startMinute));
}

class RecommendationResult {
  final List<MeetingSlot> first;
  final List<MeetingSlot> second;
  final List<MeetingSlot> third;

  const RecommendationResult({
    required this.first,
    required this.second,
    required this.third,
  });

  bool get isEmpty => first.isEmpty && second.isEmpty && third.isEmpty;
  int get totalCount => first.length + second.length + third.length;
}

/// 팀원 일정과 조건을 바탕으로 모임 시간을 추천합니다.
///
/// 동작 방식
/// 1. 조건의 날짜 범위 중 허용 요일인 날만 검사합니다.
/// 2. 각 날짜의 '가능 시간 범위' 안에서, 팀원별 바쁜 시간(완충 시간 포함)의
///    경계 지점으로 하루를 잘게 나눕니다.
/// 3. 참석 불가 인원 구성이 같은 연속 구간을 하나로 합칩니다.
/// 4. 최소 모임 시간 이상인 구간만 남기고 우선순위를 매깁니다.
///    - 1순위: 모든 팀원이 가능
///    - 2순위: 정확히 1명만 불가
///    - 3순위: 나머지 중 참석 가능 인원이 많은 순 → 긴 순 → 빠른 순 상위 [thirdPriorityLimit]개
class RecommendationEngine {
  static const int thirdPriorityLimit = 5;

  /// 오늘 일정 추천 시 현재 시각 이후만 추천하며, 이 단위(분)로 올림합니다.
  static const int nowRoundingMinutes = 10;

  static RecommendationResult recommend({
    required List<String> memberIds,
    required List<BusyBlock> busyBlocks,
    required MeetingCondition condition,
    DateTime? now,
  }) {
    final first = <MeetingSlot>[];
    final second = <MeetingSlot>[];
    final third = <MeetingSlot>[];

    if (memberIds.isEmpty ||
        condition.dayStartMinute >= condition.dayEndMinute ||
        condition.endDate.isBefore(condition.startDate)) {
      return RecommendationResult(first: first, second: second, third: third);
    }

    final current = now ?? DateTime.now();
    final today = dateOnly(current);
    final buffer = condition.bufferMinutes < 0 ? 0 : condition.bufferMinutes;
    final minDuration = condition.minimumDuration < 1
        ? 1
        : condition.minimumDuration;

    // 팀원별 바쁜 시간 묶기
    final blocksByMember = <String, List<BusyBlock>>{
      for (final id in memberIds) id: [],
    };
    for (final block in busyBlocks) {
      blocksByMember[block.userId]?.add(block);
    }

    for (
      var date = dateOnly(condition.startDate);
      !date.isAfter(condition.endDate);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      if (!condition.weekdays.contains(date.weekday)) continue;
      if (date.isBefore(today)) continue;

      var windowStart = condition.dayStartMinute;
      final windowEnd = condition.dayEndMinute;

      // 오늘이라면 지금 이후 시간만
      if (isSameDate(date, today)) {
        final nowMinute = current.hour * 60 + current.minute;
        final rounded =
            ((nowMinute + nowRoundingMinutes - 1) ~/ nowRoundingMinutes) *
            nowRoundingMinutes;
        if (rounded > windowStart) windowStart = rounded;
      }
      if (windowEnd - windowStart < minDuration) continue;

      // 팀원별 그날의 바쁜 구간 (분 단위, 완충 시간 포함, 가능 범위로 자름)
      final busyByMember = <String, List<List<int>>>{};
      final breakpoints = <int>{windowStart, windowEnd};

      for (final id in memberIds) {
        final intervals = <List<int>>[];
        for (final block in blocksByMember[id]!) {
          var s = block.start.difference(date).inMinutes - buffer;
          var e = block.end.difference(date).inMinutes + buffer;
          if (s < windowStart) s = windowStart;
          if (e > windowEnd) e = windowEnd;
          if (s >= e) continue;
          intervals.add([s, e]);
          breakpoints
            ..add(s)
            ..add(e);
        }
        busyByMember[id] = intervals;
      }

      final points = breakpoints.toList()..sort();

      // 경계 지점 사이 조각마다 참석 불가 인원을 구하고, 같은 구성끼리 합치기
      int? segStart;
      List<String>? segUnavailable;

      void flush(int segEnd) {
        final start = segStart;
        final unavailable = segUnavailable;
        if (start == null || unavailable == null) return;
        _emit(
          date: date,
          start: start,
          end: segEnd,
          memberIds: memberIds,
          unavailable: unavailable,
          minDuration: minDuration,
          first: first,
          second: second,
          third: third,
        );
      }

      for (var i = 0; i < points.length - 1; i++) {
        final p = points[i];
        final unavailable = <String>[
          for (final id in memberIds)
            if (busyByMember[id]!.any((iv) => iv[0] <= p && iv[1] > p)) id,
        ];

        if (segUnavailable != null &&
            _sameMembers(segUnavailable, unavailable)) {
          continue; // 이어지는 같은 구간
        }
        flush(p);
        segStart = p;
        segUnavailable = unavailable;
      }
      flush(windowEnd);
    }

    int chronological(MeetingSlot a, MeetingSlot b) {
      final c = a.date.compareTo(b.date);
      if (c != 0) return c;
      return a.startMinute.compareTo(b.startMinute);
    }

    first.sort(chronological);
    second.sort(chronological);
    third.sort((a, b) {
      final byCount = b.availableCount.compareTo(a.availableCount);
      if (byCount != 0) return byCount;
      final byDuration = b.duration.compareTo(a.duration);
      if (byDuration != 0) return byDuration;
      return chronological(a, b);
    });

    return RecommendationResult(
      first: first,
      second: second,
      third: third.take(thirdPriorityLimit).toList(),
    );
  }

  static void _emit({
    required DateTime date,
    required int start,
    required int end,
    required List<String> memberIds,
    required List<String> unavailable,
    required int minDuration,
    required List<MeetingSlot> first,
    required List<MeetingSlot> second,
    required List<MeetingSlot> third,
  }) {
    if (end - start < minDuration) return;

    final available = [
      for (final id in memberIds)
        if (!unavailable.contains(id)) id,
    ];
    if (available.isEmpty) return;

    final priority = unavailable.isEmpty
        ? 1
        : unavailable.length == 1
        ? 2
        : 3;

    final slot = MeetingSlot(
      date: date,
      startMinute: start,
      endMinute: end,
      availableIds: available,
      unavailableIds: List.unmodifiable(unavailable),
      priority: priority,
    );

    switch (priority) {
      case 1:
        first.add(slot);
      case 2:
        second.add(slot);
      default:
        third.add(slot);
    }
  }

  static bool _sameMembers(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
