import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/team.dart';
import '../widgets/common.dart';
import 'confirmed_meetings_screen.dart';
import 'meeting_setting_screen.dart';
import 'team_actions.dart';
import 'team_schedule_screen.dart';

/// 팀(방) 상세 화면: 참여 코드, 팀원, 팀 일정, 추천, 확정 모임
class TeamDetailScreen extends StatelessWidget {
  static const routeName = '/team';

  final String teamId;

  const TeamDetailScreen({super.key, required this.teamId});

  Future<void> _onMenu(BuildContext context, Team team, String value) async {
    final store = AppStore.instance;
    switch (value) {
      case 'rename':
        final name = await renameTeamDialog(context, team.name);
        if (name != null) store.renameTeam(team.id, name);
      case 'leave':
        final ok = await confirmDialog(
          context,
          title: '팀 나가기',
          message: team.memberCount == 1
              ? '마지막 팀원이 나가면 팀과 확정된 모임이 모두 삭제됩니다. 나가시겠습니까?'
              : '${team.name}에서 나가시겠습니까?',
          confirmLabel: '나가기',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
        try {
          await store.leaveTeam(team.id);
        } catch (e) {
          if (context.mounted) showSnack(context, '팀에서 나가지 못했습니다.');
          return;
        }
        if (!context.mounted) return;
        Navigator.pop(context);
        showSnack(context, '팀에서 나왔습니다.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final team = store.teamById(teamId);
        if (team == null || !team.memberIds.contains(store.me.id)) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(
              icon: Icons.group_off,
              title: '팀을 찾을 수 없습니다.',
            ),
          );
        }

        final isOwner = team.ownerId == store.me.id;
        final now = DateTime.now();
        final upcoming = store
            .meetingsOf(team.id)
            .where((m) => m.end.isAfter(now))
            .toList();

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(team.name),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => _onMenu(context, team, v),
                itemBuilder: (_) => [
                  if (isOwner)
                    const PopupMenuItem(
                      value: 'rename',
                      child: Text('팀 이름 변경'),
                    ),
                  const PopupMenuItem(
                    value: 'leave',
                    child: Text(
                      '팀 나가기',
                      style: TextStyle(color: AppColors.red),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _buildInviteCard(context, team),
              const SizedBox(height: 16),
              _ReadyCard(team: team, isOwner: isOwner),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.view_timeline_outlined,
                      label: '팀원 일정 보기',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TeamScheduleScreen(teamId: team.id),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.auto_awesome,
                      label: isOwner ? '모임 시간 추천' : '추천 시간 보기',
                      highlighted: true,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MeetingSettingScreen(teamId: team.id),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              SectionHeader(
                title: '확정된 모임',
                actionLabel: '전체 보기',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ConfirmedMeetingsScreen(teamId: team.id),
                  ),
                ),
              ),
              if (upcoming.isEmpty)
                AppCard(
                  child: Text(
                    isOwner
                        ? '예정된 모임이 없습니다.\n"모임 시간 추천"에서 일정을 확정해 보세요.'
                        : '예정된 모임이 없습니다.\n팀장이 모임을 확정하면 여기에 표시돼요.',
                    style: const TextStyle(color: Colors.grey, height: 1.5),
                  ),
                )
              else
                ...upcoming.map((m) => ConfirmedMeetingCard(meeting: m)),
              const SizedBox(height: 24),
              SectionHeader(
                title: '팀원',
                trailing: Text(
                  '${team.memberCount}명',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final (i, uid) in team.memberIds.indexed)
                      ListTile(
                        leading: MemberAvatar(
                          name: store.userName(uid),
                          color: AppColors.member(i),
                        ),
                        title: Row(
                          children: [
                            Text(
                              store.userName(uid),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (uid == store.me.id) ...[
                              const SizedBox(width: 6),
                              const Text(
                                '(나)',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (uid == team.ownerId) ...[
                              const Pill('팀장', color: AppColors.orange),
                              const SizedBox(width: 6),
                            ],
                            team.isReady(uid)
                                ? const Pill('입력 완료', color: AppColors.green)
                                : const Pill('입력 전', color: Colors.grey),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInviteCard(BuildContext context, Team team) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '참여 코드',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 4),
                Text(
                  team.inviteCode,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 5,
                    color: AppColors.mainBlue,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => copyInviteCode(context, team),
            icon: const Icon(Icons.share, size: 18),
            label: const Text('초대하기'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.mainBlue,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = highlighted ? Colors.white : AppColors.mainBlue;
    return AppCard(
      color: highlighted ? AppColors.mainBlue : Colors.white,
      borderColor: highlighted ? AppColors.mainBlue : null,
      padding: const EdgeInsets.symmetric(vertical: 18),
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(color: fg, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

/// 일정 입력 현황: 내 입력 완료 표시 + (팀장) 입력 요청
class _ReadyCard extends StatelessWidget {
  final Team team;
  final bool isOwner;

  const _ReadyCard({required this.team, required this.isOwner});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final myId = store.me.id;
    final iAmReady = team.isReady(myId);
    final readyCount = team.memberCount - team.notReadyMemberIds.length;
    final othersNotReady = team.notReadyMemberIds
        .where((m) => m != myId)
        .toList();
    final allReady = readyCount == team.memberCount;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                allReady ? Icons.check_circle : Icons.edit_calendar_outlined,
                color: allReady ? AppColors.green : AppColors.mainBlue,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Text(
                '일정 입력 현황',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const Spacer(),
              Text(
                '$readyCount / ${team.memberCount}명 완료',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: allReady ? AppColors.green : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: team.memberCount == 0 ? 0 : readyCount / team.memberCount,
              minHeight: 6,
              backgroundColor: Colors.grey.shade200,
              color: allReady ? AppColors.green : AppColors.mainBlue,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            allReady
                ? '모든 팀원이 일정을 입력했어요. 추천 결과를 믿고 확정해도 좋아요.'
                : '일정을 다 입력했다면 "입력 완료"를 눌러 주세요.\n'
                      '입력 전인 팀원은 추천에서 항상 가능한 것으로 계산돼요.',
            style: const TextStyle(
              fontSize: 12.5,
              color: Colors.black54,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: iAmReady
                    ? OutlinedButton.icon(
                        onPressed: () => store.setScheduleReady(team.id, false),
                        icon: const Icon(Icons.undo, size: 18),
                        label: const Text('입력 완료 취소'),
                      )
                    : FilledButton.icon(
                        onPressed: () {
                          store.setScheduleReady(team.id, true);
                          showSnack(context, '일정 입력 완료로 표시했어요.');
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: Text(
                          isOwner && othersNotReady.isNotEmpty
                              ? '입력 완료'
                              : '내 일정 입력 완료',
                        ),
                      ),
              ),
              if (isOwner && othersNotReady.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final n = store.requestScheduleInput(team.id);
                      showSnack(context, '$n명에게 일정 입력을 요청했어요.');
                    },
                    icon: const Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: const Text('입력 요청'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
