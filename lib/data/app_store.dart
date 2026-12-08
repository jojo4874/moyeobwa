import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/confirmed_meeting.dart';
import '../models/meeting_condition.dart';
import '../models/schedule.dart';
import '../models/team.dart';
import '../services/recommendation_engine.dart';
import '../utils/date_utils.dart';

enum JoinTeamResult { joined, alreadyJoined, notFound }

/// 앱 전체 데이터 저장소 (Cloud Firestore 연동)
///
/// 화면은 이 클래스만 통해 데이터를 읽고 씁니다.
/// Firestore 실시간 리스너로 받은 데이터를 메모리에 보관하고,
/// 바뀔 때마다 [notifyListeners]로 화면을 갱신합니다.
/// 쓰기는 Firestore의 로컬 우선 반영(latency compensation) 덕분에
/// 기다리지 않아도 화면에 즉시 반영됩니다.
///
/// Firestore 구조 (보안 규칙: firestore.rules)
/// - users/{uid}                     이름, 공개 설정, teamIds
/// - users/{uid}/schedules/{id}      일정 시간 + publicTitle(공개일 때만 제목)
/// - users/{uid}/titles/{id}         일정 제목 (본인만 읽기 가능)
/// - teams/{teamId}                  팀 정보, memberIds, 추천 조건
/// - teams/{teamId}/meetings/{id}    확정된 모임
/// - inviteCodes/{code}              참여 코드 → teamId
class AppStore extends ChangeNotifier {
  AppStore._();

  static final AppStore instance = AppStore._();

  /// 한 번의 batch 쓰기 최대 작업 수 (Firestore 제한 500)
  static const int _batchLimit = 450;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  final Random _random = Random.secure();

  String? _uid;
  bool _ready = false;

  final Map<String, AppUser> _users = {};
  final Map<String, Map<String, Schedule>> _schedulesByUser = {};
  final Map<String, String> _myTitles = {};
  final Map<String, Team> _teams = {};
  final Map<String, Map<String, ConfirmedMeeting>> _meetingsByTeam = {};

  StreamSubscription? _titlesSub;
  StreamSubscription? _teamsSub;
  final Map<String, StreamSubscription> _userSubs = {};
  final Map<String, StreamSubscription> _scheduleSubs = {};
  final Map<String, StreamSubscription> _meetingSubs = {};

  final StreamController<String> _errors = StreamController.broadcast();

  /// 쓰기/읽기 실패 메시지 (화면에서 스낵바로 표시)
  Stream<String> get errors => _errors.stream;

  /// 로그인 후 첫 데이터를 받아왔는지
  bool get isReady => _ready;

  // ───────────────────────── 시작 / 종료 ─────────────────────────

  /// 로그인한 사용자의 데이터 구독 시작
  Future<void> start(User user) async {
    if (_uid == user.uid) return;
    await stop();
    _uid = user.uid;

    try {
      final ref = _userRef(user.uid);
      final snap = await ref.get();
      if (!snap.exists) {
        await ref.set({
          'name': _initialName(user),
          'hideAllDetails': false,
          'defaultPrivate': false,
          'teamIds': <String>[],
        });
        _users[user.uid] = AppUser(id: user.uid, name: _initialName(user));
      } else {
        _users[user.uid] = AppUser.fromMap(user.uid, snap.data()!);
      }
    } catch (e) {
      _report(e);
    }
    if (_uid != user.uid) return; // 그 사이 로그아웃됨

    _watchMember(user.uid);

    _titlesSub = _userRef(user.uid)
        .collection('titles')
        .snapshots()
        .listen((snap) {
          _myTitles
            ..clear()
            ..addEntries(
              snap.docs.map(
                (d) => MapEntry(d.id, d.data()['title'] as String? ?? ''),
              ),
            );
          for (final s in _schedulesByUser[user.uid]?.values ?? <Schedule>[]) {
            s.title = _myTitles[s.id] ?? s.title;
          }
          notifyListeners();
        }, onError: _report);

    _teamsSub = _db
        .collection('teams')
        .where('memberIds', arrayContains: user.uid)
        .snapshots()
        .listen(
          _onTeams,
          onError: (Object e) {
            _report(e);
            _setReady();
          },
        );
  }

  /// 로그아웃 시 구독 해제 및 데이터 비우기
  Future<void> stop() async {
    final subs = [
      ?_titlesSub,
      ?_teamsSub,
      ..._userSubs.values,
      ..._scheduleSubs.values,
      ..._meetingSubs.values,
    ];
    _titlesSub = null;
    _teamsSub = null;
    _userSubs.clear();
    _scheduleSubs.clear();
    _meetingSubs.clear();
    for (final s in subs) {
      await s.cancel();
    }

    _uid = null;
    _ready = false;
    _users.clear();
    _schedulesByUser.clear();
    _myTitles.clear();
    _teams.clear();
    _meetingsByTeam.clear();
    notifyListeners();
  }

  void _setReady() {
    if (_ready) return;
    _ready = true;
    notifyListeners();
  }

  String _initialName(User user) {
    final name = user.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = user.email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return '사용자';
  }

  void _onTeams(QuerySnapshot<Map<String, dynamic>> snap) {
    final uid = _uid;
    if (uid == null) return;

    _teams
      ..clear()
      ..addEntries(
        snap.docs.map((d) => MapEntry(d.id, Team.fromMap(d.id, d.data()))),
      );

    // 팀 모임 구독
    for (final teamId in _teams.keys) {
      _meetingSubs.putIfAbsent(teamId, () => _watchMeetings(teamId));
    }
    for (final teamId in _meetingSubs.keys.toList()) {
      if (!_teams.containsKey(teamId)) {
        _meetingSubs.remove(teamId)?.cancel();
        _meetingsByTeam.remove(teamId);
      }
    }

    // 팀원(나 포함) 정보와 일정 구독
    final members = {uid, for (final t in _teams.values) ...t.memberIds};
    for (final m in members) {
      _watchMember(m);
    }
    for (final m in _userSubs.keys.toList()) {
      if (!members.contains(m)) {
        _userSubs.remove(m)?.cancel();
        _scheduleSubs.remove(m)?.cancel();
        _users.remove(m);
        _schedulesByUser.remove(m);
      }
    }

    _ready = true;
    notifyListeners();
  }

  void _watchMember(String memberId) {
    if (_userSubs.containsKey(memberId)) return;

    _userSubs[memberId] = _userRef(memberId).snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) return;
      _users[memberId] = AppUser.fromMap(memberId, data);
      notifyListeners();
    }, onError: (Object e) => _ignorePermission(e));

    _scheduleSubs[memberId] = _userRef(memberId)
        .collection('schedules')
        .snapshots()
        .listen((snap) {
          _schedulesByUser[memberId] = {
            for (final d in snap.docs) d.id: _scheduleFromDoc(memberId, d),
          };
          notifyListeners();
        }, onError: (Object e) => _ignorePermission(e));
  }

  StreamSubscription _watchMeetings(String teamId) {
    return _db
        .collection('teams')
        .doc(teamId)
        .collection('meetings')
        .snapshots()
        .listen((snap) {
          _meetingsByTeam[teamId] = {
            for (final d in snap.docs)
              d.id: ConfirmedMeeting.fromMap(d.id, d.data()),
          };
          notifyListeners();
        }, onError: (Object e) => _ignorePermission(e));
  }

  Schedule _scheduleFromDoc(
    String ownerId,
    QueryDocumentSnapshot<Map<String, dynamic>> d,
  ) {
    final m = d.data();
    final publicTitle = m['publicTitle'] as String?;
    final isMine = ownerId == _uid;
    return Schedule(
      id: d.id,
      ownerId: ownerId,
      title: isMine
          ? (_myTitles[d.id] ?? publicTitle ?? '')
          : (publicTitle ?? ''),
      date: DateTime.parse(m['date'] as String),
      startMinute: m['startMinute'] as int,
      endMinute: m['endMinute'] as int,
      // 다른 사람 일정은 제목이 공개되지 않았으면 비공개로 취급
      isPrivate: isMine
          ? (m['isPrivate'] as bool? ?? false)
          : publicTitle == null,
      groupId: m['groupId'] as String?,
    );
  }

  // ───────────────────────── 오류 처리 ─────────────────────────

  void _report(Object e) {
    debugPrint('AppStore error: $e');
    _errors.add(_messageOf(e));
  }

  /// 팀을 나간 직후 등 권한이 사라진 리스너 오류는 조용히 무시
  void _ignorePermission(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') return;
    _report(e);
  }

  String _messageOf(Object e) {
    if (e is FirebaseException) {
      return switch (e.code) {
        'permission-denied' => '권한이 없습니다.',
        'unavailable' => '서버에 연결할 수 없습니다. 네트워크를 확인해 주세요.',
        _ => '오류가 발생했습니다. (${e.code})',
      };
    }
    return '오류가 발생했습니다.';
  }

  /// 기다리지 않는 쓰기의 오류를 잡아 알림
  void _fire(Future<void> future) {
    future.catchError(_report);
  }

  /// 많은 쓰기를 여러 batch로 나눠 커밋
  Future<void> _commitChunked(List<void Function(WriteBatch)> ops) async {
    for (var i = 0; i < ops.length; i += _batchLimit) {
      final batch = _db.batch();
      for (final op in ops.skip(i).take(_batchLimit)) {
        op(batch);
      }
      await batch.commit();
    }
  }

  DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _db.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> get _myRef => _userRef(_uid!);

  // ───────────────────────── 사용자 ─────────────────────────

  AppUser get me => _users[_uid] ?? AppUser(id: _uid ?? '', name: '');

  AppUser? userById(String id) => _users[id];

  String userName(String id) => _users[id]?.name ?? '알 수 없음';

  void updateMyProfile({
    String? name,
    bool? hideAllDetails,
    bool? defaultPrivate,
  }) {
    final update = <String, dynamic>{
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      'hideAllDetails': ?hideAllDetails,
      'defaultPrivate': ?defaultPrivate,
    };
    if (update.isEmpty) return;

    if (hideAllDetails != null && hideAllDetails != me.hideAllDetails) {
      // 모든 일정의 공개 제목을 함께 갱신
      final ops = <void Function(WriteBatch)>[
        (b) => b.update(_myRef, update),
        for (final s in mySchedules)
          (b) => b.update(_myRef.collection('schedules').doc(s.id), {
            'publicTitle': (hideAllDetails || s.isPrivate) ? null : s.title,
          }),
      ];
      _fire(_commitChunked(ops));
    } else {
      _fire(_myRef.update(update));
    }
  }

  // ───────────────────────── 개인 일정 ─────────────────────────

  List<Schedule> schedulesOf(String userId) =>
      _schedulesByUser[userId]?.values.toList() ?? [];

  List<Schedule> get mySchedules => _uid == null ? [] : schedulesOf(_uid!);

  List<Schedule> schedulesOn(String userId, DateTime day) {
    return schedulesOf(userId).where((s) => isSameDate(s.date, day)).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  }

  Schedule? scheduleById(String id) => _schedulesByUser[_uid]?[id];

  /// 다른 사람에게 일정 제목을 보여줘도 되는지
  bool isDetailVisible(Schedule s) => s.ownerId == _uid || !s.isPrivate;

  Map<String, dynamic> _scheduleData({
    required String title,
    required DateTime date,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
    String? groupId,
  }) => {
    'date': dateOnly(date).toIso8601String(),
    'startMinute': startMinute,
    'endMinute': endMinute,
    'isPrivate': isPrivate,
    'groupId': groupId,
    'publicTitle': (isPrivate || me.hideAllDetails) ? null : title,
  };

  void addSchedule({
    required String title,
    required DateTime date,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
  }) {
    final ref = _myRef.collection('schedules').doc();
    final batch = _db.batch()
      ..set(
        ref,
        _scheduleData(
          title: title,
          date: date,
          startMinute: startMinute,
          endMinute: endMinute,
          isPrivate: isPrivate,
        ),
      )
      ..set(_myRef.collection('titles').doc(ref.id), {'title': title});
    _fire(batch.commit());
  }

  /// 일정 일괄 등록. 등록할 개수를 반환합니다.
  int addSchedulesBulk({
    required String title,
    required List<DateTime> dates,
    required int startMinute,
    required int endMinute,
    required bool isPrivate,
  }) {
    final groupId = _myRef.collection('schedules').doc().id;
    final ops = <void Function(WriteBatch)>[];
    for (final date in dates) {
      final ref = _myRef.collection('schedules').doc();
      final data = _scheduleData(
        title: title,
        date: date,
        startMinute: startMinute,
        endMinute: endMinute,
        isPrivate: isPrivate,
        groupId: groupId,
      );
      ops
        ..add((b) => b.set(ref, data))
        ..add(
          (b) =>
              b.set(_myRef.collection('titles').doc(ref.id), {'title': title}),
        );
    }
    _fire(_commitChunked(ops));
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
    final old = scheduleById(id);
    final batch = _db.batch()
      ..set(
        _myRef.collection('schedules').doc(id),
        _scheduleData(
          title: title,
          date: date,
          startMinute: startMinute,
          endMinute: endMinute,
          isPrivate: isPrivate,
          groupId: old?.groupId,
        ),
      )
      ..set(_myRef.collection('titles').doc(id), {'title': title});
    _fire(batch.commit());
  }

  void deleteSchedule(String id) {
    final batch = _db.batch()
      ..delete(_myRef.collection('schedules').doc(id))
      ..delete(_myRef.collection('titles').doc(id));
    _fire(batch.commit());
  }

  int groupSize(String groupId) =>
      mySchedules.where((s) => s.groupId == groupId).length;

  void deleteScheduleGroup(String groupId) {
    final ids = mySchedules.where((s) => s.groupId == groupId).map((s) => s.id);
    final ops = <void Function(WriteBatch)>[
      for (final id in ids) ...[
        (b) => b.delete(_myRef.collection('schedules').doc(id)),
        (b) => b.delete(_myRef.collection('titles').doc(id)),
      ],
    ];
    _fire(_commitChunked(ops));
  }

  // ───────────────────────── 팀 ─────────────────────────

  /// 내가 참여 중인 팀 (생성 순)
  List<Team> get myTeams =>
      _teams.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  Team? teamById(String id) => _teams[id];

  /// 팀 생성 (참여 코드 중복 확인 포함)
  Future<Team> createTeam(String name) async {
    final uid = _uid!;
    final teamRef = _db.collection('teams').doc();
    final team = Team(
      id: teamRef.id,
      name: name,
      inviteCode: '',
      ownerId: uid,
      memberIds: [uid],
    );

    final code = await _db.runTransaction<String>((tx) async {
      for (var attempt = 0; attempt < 10; attempt++) {
        final code = (100000 + _random.nextInt(900000)).toString();
        final codeRef = _db.collection('inviteCodes').doc(code);
        if ((await tx.get(codeRef)).exists) continue;

        tx
          ..set(teamRef, {...team.toMap(), 'inviteCode': code})
          ..set(codeRef, {'teamId': teamRef.id, 'teamName': name})
          ..update(_myRef, {
            'teamIds': FieldValue.arrayUnion([teamRef.id]),
            'joiningTeam': teamRef.id,
          });
        return code;
      }
      throw StateError('참여 코드를 만들지 못했습니다. 다시 시도해 주세요.');
    });

    return Team(
      id: team.id,
      name: name,
      inviteCode: code,
      ownerId: uid,
      memberIds: [uid],
    );
  }

  /// 참여 코드로 팀 참여. 성공하면 팀 id와 이름을 함께 돌려줍니다.
  Future<(JoinTeamResult, String? teamId, String? teamName)> joinTeam(
    String code,
  ) async {
    final codeSnap = await _db.collection('inviteCodes').doc(code).get();
    final data = codeSnap.data();
    if (data == null) return (JoinTeamResult.notFound, null, null);

    final teamId = data['teamId'] as String;
    final teamName = data['teamName'] as String?;
    if (_teams.containsKey(teamId)) {
      return (JoinTeamResult.alreadyJoined, teamId, teamName);
    }

    final batch = _db.batch()
      ..update(_db.collection('teams').doc(teamId), {
        'memberIds': FieldValue.arrayUnion([_uid]),
      })
      ..update(_myRef, {
        'teamIds': FieldValue.arrayUnion([teamId]),
        'joiningTeam': teamId,
      });
    await batch.commit();
    return (JoinTeamResult.joined, teamId, teamName);
  }

  void renameTeam(String teamId, String name) {
    final team = _teams[teamId];
    if (team == null) return;
    final batch = _db.batch()
      ..update(_db.collection('teams').doc(teamId), {'name': name})
      ..update(_db.collection('inviteCodes').doc(team.inviteCode), {
        'teamName': name,
      });
    _fire(batch.commit());
  }

  /// 팀 나가기. 마지막 팀원이 나가면 팀과 모임, 참여 코드를 삭제합니다.
  /// 팀장이 나가면 다음 팀원에게 팀장을 넘깁니다.
  Future<void> leaveTeam(String teamId) async {
    final uid = _uid!;
    final team = _teams[teamId];
    if (team == null) return;
    final teamRef = _db.collection('teams').doc(teamId);
    final myUpdate = {
      'teamIds': FieldValue.arrayRemove([teamId]),
    };

    if (team.memberIds.length <= 1) {
      final meetings = await teamRef.collection('meetings').get();
      final ops = <void Function(WriteBatch)>[
        for (final m in meetings.docs) (b) => b.delete(m.reference),
      ];
      await _commitChunked(ops);
      final batch = _db.batch()
        ..delete(_db.collection('inviteCodes').doc(team.inviteCode))
        ..delete(teamRef)
        ..update(_myRef, myUpdate);
      await batch.commit();
      return;
    }

    final remaining = team.memberIds.where((m) => m != uid).toList();
    final batch = _db.batch()
      ..update(teamRef, {
        'memberIds': FieldValue.arrayRemove([uid]),
        if (team.ownerId == uid) 'ownerId': remaining.first,
      })
      ..update(_myRef, myUpdate);
    await batch.commit();
  }

  void saveCondition(String teamId, MeetingCondition condition) {
    _fire(
      _db.collection('teams').doc(teamId).update({
        'condition': condition.toMap(),
      }),
    );
  }

  // ───────────────────────── 확정된 모임 ─────────────────────────

  List<ConfirmedMeeting> meetingsOf(String teamId) =>
      (_meetingsByTeam[teamId]?.values.toList() ?? [])
        ..sort((a, b) => a.start.compareTo(b.start));

  /// 내가 속한 모든 팀의 확정 모임
  List<ConfirmedMeeting> get myMeetings =>
      _meetingsByTeam.values.expand((m) => m.values).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  List<ConfirmedMeeting> myMeetingsOn(DateTime day) =>
      myMeetings.where((m) => isSameDate(m.date, day)).toList();

  /// 특정 사용자가 속한 (내가 볼 수 있는) 팀들의 확정 모임 중 해당 날짜의 것
  List<ConfirmedMeeting> meetingsOfUserOn(String userId, DateTime day) {
    return [
      for (final t in _teams.values)
        if (t.memberIds.contains(userId))
          ...meetingsOf(t.id).where((m) => isSameDate(m.date, day)),
    ]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  }

  ConfirmedMeeting? meetingById(String id) {
    for (final meetings in _meetingsByTeam.values) {
      final m = meetings[id];
      if (m != null) return m;
    }
    return null;
  }

  void confirmMeeting({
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
    final col = _db.collection('teams').doc(teamId).collection('meetings');
    final ref = replaceMeetingId == null
        ? col.doc()
        : col.doc(replaceMeetingId);
    final meeting = ConfirmedMeeting(
      id: ref.id,
      teamId: teamId,
      title: title,
      date: date,
      startMinute: startMinute,
      endMinute: endMinute,
      attendeeIds: attendeeIds,
      absenteeIds: absenteeIds,
      priority: priority,
    );
    _fire(ref.set(meeting.toMap()));
  }

  void cancelMeeting(String meetingId) {
    final meeting = meetingById(meetingId);
    if (meeting == null) return;
    _fire(
      _db
          .collection('teams')
          .doc(meeting.teamId)
          .collection('meetings')
          .doc(meetingId)
          .delete(),
    );
  }

  // ───────────────────────── 추천 ─────────────────────────

  /// 팀원들의 바쁜 시간 목록
  /// - 개인 일정 전체 (비공개 일정 포함)
  /// - 내가 볼 수 있는 팀(=내가 속한 팀)에서 확정된 모임
  ///   (수정 중인 모임 [excludeMeetingId]는 제외)
  List<BusyBlock> busyBlocksFor(Team team, {String? excludeMeetingId}) {
    final members = team.memberIds.toSet();
    final blocks = <BusyBlock>[
      for (final uid in members)
        for (final s in schedulesOf(uid))
          BusyBlock(userId: uid, start: s.start, end: s.end),
    ];

    for (final t in _teams.values) {
      for (final m in meetingsOf(t.id)) {
        if (m.id == excludeMeetingId) continue;
        for (final uid in t.memberIds) {
          if (members.contains(uid)) {
            blocks.add(BusyBlock(userId: uid, start: m.start, end: m.end));
          }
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
}
