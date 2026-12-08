import 'package:flutter/material.dart';

import '../schedule_visibility_store.dart';

class MyScreen extends StatefulWidget {
  const MyScreen({super.key});

  @override
  State<MyScreen> createState() => _MyScreenState();
}

class _MyScreenState extends State<MyScreen> {
  final Color mainBlue = const Color(0xFF3678DB);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text(
          '마이페이지',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 프로필 영역
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: mainBlue.withOpacity(0.12),
                    child: Icon(Icons.person, size: 35, color: mainBlue),
                  ),
                  const SizedBox(width: 16),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '사용자',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        '모여봐와 함께 일정을 관리해 보세요.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // 일정 공개 설정
            const Text(
              '일정 공개 설정',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.visibility_outlined, color: mainBlue),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '일정 상세 비공개',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Switch(
                        value: ScheduleVisibilityStore.isPrivate,
                        activeThumbColor: mainBlue,
                        onChanged: (value) {
                          setState(() {
                            ScheduleVisibilityStore.isPrivate = value;
                          });
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Text(
                    ScheduleVisibilityStore.isPrivate
                        ? '다른 팀원에게 일정 상세 내용을 공개하지 않습니다. 일정이 있는 시간은 모임 추천에 반영됩니다.'
                        : '다른 팀원이 내 일정 상세 내용을 확인할 수 있습니다.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.grey,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // 앱 설정
            const Text(
              '앱 설정',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  _buildMenuItem(
                    icon: Icons.notifications_outlined,
                    title: '알림 설정',
                    onTap: () {
                      _showMessage('알림 설정은 추후 구현할 예정입니다.');
                    },
                  ),
                  const Divider(height: 1, indent: 55),
                  _buildMenuItem(
                    icon: Icons.help_outline,
                    title: '이용 안내',
                    onTap: () {
                      _showMessage('이용 안내는 추후 구현할 예정입니다.');
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // 계정 관리
            const Text(
              '계정 관리',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: _buildMenuItem(
                icon: Icons.logout,
                title: '로그아웃',
                iconColor: Colors.red,
                onTap: () {
                  _showMessage('로그아웃 기능은 추후 구현할 예정입니다.');
                },
              ),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // 메뉴 항목
  // 메뉴 항목
  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF3678DB),
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: Icon(icon, color: iconColor),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }

  // 안내 메시지
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
