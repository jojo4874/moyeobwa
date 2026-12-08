import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../main.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'confirmed_meetings_screen.dart';
import 'notifications_screen.dart';
import 'schedule_edit_screen.dart';
import 'team_actions.dart';

/// 홈 화면에 보여줄 다가오는 항목 (개인 일정 또는 확정 모임)
class _UpcomingItem {
  final String title;
  final DateTime date;
  final int startMinute;
  final int endMinute;
  final bool isMeeting;
  final String? subtitle;
  final VoidCallback onTap;

  _UpcomingItem({
    required this.title,
    required this.date,
    required this.startMinute,
    required this.endMinute,
    required this.isMeeting,
    required this.onTap,
    this.subtitle,
  });

  DateTime get end => date.add(Duration(minutes: endMinute));
  DateTime get start => date.add(Duration(minutes: startMinute));
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final today = dateOnly(now);
        final monday = mondayOf(today);

        // 앞으로 7일간 일정 + 확정 모임
        final limit = today.add(const Duration(days: 7));
        final upcoming = <_UpcomingItem>[
          for (final s in store.mySchedules)
            if (s.end.isAfter(now) && s.date.isBefore(limit))
              _UpcomingItem(
                title: s.title,
                date: s.date,
                startMinute: s.startMinute,
                endMinute: s.endMinute,
                isMeeting: false,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ScheduleEditScreen(scheduleId: s.id),
                  ),
                ),
              ),
          for (final m in store.myMeetings)
            if (m.end.isAfter(now) && m.date.isBefore(limit))
              _UpcomingItem(
                title: m.title,
                date: m.date,
                startMinute: m.startMinute,
                endMinute: m.endMinute,
                isMeeting: true,
                subtitle: store.teamById(m.teamId)?.name,
                onTap: () => openTeamDetail(context, m.teamId),
              ),
        ]..sort((a, b) => a.start.compareTo(b.start));

        final teams = store.myTeams;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '모여봐',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.mainBlue,
                    ),
                  ),
                  const Spacer(),
                  NotificationBell(count: store.unreadNotificationCount),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '안녕하세요, ${store.me.name}님!',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '함께 모일 시간을 찾아보세요.',
                style: TextStyle(fontSize: 15, color: Colors.grey),
              ),
              const SizedBox(height: 22),

              _buildStartCard(context),
              const SizedBox(height: 28),

              SectionHeader(
                title: '이번 주 내 일정',
                actionLabel: '달력 보기',
                onAction: () => MainScreen.switchTab(context, 1),
              ),
              _buildWeekStrip(context, store, monday, today),
              const SizedBox(height: 26),

              const SectionHeader(title: '다가오는 일정'),
              if (upcoming.isEmpty)
                const AppCard(
                  child: Text(
                    '앞으로 7일 동안 등록된 일정이 없습니다.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...upcoming
                    .take(4)
                    .map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildUpcomingCard(item),
                      ),
                    ),
              if (store.myMeetings.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ConfirmedMeetingsScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.event_available, size: 18),
                    label: const Text('확정된 모임 전체 보기'),
                  ),
                ),
              const SizedBox(height: 18),

              SectionHeader(
                title: '참여 중인 팀',
                actionLabel: '전체 보기',
                onAction: () => MainScreen.switchTab(context, 2),
              ),
              if (teams.isEmpty)
                const AppCard(
                  child: Text(
                    '참여 중인 팀이 없습니다. 팀을 만들거나 참여해 보세요.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...teams.take(3).map((team) {
                  final meetings = store
                      .meetingsOf(team.id)
                      .where((m) => m.end.isAfter(now))
                      .toList();
                  return AppCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    onTap: () => openTeamDetail(context, team.id),
                    child: Row(
                      children: [
                        const IconBox(icon: Icons.groups, size: 46),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                team.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                meetings.isEmpty
                                    ? '팀원 ${team.memberCount}명'
                                    : '팀원 ${team.memberCount}명 · 다음 모임 ${formatRelativeDate(meetings.first.date)} ${formatMinute(meetings.first.startMinute)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        meetings.isEmpty
                            ? const Pill('조율 중')
                            : const Pill('확정', color: AppColors.green),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStartCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '새로운 모임을 시작해 볼까요?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '팀원들과 일정을 공유하고\n모두가 가능한 시간을 찾아보세요.',
            style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.5),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => createTeamFlow(context),
                  icon: const Icon(Icons.add),
                  label: const Text('팀 만들기'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mainBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => joinTeamFlow(context),
                  icon: const Icon(Icons.group_add),
                  label: const Text('팀 참여하기'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.mainBlue,
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStrip(
    BuildContext context,
    AppStore store,
    DateTime monday,
    DateTime today,
  ) {
    return Row(
      children: List.generate(7, (index) {
        final date = monday.add(Duration(days: index));
        final isToday = isSameDate(date, today);
        final count =
            store.schedulesOn(store.me.id, date).length +
            store.myMeetingsOn(date).length;

        return Expanded(
          child: Column(
            children: [
              Text(
                weekdayLabels[index],
                style: TextStyle(
                  fontSize: 12,
                  color: index >= 5 ? Colors.redAccent : Colors.grey,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isToday ? AppColors.mainBlue : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isToday ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  count.clamp(0, 3),
                  (_) => Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: const BoxDecoration(
                      color: AppColors.mainBlue,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              if (count == 0) const SizedBox(height: 5),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildUpcomingCard(_UpcomingItem item) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: item.onTap,
      child: Row(
        children: [
          IconBox(
            icon: item.isMeeting ? Icons.groups_outlined : Icons.event_note,
            color: item.isMeeting ? AppColors.green : AppColors.mainBlue,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (item.subtitle != null) ...[
                      const SizedBox(width: 6),
                      Pill(item.subtitle!, color: AppColors.green),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '${formatRelativeDate(item.date)} · ${formatTimeRange(item.startMinute, item.endMinute)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.grey),
        ],
      ),
    );
  }
}
