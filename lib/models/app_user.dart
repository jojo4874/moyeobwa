/// 앱 사용자
///
/// Firebase 연동 시 Firebase Auth의 uid를 [id]로 사용하고
/// `users/{uid}` 문서에 저장하는 것을 전제로 설계했습니다.
class AppUser {
  final String id;
  String name;

  /// true면 내 모든 일정의 상세 내용(제목)을 팀원에게 숨깁니다.
  /// (일정이 있는 시간 자체는 추천 계산에 그대로 반영됩니다.)
  bool hideAllDetails;

  /// 새 일정을 등록할 때 기본으로 비공개 처리할지 여부
  bool defaultPrivate;

  /// 하루 종일 참석이 불가능한 날 ('2026-12-25' 형식)
  /// 추천 계산에서 그날은 이 사람이 하루 종일 바쁜 것으로 봅니다.
  Set<String> blockedDays;

  AppUser({
    required this.id,
    required this.name,
    this.hideAllDetails = false,
    this.defaultPrivate = false,
    Set<String>? blockedDays,
  }) : blockedDays = blockedDays ?? {};

  /// 날짜 → 'yyyy-MM-dd'
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  bool isBlocked(DateTime day) => blockedDays.contains(dayKey(day));

  Map<String, dynamic> toMap() => {
    'name': name,
    'hideAllDetails': hideAllDetails,
    'defaultPrivate': defaultPrivate,
    'blockedDays': blockedDays.toList()..sort(),
  };

  factory AppUser.fromMap(String id, Map<String, dynamic> map) => AppUser(
    id: id,
    name: map['name'] as String? ?? '',
    hideAllDetails: map['hideAllDetails'] as bool? ?? false,
    defaultPrivate: map['defaultPrivate'] as bool? ?? false,
    blockedDays: (map['blockedDays'] as List? ?? []).cast<String>().toSet(),
  );
}
