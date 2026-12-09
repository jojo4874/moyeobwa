import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import '../widgets/day_timeline.dart';

/// 팀원들의 일정을 날짜별로 확인하는 화면
/// 비공개 일정은 제목 없이 "비공개 일정"으로만 표시합니다.
class TeamScheduleScreen extends StatefulWidget {
  final String teamId;

  const TeamScheduleScreen({super.key, required this.teamId});

  @override
  State<TeamScheduleScreen> createState() => _TeamScheduleScreenState();
}

/// 화면에 표시할 한 사람의 일정 항목
class _Entry {
  final int start;
  final int end;
  final String label;
  final bool hidden;
  final bool isMeeting;
  final bool isBlockedDay;

  _Entry(
    this.start,
    this.end,
    this.label, {
    this.hidden = false,
    this.isMeeting = false,
    this.isBlockedDay = false,
  });
}

class _TeamScheduleScreenState extends State<TeamScheduleScreen> {
  static const int _startHour = 6;
  static const int _endHour = 24;

  final AppStore _store = AppStore.instance;
  late DateTime _selected = dateOnly(DateTime.now());
  late DateTime _weekStart = mondayOf(_selected);

  List<_Entry> _entriesOf(String uid) {
    final entries = <_Entry>[
      if (_store.isDayBlocked(uid, _selected))
        _Entry(0, 24 * 60, '하루 종일 불가능', isBlockedDay: true),
      for (final s in _store.schedulesOn(uid, _selected))
        _store.isDetailVisible(s)
            ? _Entry(s.startMinute, s.endMinute, s.title)
            : _Entry(s.startMinute, s.endMinute, '비공개 일정', hidden: true),
      for (final m in _store.meetingsOfUserOn(uid, _selected))
        m.teamId == widget.teamId
            ? _Entry(m.startMinute, m.endMinute, m.title, isMeeting: true)
            : _Entry(
                m.startMinute,
                m.endMinute,
                '다른 팀 모임',
                hidden: true,
                isMeeting: true,
              ),
    ]..sort((a, b) => a.start.compareTo(b.start));
    return entries;
  }

  /// 누구라도 바쁜 구간의 합집합 → 그 외 시간이 '모두 가능'
  List<TimelineBlock> _allFreeBlocks(Map<String, List<_Entry>> byMember) {
    final busy = byMember.values.expand((e) => e).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final free = <TimelineBlock>[];
    var cursor = _startHour * 60;
    for (final e in busy) {
      if (e.start > cursor) {
        free.add(TimelineBlock(cursor, e.start, AppColors.green));
      }
      if (e.end > cursor) cursor = e.end;
    }
    if (cursor < _endHour * 60) {
      free.add(TimelineBlock(cursor, _endHour * 60, AppColors.green));
    }
    return free;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final team = _store.teamById(widget.teamId);
        if (team == null) {
          return Scaffold(appBar: AppBar());
        }
        final byMember = {
          for (final uid in team.memberIds) uid: _entriesOf(uid),
        };
        final allFree = _allFreeBlocks(byMember);

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('팀원 일정')),
          body: Column(
            children: [
              _buildWeekSelector(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    Text(
                      formatDateLong(_selected),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      borderColor: AppColors.green.withValues(alpha: 0.4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: AppColors.green,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Text(
                                '모두 가능한 시간',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const TimelineHourLabels(
                            startHour: _startHour,
                            endHour: _endHour,
                          ),
                          const SizedBox(height: 4),
                          DayTimeline(
                            blocks: allFree,
                            startHour: _startHour,
                            endHour: _endHour,
                            height: 22,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            allFree.isEmpty
                                ? '모두 가능한 시간이 없어요.'
                                : allFree
                                      .map(
                                        (b) => formatTimeRange(
                                          b.startMinute,
                                          b.endMinute,
                                        ),
                                      )
                                      .join(', '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final (i, uid) in team.memberIds.indexed)
                      _buildMemberCard(uid, i, byMember[uid]!),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWeekSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() {
                  _weekStart = _weekStart.subtract(const Duration(days: 7));
                  _selected = _weekStart;
                }),
                icon: const Icon(Icons.chevron_left, color: AppColors.mainBlue),
              ),
              Expanded(
                child: Text(
                  '${_weekStart.month}월 ${_weekStart.day}일 ~ ${_weekStart.add(const Duration(days: 6)).month}월 ${_weekStart.add(const Duration(days: 6)).day}일',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _weekStart = _weekStart.add(const Duration(days: 7));
                  _selected = _weekStart;
                }),
                icon: const Icon(
                  Icons.chevron_right,
                  color: AppColors.mainBlue,
                ),
              ),
            ],
          ),
          Row(
            children: List.generate(7, (i) {
              final d = _weekStart.add(Duration(days: i));
              final selected = isSameDate(d, _selected);
              final isToday = isSameDate(d, DateTime.now());
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selected = d),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.mainBlue : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: isToday && !selected
                          ? Border.all(color: AppColors.mainBlue)
                          : null,
                    ),
                    child: Column(
                      children: [
                        Text(
                          weekdayLabels[i],
                          style: TextStyle(
                            fontSize: 12,
                            color: selected
                                ? Colors.white70
                                : (i >= 5 ? Colors.redAccent : Colors.grey),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: selected ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberCard(String uid, int index, List<_Entry> entries) {
    final color = AppColors.member(index);
    final name = _store.userName(uid);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MemberAvatar(name: name, color: color, radius: 15),
              const SizedBox(width: 10),
              Text(
                uid == _store.me.id ? '$name (나)' : name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                entries.isEmpty
                    ? '일정 없음'
                    : entries.first.isBlockedDay
                    ? '종일 불가'
                    : '일정 ${entries.length}개',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DayTimeline(
            startHour: _startHour,
            endHour: _endHour,
            blocks: [
              for (final e in entries)
                TimelineBlock(
                  e.start,
                  e.end,
                  e.isBlockedDay
                      ? AppColors.red.withValues(alpha: 0.5)
                      : e.hidden
                      ? Colors.grey.shade400
                      : color,
                ),
            ],
          ),
          if (entries.isNotEmpty) const SizedBox(height: 10),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                      formatTimeRange(e.start, e.end),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  if (e.hidden && !e.isMeeting)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.lock_outline,
                        size: 13,
                        color: Colors.grey,
                      ),
                    ),
                  if (e.isBlockedDay)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.block, size: 14, color: AppColors.red),
                    ),
                  if (e.isMeeting)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.groups_outlined,
                        size: 14,
                        color: AppColors.green,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      e.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: e.isBlockedDay
                            ? AppColors.red
                            : e.hidden
                            ? Colors.grey
                            : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
