import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/team.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'team_actions.dart';

class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final teams = store.myTeams;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '내 팀',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                '함께 일정을 조율할 팀을 관리하세요.',
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 22),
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
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => joinTeamFlow(context),
                      icon: const Icon(Icons.group_add),
                      label: const Text('팀 참여하기'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.mainBlue,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),
              SectionHeader(
                title: '참여 중인 팀',
                trailing: Text(
                  '${teams.length}개',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ),
              if (teams.isEmpty)
                const EmptyView(
                  icon: Icons.groups_outlined,
                  title: '참여 중인 팀이 없습니다.',
                  message: '팀을 만들고 참여 코드로 팀원을 초대해 보세요.',
                  padding: EdgeInsets.symmetric(vertical: 60),
                )
              else
                ...teams.map((t) => _TeamCard(team: t)),
            ],
          ),
        );
      },
    );
  }
}

class _TeamCard extends StatelessWidget {
  final Team team;

  const _TeamCard({required this.team});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final now = DateTime.now();
    final next = store
        .meetingsOf(team.id)
        .where((m) => m.end.isAfter(now))
        .firstOrNull;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      onTap: () => openTeamDetail(context, team.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBox(icon: Icons.groups, size: 48),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            team.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (team.ownerId == store.me.id) ...[
                          const SizedBox(width: 6),
                          const Pill('팀장', color: AppColors.orange),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      team.memberIds.map(store.userName).join(', '),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F7FA),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Text(
                  '참여 코드',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const Spacer(),
                Text(
                  team.inviteCode,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '복사',
                  onPressed: () => copyInviteCode(context, team),
                  icon: const Icon(
                    Icons.copy,
                    size: 17,
                    color: AppColors.mainBlue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                next == null ? Icons.hourglass_empty : Icons.event_available,
                size: 16,
                color: next == null ? Colors.grey : AppColors.green,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  next == null
                      ? '아직 확정된 모임이 없어요'
                      : '다음 모임: ${formatRelativeDate(next.date)} ${formatTimeRange(next.startMinute, next.endMinute)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: next == null ? Colors.grey : AppColors.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
