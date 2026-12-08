import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/confirmed_meeting.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'meeting_setting_screen.dart';
import 'team_actions.dart';

/// 확정된 모임 목록
/// [teamId]가 있으면 해당 팀만, 없으면 내가 속한 모든 팀의 모임을 보여줍니다.
class ConfirmedMeetingsScreen extends StatelessWidget {
  final String? teamId;

  const ConfirmedMeetingsScreen({super.key, this.teamId});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final meetings = teamId == null
            ? store.myMeetings
            : store.meetingsOf(teamId!);
        final now = DateTime.now();
        final upcoming = meetings.where((m) => m.end.isAfter(now)).toList();
        final past = meetings
            .where((m) => !m.end.isAfter(now))
            .toList()
            .reversed;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(
              teamId == null
                  ? '확정된 모임'
                  : '${store.teamById(teamId!)?.name ?? ''} 모임',
            ),
          ),
          body: meetings.isEmpty
              ? const EmptyView(
                  icon: Icons.calendar_today_outlined,
                  title: '확정된 모임 일정이 없습니다.',
                  message: '추천 일정에서 원하는 시간을 확정해 주세요.',
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (upcoming.isNotEmpty) ...[
                      const SectionHeader(title: '예정된 모임'),
                      ...upcoming.map(
                        (m) => ConfirmedMeetingCard(
                          meeting: m,
                          showTeamName: teamId == null,
                        ),
                      ),
                    ],
                    if (past.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const SectionHeader(title: '지난 모임'),
                      ...past.map(
                        (m) => ConfirmedMeetingCard(
                          meeting: m,
                          showTeamName: teamId == null,
                          isPast: true,
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

/// 확정된 모임 카드 (수정 / 취소 포함)
class ConfirmedMeetingCard extends StatelessWidget {
  final ConfirmedMeeting meeting;
  final bool showTeamName;
  final bool isPast;

  const ConfirmedMeetingCard({
    super.key,
    required this.meeting,
    this.showTeamName = false,
    this.isPast = false,
  });

  void _reschedule(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MeetingSettingScreen(
          teamId: meeting.teamId,
          editingMeetingId: meeting.id,
        ),
      ),
    );
  }

  Future<void> _cancel(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: '모임 취소',
      message: '${meeting.title} 일정을 취소하시겠습니까?',
      confirmLabel: '모임 취소',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    AppStore.instance.cancelMeeting(meeting.id);
    showSnack(context, '모임이 취소되었습니다.');
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final color = isPast ? Colors.grey : AppColors.green;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      borderColor: color.withValues(alpha: 0.35),
      onTap: showTeamName
          ? () => openTeamDetail(context, meeting.teamId)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_available, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  meeting.title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              if (!isPast && store.isOwnerOf(meeting.teamId))
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_vert, color: Colors.grey),
                  onSelected: (v) =>
                      v == 'edit' ? _reschedule(context) : _cancel(context),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('다시 조율하기')),
                    PopupMenuItem(
                      value: 'cancel',
                      child: Text(
                        '모임 취소',
                        style: TextStyle(color: AppColors.red),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (showTeamName)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 28),
              child: Text(
                store.teamById(meeting.teamId)?.name ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            '${formatDateLong(meeting.date)}  ${formatTimeRange(meeting.startMinute, meeting.endMinute)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(
                '${meeting.priority}순위',
                color: AppColors.priority(meeting.priority),
              ),
              Pill(
                '${meeting.attendeeIds.length}/${meeting.totalMembers}명 참석',
                color: color,
              ),
              Text(
                formatDuration(meeting.duration),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          if (meeting.absenteeIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '불참: ${meeting.absenteeIds.map(store.userName).join(', ')}',
              style: const TextStyle(fontSize: 12, color: AppColors.red),
            ),
          ],
        ],
      ),
    );
  }
}
