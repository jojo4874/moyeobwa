import '../utils/date_utils.dart';

/// 팀 모임 추천 조건
class MeetingCondition {
  /// 검색할 날짜 범위 (양 끝 포함)
  DateTime startDate;
  DateTime endDate;

  /// 허용 요일 (DateTime.monday(1) ~ DateTime.sunday(7))
  Set<int> weekdays;

  /// 하루 중 모임 가능한 시간 범위 (분 단위, 시작 < 종료)
  int dayStartMinute;
  int dayEndMinute;

  /// 최소 모임 시간 (분)
  int minimumDuration;

  /// 완충 시간 (분). 0이면 사용하지 않음.
  /// 설정하면 각 일정의 앞뒤로 n분까지 일정이 있는 것으로 간주합니다.
  int bufferMinutes;

  MeetingCondition({
    required DateTime startDate,
    required DateTime endDate,
    Set<int>? weekdays,
    this.dayStartMinute = 9 * 60,
    this.dayEndMinute = 22 * 60,
    this.minimumDuration = 60,
    this.bufferMinutes = 0,
  }) : startDate = dateOnly(startDate),
       endDate = dateOnly(endDate),
       weekdays = weekdays ?? {1, 2, 3, 4, 5, 6, 7};

  factory MeetingCondition.defaults() {
    final today = dateOnly(DateTime.now());
    return MeetingCondition(
      startDate: today,
      endDate: today.add(const Duration(days: 13)),
    );
  }

  MeetingCondition copy() => MeetingCondition(
    startDate: startDate,
    endDate: endDate,
    weekdays: {...weekdays},
    dayStartMinute: dayStartMinute,
    dayEndMinute: dayEndMinute,
    minimumDuration: minimumDuration,
    bufferMinutes: bufferMinutes,
  );

  Map<String, dynamic> toMap() => {
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'weekdays': weekdays.toList()..sort(),
    'dayStartMinute': dayStartMinute,
    'dayEndMinute': dayEndMinute,
    'minimumDuration': minimumDuration,
    'bufferMinutes': bufferMinutes,
  };

  factory MeetingCondition.fromMap(Map<String, dynamic> map) =>
      MeetingCondition(
        startDate: DateTime.parse(map['startDate'] as String),
        endDate: DateTime.parse(map['endDate'] as String),
        weekdays: (map['weekdays'] as List).cast<int>().toSet(),
        dayStartMinute: map['dayStartMinute'] as int,
        dayEndMinute: map['dayEndMinute'] as int,
        minimumDuration: map['minimumDuration'] as int,
        bufferMinutes: map['bufferMinutes'] as int? ?? 0,
      );
}
