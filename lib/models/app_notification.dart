import 'package:cloud_firestore/cloud_firestore.dart';

/// 알림 종류
enum NotificationType {
  memberJoined, // 팀원 참여
  memberLeft, // 팀원 나감
  meetingConfirmed, // 모임 확정
  meetingChanged, // 모임 변경
  meetingCanceled, // 모임 취소
  scheduleRequest, // 일정 입력 요청
  scheduleReady, // 팀원이 일정 입력 완료
  unknown;

  static NotificationType parse(String? name) =>
      NotificationType.values.firstWhere(
        (t) => t.name == name,
        orElse: () => NotificationType.unknown,
      );
}

/// 앱 안 알림 (users/{uid}/notifications/{id})
class AppNotification {
  final String id;
  final NotificationType type;
  final String teamId;
  final String teamName;
  final String actorId;
  final String message;
  final DateTime createdAt;
  final bool read;

  const AppNotification({
    required this.id,
    required this.type,
    required this.teamId,
    required this.teamName,
    required this.actorId,
    required this.message,
    required this.createdAt,
    required this.read,
  });

  factory AppNotification.fromMap(String id, Map<String, dynamic> map) {
    final ts = map['createdAt'];
    return AppNotification(
      id: id,
      type: NotificationType.parse(map['type'] as String?),
      teamId: map['teamId'] as String? ?? '',
      teamName: map['teamName'] as String? ?? '',
      actorId: map['actorId'] as String? ?? '',
      message: map['message'] as String? ?? '',
      // 서버 시간이 아직 확정되지 않은 직후에는 null일 수 있음
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
      read: map['read'] as bool? ?? false,
    );
  }
}
