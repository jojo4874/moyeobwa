import '../utils/date_utils.dart';

/// 사용자가 달력에 등록한 개인 일정
///
/// 하루 안에서의 시간을 분 단위(0 ~ 1440)로 저장합니다.
/// 예) 09:30 → 570, 24:00 → 1440
class Schedule {
  final String id;
  final String ownerId;
  String title;
  DateTime date; // 시간 정보 없이 날짜만 사용
  int startMinute;
  int endMinute;
  bool isPrivate;

  /// 일괄 등록으로 함께 만들어진 일정 묶음 id (반복 일정 전체 삭제에 사용)
  final String? groupId;

  Schedule({
    required this.id,
    required this.ownerId,
    required this.title,
    required DateTime date,
    required this.startMinute,
    required this.endMinute,
    this.isPrivate = false,
    this.groupId,
  }) : date = dateOnly(date);

  DateTime get start => date.add(Duration(minutes: startMinute));
  DateTime get end => date.add(Duration(minutes: endMinute));
  int get duration => endMinute - startMinute;

  Map<String, dynamic> toMap() => {
    'ownerId': ownerId,
    'title': title,
    'date': date.toIso8601String(),
    'startMinute': startMinute,
    'endMinute': endMinute,
    'isPrivate': isPrivate,
    'groupId': groupId,
  };

  factory Schedule.fromMap(String id, Map<String, dynamic> map) => Schedule(
    id: id,
    ownerId: map['ownerId'] as String,
    title: map['title'] as String? ?? '',
    date: DateTime.parse(map['date'] as String),
    startMinute: map['startMinute'] as int,
    endMinute: map['endMinute'] as int,
    isPrivate: map['isPrivate'] as bool? ?? false,
    groupId: map['groupId'] as String?,
  );
}
