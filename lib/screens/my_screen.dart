import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../widgets/common.dart';
import 'confirmed_meetings_screen.dart';

class MyScreen extends StatelessWidget {
  const MyScreen({super.key});

  Future<void> _editName(BuildContext context) async {
    final store = AppStore.instance;
    final controller = TextEditingController(text: store.me.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이름 변경'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 12,
          decoration: const InputDecoration(
            hintText: '팀원에게 보여질 이름',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      store.updateMyProfile(name: name);
    }
  }

  void _showGuide(BuildContext context) {
    const steps = [
      ('1. 내 일정 등록', '달력에 일정을 추가하세요. 수업처럼 반복되는 일정은 "일괄 등록"으로 한 번에 넣을 수 있어요.'),
      ('2. 팀 만들기', '팀을 만들면 6자리 참여 코드가 생성돼요. 코드를 팀원에게 공유하세요.'),
      ('3. 팀 참여', '팀원은 "팀 참여하기"에서 참여 코드를 입력해 들어올 수 있어요.'),
      ('4. 조건 설정', '날짜·요일·시간 범위, 최소 모임 시간, 완충 시간을 설정하세요.'),
      (
        '5. 추천 및 확정',
        '1순위(전원 가능), 2순위(1명 불가), 3순위(그 외 상위 5개) 중 원하는 시간을 골라 확정하세요.',
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '모여봐 이용 안내',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              for (final (title, body) in steps) ...[
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.mainBlue,
                  ),
                ),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final me = store.me;
        final now = DateTime.now();
        final upcomingMeetings = store.myMeetings
            .where((m) => m.end.isAfter(now))
            .length;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('마이페이지')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              AppCard(
                padding: const EdgeInsets.all(20),
                onTap: () => _editName(context),
                child: Row(
                  children: [
                    MemberAvatar(
                      name: me.name,
                      color: AppColors.mainBlue,
                      radius: 30,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            me.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            '눌러서 이름 변경',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.edit_outlined, color: Colors.grey),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('내 일정', '${store.mySchedules.length}'),
                  const SizedBox(width: 10),
                  _stat('참여 팀', '${store.myTeams.length}'),
                  const SizedBox(width: 10),
                  _stat('예정 모임', '$upcomingMeetings'),
                ],
              ),
              const SizedBox(height: 28),
              const SectionHeader(title: '일정 공개 설정'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: me.hideAllDetails,
                      activeThumbColor: AppColors.mainBlue,
                      onChanged: (v) =>
                          store.updateMyProfile(hideAllDetails: v),
                      title: const Text(
                        '모든 일정 상세 비공개',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        me.hideAllDetails
                            ? '팀원에게 모든 일정이 "비공개 일정"으로 표시됩니다.'
                            : '일정별 공개 설정에 따라 표시됩니다.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: me.defaultPrivate,
                      activeThumbColor: AppColors.mainBlue,
                      onChanged: (v) =>
                          store.updateMyProfile(defaultPrivate: v),
                      title: const Text(
                        '새 일정 기본 비공개',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        '일정을 추가할 때 비공개가 기본으로 선택됩니다.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  '비공개여도 일정이 있는 시간은 모임 추천에 반영됩니다.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 28),
              const SectionHeader(title: '앱 설정'),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _menu(
                      icon: Icons.event_available,
                      title: '확정된 모임 전체',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ConfirmedMeetingsScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 55),
                    _menu(
                      icon: Icons.notifications_outlined,
                      title: '알림 설정',
                      onTap: () => showSnack(
                        context,
                        '알림은 Firebase 연동(FCM) 후 제공될 예정입니다.',
                      ),
                    ),
                    const Divider(height: 1, indent: 55),
                    _menu(
                      icon: Icons.help_outline,
                      title: '이용 안내',
                      onTap: () => _showGuide(context),
                    ),
                    const Divider(height: 1, indent: 55),
                    _menu(
                      icon: Icons.restart_alt,
                      title: '데모 데이터 초기화',
                      onTap: () async {
                        final ok = await confirmDialog(
                          context,
                          title: '데모 데이터 초기화',
                          message: '모든 일정과 팀을 처음 상태로 되돌립니다.',
                          confirmLabel: '초기화',
                          destructive: true,
                        );
                        if (ok) store.resetDemoData();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const SectionHeader(title: '계정 관리'),
              AppCard(
                padding: EdgeInsets.zero,
                child: _menu(
                  icon: Icons.logout,
                  title: '로그아웃',
                  iconColor: AppColors.red,
                  onTap: () =>
                      showSnack(context, '로그아웃은 Firebase 인증 연동 후 구현됩니다.'),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.mainBlue,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color iconColor = AppColors.mainBlue,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: onTap,
    );
  }
}
