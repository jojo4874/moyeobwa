import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../data/app_store.dart';
import '../models/confirmed_meeting.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'bulk_schedule_screen.dart';
import 'schedule_edit_screen.dart';
import 'team_actions.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final AppStore _store = AppStore.instance;

  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = dateOnly(DateTime.now());

  /// 달력 마커용: 개인 일정 + 확정 모임
  List<Object> _eventsOf(DateTime day) => [
    ..._store.schedulesOn(_store.me.id, day),
    ..._store.myMeetingsOn(day),
  ];

  void _openAdd() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScheduleEditScreen(initialDate: _selectedDay),
      ),
    );
  }

  void _openBulk() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BulkScheduleScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final schedules = _store.schedulesOn(_store.me.id, _selectedDay);
        final meetings = _store.myMeetingsOn(_selectedDay);
        final blocked = _store.me.isBlocked(_selectedDay);
        final isPast = _selectedDay.isBefore(dateOnly(DateTime.now()));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '내 일정',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _openBulk,
                    icon: const Icon(Icons.playlist_add, size: 20),
                    label: const Text('일괄 등록'),
                  ),
                  IconButton(
                    onPressed: _openAdd,
                    tooltip: '일정 추가',
                    icon: const Icon(
                      Icons.add_circle_outline,
                      color: AppColors.mainBlue,
                      size: 28,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TableCalendar<Object>(
                firstDay: DateTime.utc(2020, 1, 1),
                lastDay: DateTime.utc(2035, 12, 31),
                focusedDay: _focusedDay,
                selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                eventLoader: _eventsOf,
                startingDayOfWeek: StartingDayOfWeek.sunday,
                rowHeight: 46,
                headerStyle: HeaderStyle(
                  titleCentered: true,
                  formatButtonVisible: false,
                  titleTextStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  headerPadding: const EdgeInsets.symmetric(vertical: 8),
                  leftChevronIcon: const Icon(
                    Icons.chevron_left,
                    color: AppColors.mainBlue,
                  ),
                  rightChevronIcon: const Icon(
                    Icons.chevron_right,
                    color: AppColors.mainBlue,
                  ),
                  titleTextFormatter: (date, locale) =>
                      '${date.year}년 ${date.month}월',
                ),
                daysOfWeekHeight: 30,
                daysOfWeekStyle: DaysOfWeekStyle(
                  dowTextFormatter: (date, locale) =>
                      weekdayLabel(date.weekday),
                  weekdayStyle: const TextStyle(
                    color: Colors.black54,
                    fontWeight: FontWeight.w600,
                  ),
                  weekendStyle: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                calendarStyle: CalendarStyle(
                  outsideDaysVisible: false,
                  selectedDecoration: const BoxDecoration(
                    color: AppColors.mainBlue,
                    shape: BoxShape.circle,
                  ),
                  todayDecoration: BoxDecoration(
                    color: AppColors.mainBlue.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  todayTextStyle: const TextStyle(
                    color: AppColors.mainBlue,
                    fontWeight: FontWeight.bold,
                  ),
                  selectedTextStyle: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  markersMaxCount: 3,
                  markerSize: 5,
                  cellMargin: const EdgeInsets.all(5),
                ),
                calendarBuilders: CalendarBuilders<Object>(
                  // 불가능한 날은 빨간 배경으로 표시
                  defaultBuilder: (context, day, focusedDay) =>
                      _blockedCell(day),
                  todayBuilder: (context, day, focusedDay) => _blockedCell(day),
                  // 개인 일정은 파란 점, 확정 모임은 초록 점
                  markerBuilder: (context, day, events) {
                    if (events.isEmpty) return null;
                    return Positioned(
                      bottom: 4,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: events.take(3).map((e) {
                          final isMeeting = e is ConfirmedMeeting;
                          return Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              color: isMeeting
                                  ? AppColors.green
                                  : AppColors.mainBlue,
                              shape: BoxShape.circle,
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
                onDaySelected: (selectedDay, focusedDay) {
                  setState(() {
                    _selectedDay = dateOnly(selectedDay);
                    _focusedDay = focusedDay;
                  });
                },
                onPageChanged: (focusedDay) => _focusedDay = focusedDay,
              ),
            ),
            const Divider(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatDateShort(_selectedDay)} 일정',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!isPast || blocked)
                    FilterChip(
                      label: const Text('종일 불가'),
                      avatar: Icon(
                        Icons.block,
                        size: 16,
                        color: blocked ? Colors.white : AppColors.red,
                      ),
                      showCheckmark: false,
                      selected: blocked,
                      selectedColor: AppColors.red,
                      labelStyle: TextStyle(
                        color: blocked ? Colors.white : AppColors.red,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(
                        color: AppColors.red.withValues(alpha: 0.5),
                      ),
                      tooltip: '이 날은 하루 종일 참석할 수 없어요',
                      onSelected: isPast
                          ? null
                          : (v) {
                              _store.setDayBlocked(_selectedDay, v);
                              showSnack(
                                context,
                                v ? '이 날을 불가능한 날로 표시했어요.' : '불가능한 날 표시를 해제했어요.',
                              );
                            },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (blocked)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: AppColors.red.withValues(alpha: 0.4),
                  child: _row(
                    icon: Icons.block,
                    color: AppColors.red,
                    title: '하루 종일 불가능',
                    subtitle: '팀 모임 추천에서 이 날은 참석할 수 없는 것으로 계산돼요.',
                  ),
                ),
              ),
            Expanded(
              child: schedules.isEmpty && meetings.isEmpty
                  ? Center(
                      child: Text(
                        blocked ? '' : '등록된 일정이 없습니다.',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 14,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: [
                        for (final m in meetings)
                          AppCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            borderColor: AppColors.green.withValues(
                              alpha: 0.35,
                            ),
                            onTap: () => openTeamDetail(context, m.teamId),
                            child: _row(
                              icon: Icons.groups_outlined,
                              color: AppColors.green,
                              title: m.title,
                              subtitle: formatTimeRange(
                                m.startMinute,
                                m.endMinute,
                              ),
                              badge: _store.teamById(m.teamId)?.name,
                            ),
                          ),
                        for (final s in schedules)
                          AppCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ScheduleEditScreen(scheduleId: s.id),
                              ),
                            ),
                            child: _row(
                              icon: Icons.event_note,
                              color: AppColors.mainBlue,
                              title: s.title,
                              subtitle: formatTimeRange(
                                s.startMinute,
                                s.endMinute,
                              ),
                              isPrivate:
                                  s.isPrivate || _store.me.hideAllDetails,
                              repeating: s.groupId != null,
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _openAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('일정 추가'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mainBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 불가능한 날 칸. 아니면 null(기본 모양 사용)
  Widget? _blockedCell(DateTime day) {
    if (!_store.me.isBlocked(day)) return null;
    return Container(
      margin: const EdgeInsets.all(5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.12),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.red.withValues(alpha: 0.6)),
      ),
      child: Text(
        '${day.day}',
        style: const TextStyle(
          color: AppColors.red,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    String? badge,
    bool isPrivate = false,
    bool repeating = false,
  }) {
    return Row(
      children: [
        IconBox(icon: icon, color: color, size: 42),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (repeating) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.repeat, size: 14, color: Colors.grey),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        if (badge != null) Pill(badge, color: color),
        if (isPrivate)
          const Pill('비공개', color: Colors.grey, icon: Icons.lock_outline),
      ],
    );
  }
}
