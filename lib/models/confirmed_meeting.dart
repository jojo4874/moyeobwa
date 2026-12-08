import '../utils/date_utils.dart';

/// 팀에서 확정한 모임 일정
class ConfirmedMeeting {
  final String id;
  final String teamId;
  String title;
  DateTime date;
  int startMinute;
  int endMinute;

  /// 확정 당시 참석 가능/불가 팀원
  List<String> attendeeIds;
  List<String> absenteeIds;

  /// 확정 당시 추천 우선순위 (1, 2, 3)
  int priority;

  ConfirmedMeeting({
    required this.id,
    required this.teamId,
    required this.title,
    required DateTime date,
    required this.startMinute,
    required this.endMinute,
    required this.attendeeIds,
    required this.absenteeIds,
    required this.priority,
  }) : date = dateOnly(date);

  DateTime get start => date.add(Duration(minutes: startMinute));
  DateTime get end => date.add(Duration(minutes: endMinute));
  int get duration => endMinute - startMinute;
  int get totalMembers => attendeeIds.length + absenteeIds.length;

  Map<String, dynamic> toMap() => {
    'teamId': teamId,
    'title': title,
    'date': date.toIso8601String(),
    'startMinute': startMinute,
    'endMinute': endMinute,
    'attendeeIds': attendeeIds,
    'absenteeIds': absenteeIds,
    'priority': priority,
  };

  factory ConfirmedMeeting.fromMap(String id, Map<String, dynamic> map) =>
      ConfirmedMeeting(
        id: id,
        teamId: map['teamId'] as String,
        title: map['title'] as String? ?? '',
        date: DateTime.parse(map['date'] as String),
        startMinute: map['startMinute'] as int,
        endMinute: map['endMinute'] as int,
        attendeeIds: (map['attendeeIds'] as List).cast<String>(),
        absenteeIds: (map['absenteeIds'] as List).cast<String>(),
        priority: map['priority'] as int? ?? 1,
      );
}
