import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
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
/// - users/{uid}                     이름, 공개 설정, teamIds, blockedDays(불가능한 날)
/// - users/{uid}/schedules/{id}      일정 시간 + publicTitle(공개일 때만 제목)
/// - users/{uid}/titles/{id}         일정 제목 (본인만 읽기 가능)
/// - teams/{teamId}                  팀 정보, memberIds, 추천 조건
/// - teams/{teamId}/meetings/{id}    확정된 모임
/// - inviteCodes/{code}              참여 코드 → teamId
/// - users/{uid}/notifications/{id}  앱 안 알림 (팀원이 보내고 본인만 읽음)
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
  StreamSubscription? _notificationsSub;
  User? _pendingUser; // 시작할 때 서버 확인을 못 한 로그인 사용자
  List<AppNotification> _notifications = [];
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
    } on FirebaseException catch (e) {
      // 앱을 켠 직후 서버 연결이 늦으면 get()이 'unavailable'로 실패할 수 있음.
      // 아래 실시간 구독이 연결되는 대로 내 정보를 받아오므로(없으면 생성) 오류로 띄우지 않음.
      if (e.code != 'unavailable') _report(e);
      _users.putIfAbsent(
        user.uid,
        () => AppUser(id: user.uid, name: _initialName(user)),
      );
      _pendingUser = user;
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

    _notificationsSub = _myRef
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .listen((snap) {
          _notifications = [
            for (final d in snap.docs) AppNotification.fromMap(d.id, d.data()),
          ];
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
      ?_notificationsSub,
      ..._userSubs.values,
      ..._scheduleSubs.values,
      ..._meetingSubs.values,
    ];
    _titlesSub = null;
    _notificationsSub = null;
    _pendingUser = null;
    _notifications = [];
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

    // 내 문서는 '서버 확인 완료' 같은 상태 변화도 받아야 없을 때 새로 만들 수 있음
    _userSubs[memberId] = _userRef(memberId)
        .snapshots(includeMetadataChanges: memberId == _uid)
        .listen((snap) {
          final data = snap.data();
          if (data == null) {
            _createMyDocIfMissing(memberId, snap);
            return;
          }
          if (memberId == _uid) _pendingUser = null;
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

  /// 시작할 때 서버에 연결하지 못해 내 정보 확인을 미뤘다면,
  /// 서버에서 '문서 없음'이 확인된 순간 새로 만듦
  void _createMyDocIfMissing(
    String memberId,
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    final user = _pendingUser;
    if (user == null || memberId != user.uid || memberId != _uid) return;
    if (snap.metadata.isFromCache) return; // 아직 서버 확인 전
    _pendingUser = null;
    _fire(
      snap.reference.set({
        'name': _initialName(user),
        'hideAllDetails': false,
        'defaultPrivate': false,
        'teamIds': <String>[],
      }),
    );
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
    _errors.add(messageOf(e));
  }

  /// 팀을 나간 직후 등 권한이 사라진 리스너 오류는 조용히 무시
  void _ignorePermission(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') return;
    _report(e);
  }

  /// 오류를 사용자용 문구로 변환. 원인을 찾을 수 있도록 오류 코드를 함께 보여 줍니다.
  String messageOf(Object e) {
    if (e is FirebaseException) {
      return switch (e.code) {
        'permission-denied' =>
          '권한이 없습니다. 보안 규칙을 다시 배포해 주세요. (permission-denied)',
        'unavailable' => '서버에 연결할 수 없습니다. 네트워크를 확인해 주세요. (unavailable)',
        _ => '오류가 발생했습니다. (${e.code})',
      };
    }
    return '오류가 발생했습니다. ($e)';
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

  // ───────────────────────── 불가능한 날 ─────────────────────────

  /// [userId]가 [day]를 하루 종일 불가능한 날로 표시했는지
  bool isDayBlocked(String userId, DateTime day) =>
      _users[userId]?.isBlocked(day) ?? false;

  /// 내 불가능한 날 표시/해제. 지난 날짜는 저장할 때 함께 정리합니다.
  void setDayBlocked(DateTime day, bool blocked) {
    final todayKey = AppUser.dayKey(DateTime.now());
    final days = {...me.blockedDays}
      ..removeWhere((d) => d.compareTo(todayKey) < 0);
    final key = AppUser.dayKey(day);
    if (blocked) {
      days.add(key);
    } else {
      days.remove(key);
    }
    final list = days.toList()..sort();
    me.blockedDays = days; // 화면에 바로 반영
    notifyListeners();
    _fire(_myRef.update({'blockedDays': list}));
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

    // 기존 팀원들에게 알림 (실패해도 참여는 완료된 상태)
    try {
      final teamSnap = await _db.collection('teams').doc(teamId).get();
      final members = (teamSnap.data()?['memberIds'] as List? ?? [])
          .cast<String>();
      final notifyBatch = _db.batch();
      _addNotifications(
        notifyBatch,
        to: members,
        type: NotificationType.memberJoined,
        teamId: teamId,
        teamName: teamName ?? '',
        message: '${me.name}님이 ${teamName ?? '팀'}에 참여했어요.',
      );
      await notifyBatch.commit();
    } catch (e) {
      debugPrint('참여 알림 실패: $e');
    }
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
        'readyMemberIds': FieldValue.arrayRemove([uid]),
        if (team.ownerId == uid) 'ownerId': remaining.first,
      })
      ..update(_myRef, myUpdate);
    // 나가기 전(같은 batch)에 남은 팀원에게 알림
    _addNotifications(
      batch,
      to: remaining,
      type: NotificationType.memberLeft,
      teamId: teamId,
      teamName: team.name,
      message: team.ownerId == uid
          ? '${me.name}님이 ${team.name}에서 나가 ${userName(remaining.first)}님이 팀장이 되었어요.'
          : '${me.name}님이 ${team.name}에서 나갔어요.',
    );
    await batch.commit();
  }

  /// 내가 이 팀의 팀장인지
  bool isOwnerOf(String teamId) => _teams[teamId]?.ownerId == _uid;

  /// 추천 조건 저장 (팀장만)
  void saveCondition(String teamId, MeetingCondition condition) {
    if (!isOwnerOf(teamId)) return;
    _fire(
      _db.collection('teams').doc(teamId).update({
        'condition': condition.toMap(),
      }),
    );
  }

  /// 내 일정 입력 완료 표시 / 해제
  void setScheduleReady(String teamId, bool ready) {
    final team = _teams[teamId];
    if (team == null) return;
    final batch = _db.batch()
      ..update(_db.collection('teams').doc(teamId), {
        'readyMemberIds': ready
            ? FieldValue.arrayUnion([_uid])
            : FieldValue.arrayRemove([_uid]),
      });
    if (ready && team.ownerId != _uid) {
      _addNotifications(
        batch,
        to: [team.ownerId],
        type: NotificationType.scheduleReady,
        teamId: teamId,
        teamName: team.name,
        message: '${me.name}님이 ${team.name}의 일정 입력을 완료했어요.',
      );
    }
    _fire(batch.commit());
  }

  /// 팀장: 일정 입력을 완료하지 않은 팀원에게 요청 알림. 보낸 인원 수를 반환.
  int requestScheduleInput(String teamId) {
    final team = _teams[teamId];
    if (team == null) return 0;
    final targets = team.notReadyMemberIds.where((m) => m != _uid).toList();
    if (targets.isEmpty) return 0;
    final batch = _db.batch();
    _addNotifications(
      batch,
      to: targets,
      type: NotificationType.scheduleRequest,
      teamId: teamId,
      teamName: team.name,
      message: '${team.name} 팀장이 일정 입력을 요청했어요. 일정을 등록하고 "입력 완료"를 눌러 주세요.',
    );
    _fire(batch.commit());
    return targets.length;
  }

  // ───────────────────────── 알림 ─────────────────────────

  List<AppNotification> get notifications => _notifications;

  int get unreadNotificationCount =>
      _notifications.where((n) => !n.read).length;

  void markNotificationRead(String id) {
    _fire(_myRef.collection('notifications').doc(id).update({'read': true}));
  }

  void markAllNotificationsRead() {
    final unread = _notifications.where((n) => !n.read).toList();
    if (unread.isEmpty) return;
    _fire(
      _commitChunked([
        for (final n in unread)
          (b) => b.update(_myRef.collection('notifications').doc(n.id), {
            'read': true,
          }),
      ]),
    );
  }

  void deleteNotification(String id) {
    _notifications = _notifications.where((n) => n.id != id).toList();
    notifyListeners();
    _fire(_myRef.collection('notifications').doc(id).delete());
  }

  /// 알림 여러 개 삭제. [readOnly]면 읽은 알림만, 아니면 전부.
  /// 화면에 보이는 최근 50개뿐 아니라 서버에 쌓인 알림까지 지웁니다.
  /// 삭제한 개수를 반환합니다.
  Future<int> deleteNotifications({required bool readOnly}) async {
    Query<Map<String, dynamic>> query = _myRef.collection('notifications');
    if (readOnly) query = query.where('read', isEqualTo: true);
    final snap = await query.get();
    final refs = snap.docs.map((d) => d.reference).toList();
    final ids = refs.map((r) => r.id).toSet();
    _notifications = readOnly
        ? _notifications.where((n) => !n.read && !ids.contains(n.id)).toList()
        : [];
    notifyListeners();
    await _commitChunked([for (final r in refs) (b) => b.delete(r)]);
    return refs.length;
  }

  /// batch에 팀원들의 알림 문서 추가 (나 자신은 제외)
  void _addNotifications(
    WriteBatch batch, {
    required Iterable<String> to,
    required NotificationType type,
    required String teamId,
    required String teamName,
    required String message,
  }) {
    for (final uid in to.toSet()) {
      if (uid == _uid) continue;
      batch.set(_userRef(uid).collection('notifications').doc(), {
        'type': type.name,
        'teamId': teamId,
        'teamName': teamName,
        'actorId': _uid,
        'message': message,
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    }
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
    final team = _teams[teamId];
    if (team == null || team.ownerId != _uid) return;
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
    final batch = _db.batch()..set(ref, meeting.toMap());
    final when =
        '${date.month}/${date.day} ${_hm(startMinute)}~${_hm(endMinute)}';
    _addNotifications(
      batch,
      to: team.memberIds,
      type: replaceMeetingId == null
          ? NotificationType.meetingConfirmed
          : NotificationType.meetingChanged,
      teamId: teamId,
      teamName: team.name,
      message: replaceMeetingId == null
          ? '${team.name} 모임이 확정되었어요: $title ($when)'
          : '${team.name} 모임 시간이 변경되었어요: $title ($when)',
    );
    _fire(batch.commit());
  }

  static String _hm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  void cancelMeeting(String meetingId) {
    final meeting = meetingById(meetingId);
    if (meeting == null) return;
    final team = _teams[meeting.teamId];
    if (team == null || team.ownerId != _uid) return;
    final batch = _db.batch()
      ..delete(
        _db
            .collection('teams')
            .doc(meeting.teamId)
            .collection('meetings')
            .doc(meetingId),
      );
    _addNotifications(
      batch,
      to: team.memberIds,
      type: NotificationType.meetingCanceled,
      teamId: team.id,
      teamName: team.name,
      message:
          '${team.name} 모임이 취소되었어요: ${meeting.title} (${meeting.date.month}/${meeting.date.day})',
    );
    _fire(batch.commit());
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
      // 불가능한 날: 하루 종일 바쁜 것으로 계산
      for (final uid in members)
        for (final key in _users[uid]?.blockedDays ?? const <String>{})
          if (DateTime.tryParse(key) case final day?)
            BusyBlock(
              userId: uid,
              start: day,
              end: DateTime(day.year, day.month, day.day + 1),
            ),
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
