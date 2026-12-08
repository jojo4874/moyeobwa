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

  AppUser({
    required this.id,
    required this.name,
    this.hideAllDetails = false,
    this.defaultPrivate = false,
  });

  Map<String, dynamic> toMap() => {
    'name': name,
    'hideAllDetails': hideAllDetails,
    'defaultPrivate': defaultPrivate,
  };

  factory AppUser.fromMap(String id, Map<String, dynamic> map) => AppUser(
    id: id,
    name: map['name'] as String? ?? '',
    hideAllDetails: map['hideAllDetails'] as bool? ?? false,
    defaultPrivate: map['defaultPrivate'] as bool? ?? false,
  );
}
