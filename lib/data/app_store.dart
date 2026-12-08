import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/confirmed_meeting.dart';
import '../models/meeting_condition.dart';
import '../models/schedule.dart';
import '../models/team.dart';
import '../services/recommendation_engine.dart';
import '../utils/date_utils.dart';

enum JoinTeamResult { joined, alreadyJoined, notFound }

/// 앱 전체 데이터 저장소 (현재는 메모리 + 목업 데이터)
///
/// 모든 화면은 이 클래스만 통해 데이터를 읽고 씁니다.
/// Firebase 연동 시 이 클래스 내부 구현만 Firestore 호출로 바꾸면
/// 화면 코드는 거의 수정하지 않아도 되도록 설계했습니다.
///
/// 권장 Firestore 구조
/// - users/{uid}                       : AppUser
/// - users/{uid}/schedules/{id}        : Schedule
/// - teams/{teamId}                    : Team (inviteCode 필드로 참여 코드 조회)
/// - teams/{teamId}/meetings/{id}      : ConfirmedMeeting
class AppStore extends ChangeNotifier {
  AppStore._() {
    _seed();
  }

  static final AppStore instance = AppStore._();

  final Random _random = Random();
  int _idCounter = 0;

  late AppUser _me;
  final Map<String, AppUser> _users = {};
  final List<Schedule> _schedules = [];
  final List<Team> _teams = [];
  final List<ConfirmedMeeting> _meetings = [];

  String _newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

  // ───────────────────────── 사용자 ─────────────────────────

  AppUser get me => _me;

  AppUser? userById(String id) => _users[id];

  String userName(String id) => _users[id]?.name ?? '알 수 없음';

  void updateMyProfile({
    String? name,
    bool? hideAllDetails,
    bool? defaultPrivate,
  }) {
    if (name != null && name.trim().isNotEmpty) _me.name = name.trim();
    if (hideAllDetails != null) _me.hideAllDetails = hideAllDetails;
    if (defaultPrivate != null) _me.defaultPrivate = defaultPrivate;
    notifyListeners();
  }

  // ───────────────────────── 개인 일정 ─────────────────────────

  List<Schedule> schedulesOf(String userId) =>
      _schedules.where((s) => s.ownerId == userId).toList();

  List<Schedule> get mySchedules => schedulesOf(_me.id);

  List<Schedule> schedulesOn(String userId, DateTime day) {
    final list =
        _schedules
            .where((s) => s.ownerId == userId && isSameDate(s.date, day))
            .toList()
          ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    return list;
  }

  Schedule? scheduleById(String id) {
    for (final s in _schedules) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// 다른 사람에게 일정 제목을 보여줘도 되는지
  bool isDetailVisible(Schedule s) {
    if (s.ownerId == _me.id) return true;
    final owner = _users[s.ownerId];
    return !s.isPrivate && !(owner?.hideAllDetails ?? false);
  }

  void addSchedule({
    required String title,
    required DateTime date,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
  }) {
    _schedules.add(
      Schedule(
        id: _newId('s'),
        ownerId: _me.id,
        title: title,
        date: date,
        startMinute: startMinute,
        endMinute: endMinute,
        isPrivate: isPrivate,
      ),
    );
    notifyListeners();
  }

  /// 일정 일괄 등록. 등록된 개수를 반환합니다.
  int addSchedulesBulk({
    required String title,
    required List<DateTime> dates,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
  }) {
    final groupId = _newId('g');
    for (final date in dates) {
      _schedules.add(
        Schedule(
          id: _newId('s'),
          ownerId: _me.id,
          title: title,
          date: date,
          startMinute: startMinute,
          endMinute: endMinute,
          isPrivate: isPrivate,
          groupId: groupId,
        ),
      );
    }
    notifyListeners();
    return dates.length;
  }

  void updateSchedule(
    String id, {
    required String title,
    required DateTime date,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
  }) {
    final s = scheduleById(id);
    if (s == null) return;
    s
      ..title = title
      ..date = dateOnly(date)
      ..startMinute = startMinute
      ..endMinute = endMinute
      ..isPrivate = isPrivate;
    notifyListeners();
  }

  void deleteSchedule(String id) {
    _schedules.removeWhere((s) => s.id == id);
    notifyListeners();
  }

  int groupSize(String groupId) =>
      _schedules.where((s) => s.groupId == groupId).length;

  void deleteScheduleGroup(String groupId) {
    _schedules.removeWhere((s) => s.groupId == groupId);
    notifyListeners();
  }

  // ───────────────────────── 팀 ─────────────────────────

  /// 내가 참여 중인 팀
  List<Team> get myTeams =>
      _teams.where((t) => t.memberIds.contains(_me.id)).toList();

  Team? teamById(String id) {
    for (final t in _teams) {
      if (t.id == id) return t;
    }
    return null;
  }

  Team createTeam(String name) {
    String code;
    do {
      code = (100000 + _random.nextInt(900000)).toString();
    } while (_teams.any((t) => t.inviteCode == code));

    final team = Team(
      id: _newId('t'),
      name: name,
      inviteCode: code,
      ownerId: _me.id,
      memberIds: [_me.id],
    );
    _teams.add(team);
    notifyListeners();
    return team;
  }

  Team? teamByCode(String code) {
    for (final t in _teams) {
      if (t.inviteCode == code) return t;
    }
    return null;
  }

  JoinTeamResult joinTeam(String code) {
    final team = teamByCode(code);
    if (team == null) return JoinTeamResult.notFound;
    if (team.memberIds.contains(_me.id)) return JoinTeamResult.alreadyJoined;
    team.memberIds.add(_me.id);
    notifyListeners();
    return JoinTeamResult.joined;
  }

  void renameTeam(String teamId, String name) {
    teamById(teamId)?.name = name;
    notifyListeners();
  }

  /// 팀 나가기. 마지막 팀원이 나가면 팀을 삭제합니다.
  void leaveTeam(String teamId) {
    final team = teamById(teamId);
    if (team == null) return;
    team.memberIds.remove(_me.id);
    if (team.memberIds.isEmpty) {
      _teams.remove(team);
      _meetings.removeWhere((m) => m.teamId == teamId);
    }
    notifyListeners();
  }

  void saveCondition(String teamId, MeetingCondition condition) {
    teamById(teamId)?.condition = condition.copy();
    notifyListeners();
  }

  // ───────────────────────── 확정된 모임 ─────────────────────────

  List<ConfirmedMeeting> meetingsOf(String teamId) =>
      _meetings.where((m) => m.teamId == teamId).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  /// 내가 속한 모든 팀의 확정 모임
  List<ConfirmedMeeting> get myMeetings {
    final ids = myTeams.map((t) => t.id).toSet();
    return _meetings.where((m) => ids.contains(m.teamId)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  List<ConfirmedMeeting> myMeetingsOn(DateTime day) =>
      myMeetings.where((m) => isSameDate(m.date, day)).toList();

  /// 특정 사용자가 속한 팀들의 확정 모임 중 해당 날짜의 것
  List<ConfirmedMeeting> meetingsOfUserOn(String userId, DateTime day) {
    final teamIds = _teams
        .where((t) => t.memberIds.contains(userId))
        .map((t) => t.id)
        .toSet();
    return _meetings
        .where((m) => teamIds.contains(m.teamId) && isSameDate(m.date, day))
        .toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  }

  ConfirmedMeeting? meetingById(String id) {
    for (final m in _meetings) {
      if (m.id == id) return m;
    }
    return null;
  }

  ConfirmedMeeting confirmMeeting({
    required String teamId,
    required String title,
    required DateTime date,
    required int startMinute,
    required int endMinute,
    required List<String> attendeeIds,
    required List<String> absenteeIds,
    required int priority,
    String? replaceMeetingId,
  }) {
    final existing = replaceMeetingId == null
        ? null
        : meetingById(replaceMeetingId);
    if (existing != null) {
      existing
        ..title = title
        ..date = dateOnly(date)
        ..startMinute = startMinute
        ..endMinute = endMinute
        ..attendeeIds = attendeeIds
        ..absenteeIds = absenteeIds
        ..priority = priority;
      notifyListeners();
      return existing;
    }

    final meeting = ConfirmedMeeting(
      id: _newId('m'),
      teamId: teamId,
      title: title,
      date: date,
      startMinute: startMinute,
      endMinute: endMinute,
      attendeeIds: attendeeIds,
      absenteeIds: absenteeIds,
      priority: priority,
    );
    _meetings.add(meeting);
    notifyListeners();
    return meeting;
  }

  void cancelMeeting(String meetingId) {
    _meetings.removeWhere((m) => m.id == meetingId);
    notifyListeners();
  }

  // ───────────────────────── 추천 ─────────────────────────

  /// 팀원들의 바쁜 시간 목록
  /// - 개인 일정 전체 (비공개 일정 포함)
  /// - 팀원이 속한 '다른 팀'에서 확정된 모임
  ///   (수정 중인 모임 [excludeMeetingId]는 제외)
  List<BusyBlock> busyBlocksFor(Team team, {String? excludeMeetingId}) {
    final members = team.memberIds.toSet();
    final blocks = <BusyBlock>[
      for (final s in _schedules)
        if (members.contains(s.ownerId))
          BusyBlock(userId: s.ownerId, start: s.start, end: s.end),
    ];

    for (final m in _meetings) {
      if (m.id == excludeMeetingId) continue;
      final meetingTeam = teamById(m.teamId);
      if (meetingTeam == null) continue;
      for (final uid in meetingTeam.memberIds) {
        if (members.contains(uid)) {
          blocks.add(BusyBlock(userId: uid, start: m.start, end: m.end));
        }
      }
    }
    return blocks;
  }

  RecommendationResult recommend(
    Team team,
    MeetingCondition condition, {
    String? excludeMeetingId,
  }) {
    return RecommendationEngine.recommend(
      memberIds: team.memberIds,
      busyBlocks: busyBlocksFor(team, excludeMeetingId: excludeMeetingId),
      condition: condition,
    );
  }

  // ───────────────────────── 데모 데이터 ─────────────────────────

  /// 데모 데이터로 초기화
  void resetDemoData() {
    _users.clear();
    _schedules.clear();
    _teams.clear();
    _meetings.clear();
    _seed();
    notifyListeners();
  }

  void _seed() {
    _me = AppUser(id: 'me', name: '사용자');
    final others = [
      AppUser(id: 'u1', name: '김민준'),
      AppUser(id: 'u2', name: '이서연'),
      AppUser(id: 'u3', name: '박지호', hideAllDetails: true),
      AppUser(id: 'u4', name: '최유나'),
      AppUser(id: 'u5', name: '정하은'),
    ];
    _users[_me.id] = _me;
    for (final u in others) {
      _users[u.id] = u;
    }

    // 주간 반복 일정 (요일, 시작, 종료, 제목, 비공개)
    final weekly = <String, List<(int, int, int, String, bool)>>{
      'me': [
        (1, 9 * 60, 12 * 60, '자료구조 수업', false),
        (3, 13 * 60, 15 * 60, '운영체제 수업', false),
        (5, 10 * 60, 12 * 60, '자바 수업', false),
        (2, 18 * 60, 21 * 60, '아르바이트', true),
      ],
      'u1': [
        (1, 13 * 60, 17 * 60, '전공 수업', false),
        (2, 9 * 60, 12 * 60, '교양 수업', false),
        (3, 14 * 60, 18 * 60, '동아리', false),
        (4, 9 * 60, 12 * 60, '전공 수업', false),
        (5, 13 * 60, 16 * 60, '스터디', true),
      ],
      'u2': [
        (1, 9 * 60, 11 * 60, '영어 수업', false),
        (2, 14 * 60, 18 * 60, '실험', false),
        (3, 9 * 60, 12 * 60, '전공 수업', false),
        (4, 13 * 60, 17 * 60, '아르바이트', false),
        (5, 10 * 60, 12 * 60, '전공 수업', false),
      ],
      'u3': [
        (1, 14 * 60, 18 * 60, '수업', false),
        (2, 9 * 60, 11 * 60, '수업', false),
        (3, 13 * 60, 17 * 60, '수업', false),
        (4, 9 * 60, 11 * 60, '수업', false),
        (5, 14 * 60, 18 * 60, '수업', false),
      ],
      'u4': [
        (1, 10 * 60, 13 * 60, '전공 수업', false),
        (3, 10 * 60, 13 * 60, '전공 수업', false),
        (6, 10 * 60, 18 * 60, '아르바이트', false),
      ],
      'u5': [
        (2, 13 * 60, 16 * 60, '전공 수업', false),
        (4, 13 * 60, 16 * 60, '전공 수업', false),
        (7, 12 * 60, 20 * 60, '아르바이트', false),
      ],
    };

    final firstMonday = mondayOf(DateTime.now())
        .subtract(const Duration(days: 7));
    weekly.forEach((uid, items) {
      for (final (weekday, start, end, title, private) in items) {
        final groupId = 'seed_${uid}_$weekday$start';
        for (var week = 0; week < 12; week++) {
          final date = firstMonday.add(Duration(days: week * 7 + weekday - 1));
          _schedules.add(
            Schedule(
              id: _newId('s'),
              ownerId: uid,
              title: title,
              date: date,
              startMinute: start,
              endMinute: end,
              isPrivate: private,
              groupId: groupId,
            ),
          );
        }
      }
    });

    // 단발성 일정
    final today = dateOnly(DateTime.now());
    _schedules.addAll([
      Schedule(
        id: _newId('s'),
        ownerId: 'me',
        title: '치과 예약',
        date: today.add(const Duration(days: 3)),
        startMinute: 16 * 60,
        endMinute: 17 * 60,
      ),
      Schedule(
        id: _newId('s'),
        ownerId: 'u1',
        title: '가족 모임',
        date: today.add(const Duration(days: 5)),
        startMinute: 11 * 60,
        endMinute: 20 * 60,
      ),
    ]);

    _teams.addAll([
      Team(
        id: 't1',
        name: '2학년 프로젝트 팀',
        inviteCode: '123456',
        ownerId: 'me',
        memberIds: ['me', 'u1', 'u2', 'u3'],
      ),
      // 아직 참여하지 않은 팀 (참여 코드 테스트용: 246810)
      Team(
        id: 't2',
        name: '캡스톤 디자인 팀',
        inviteCode: '246810',
        ownerId: 'u4',
        memberIds: ['u3', 'u4', 'u5'],
      ),
    ]);
  }
}
