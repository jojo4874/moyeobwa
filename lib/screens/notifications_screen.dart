import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/app_notification.dart';
import '../widgets/common.dart';
import 'team_actions.dart';

/// 홈 상단의 알림 아이콘 (읽지 않은 개수 배지)
class NotificationBell extends StatelessWidget {
  final int count;

  const NotificationBell({super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '알림',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      ),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        backgroundColor: AppColors.red,
        child: const Icon(Icons.notifications_none_rounded, size: 28),
      ),
    );
  }
}

/// 알림함: 팀원 참여/나감, 모임 확정·변경·취소, 일정 입력 요청/완료
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static (IconData, Color) _style(NotificationType type) => switch (type) {
    NotificationType.memberJoined => (
      Icons.person_add_alt_1,
      AppColors.mainBlue,
    ),
    NotificationType.memberLeft => (Icons.person_remove_outlined, Colors.grey),
    NotificationType.meetingConfirmed => (
      Icons.event_available,
      AppColors.green,
    ),
    NotificationType.meetingChanged => (Icons.edit_calendar, AppColors.orange),
    NotificationType.meetingCanceled => (Icons.event_busy, AppColors.red),
    NotificationType.scheduleRequest => (
      Icons.notifications_active_outlined,
      AppColors.orange,
    ),
    NotificationType.scheduleReady => (Icons.task_alt, AppColors.green),
    NotificationType.unknown => (Icons.notifications_none, Colors.grey),
  };

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '방금';
    if (d.inHours < 1) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    if (d.inDays < 7) return '${d.inDays}일 전';
    return '${t.month}월 ${t.day}일';
  }

  Future<void> _bulkDelete(
    BuildContext context, {
    required bool readOnly,
  }) async {
    final store = AppStore.instance;
    final ok = await confirmDialog(
      context,
      title: readOnly ? '읽은 알림 삭제' : '모든 알림 삭제',
      message: readOnly
          ? '읽은 알림을 모두 삭제할까요?'
          : '받은 알림을 모두 삭제할까요?\n삭제한 알림은 되돌릴 수 없어요.',
      confirmLabel: '삭제',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      final n = await store.deleteNotifications(readOnly: readOnly);
      if (context.mounted) {
        showSnack(context, n == 0 ? '삭제할 알림이 없어요.' : '알림 $n개를 삭제했어요.');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, store.messageOf(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.notifications;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: const Text('알림'),
            actions: [
              if (store.unreadNotificationCount > 0)
                TextButton(
                  onPressed: store.markAllNotificationsRead,
                  child: const Text('모두 읽음'),
                ),
              if (items.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: '알림 삭제',
                  icon: const Icon(Icons.delete_outline),
                  onSelected: (v) =>
                      _bulkDelete(context, readOnly: v == 'read'),
                  itemBuilder: (_) => [
                    if (items.any((n) => n.read))
                      const PopupMenuItem(
                        value: 'read',
                        child: Text('읽은 알림 삭제'),
                      ),
                    const PopupMenuItem(
                      value: 'all',
                      child: Text(
                        '모든 알림 삭제',
                        style: TextStyle(color: AppColors.red),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: items.isEmpty
              ? const EmptyView(
                  icon: Icons.notifications_off_outlined,
                  title: '받은 알림이 없어요.',
                  message: '팀원 참여, 모임 확정, 일정 입력 요청 등을 알려드려요.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final n = items[i];
                    final (icon, color) = _style(n.type);
                    final teamExists = store.teamById(n.teamId) != null;
                    return Dismissible(
                      key: ValueKey(n.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: AppColors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => store.deleteNotification(n.id),
                      child: Material(
                        color: n.read ? Colors.white : AppColors.lightBlue,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 6,
                          ),
                          leading: IconBox(icon: icon, color: color),
                          trailing: IconButton(
                            tooltip: '삭제',
                            icon: const Icon(
                              Icons.close,
                              size: 20,
                              color: Colors.grey,
                            ),
                            onPressed: () {
                              store.deleteNotification(n.id);
                              showSnack(context, '알림을 삭제했어요.');
                            },
                          ),
                          title: Text(
                            n.message,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              fontWeight: n.read
                                  ? FontWeight.normal
                                  : FontWeight.w600,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${n.teamName} · ${_ago(n.createdAt)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          onTap: () {
                            if (!n.read) store.markNotificationRead(n.id);
                            if (teamExists) {
                              openTeamDetail(context, n.teamId);
                            } else {
                              showSnack(context, '더 이상 속해 있지 않은 팀이에요.');
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
