import 'meeting_condition.dart';

/// 팀(방)
///
/// Firebase 연동 시 `teams/{teamId}` 문서로 저장하고,
/// [inviteCode]로 where 쿼리하여 팀 참여를 처리하는 구조를 전제로 합니다.
class Team {
  final String id;
  String name;
  final String inviteCode;
  final String ownerId;
  final List<String> memberIds;

  /// 일정 입력을 완료했다고 표시한 팀원
  final List<String> readyMemberIds;

  /// 마지막으로 저장된 추천 조건 (팀원 모두가 공유)
  MeetingCondition? condition;

  final DateTime createdAt;

  Team({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.ownerId,
    required this.memberIds,
    List<String>? readyMemberIds,
    this.condition,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       readyMemberIds = readyMemberIds ?? [];

  int get memberCount => memberIds.length;

  bool isReady(String uid) => readyMemberIds.contains(uid);

  /// 아직 일정 입력을 완료하지 않은 팀원
  List<String> get notReadyMemberIds =>
      memberIds.where((m) => !readyMemberIds.contains(m)).toList();

  Map<String, dynamic> toMap() => {
    'name': name,
    'inviteCode': inviteCode,
    'ownerId': ownerId,
    'memberIds': memberIds,
    'readyMemberIds': readyMemberIds,
    'condition': condition?.toMap(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory Team.fromMap(String id, Map<String, dynamic> map) => Team(
    id: id,
    name: map['name'] as String,
    inviteCode: map['inviteCode'] as String,
    ownerId: map['ownerId'] as String,
    memberIds: (map['memberIds'] as List).cast<String>(),
    readyMemberIds: (map['readyMemberIds'] as List? ?? []).cast<String>(),
    condition: map['condition'] == null
        ? null
        : MeetingCondition.fromMap(
            Map<String, dynamic>.from(map['condition'] as Map),
          ),
    createdAt: DateTime.tryParse(map['createdAt'] as String? ?? ''),
  );
}
