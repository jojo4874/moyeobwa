import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'meeting_setting_screen.dart';

import 'dart:math';

import 'confirmed_meetings_screen.dart';

class TeamInfo {
  final String name;
  final String inviteCode;
  final int memberCount;

  TeamInfo({
    required this.name,
    required this.inviteCode,
    required this.memberCount,
  });
}

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  static const Color mainBlue = Color(0xFF3678DB);

  final List<TeamInfo> _teams = [
    TeamInfo(name: '2학년 프로젝트 팀', inviteCode: '123456', memberCount: 4),
  ];

  // 팀 생성
  Future<void> _createTeam() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('팀 만들기'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: '팀 이름을 입력하세요.',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            ElevatedButton(
              onPressed: () {
                if (controller.text.trim().isNotEmpty) {
                  Navigator.pop(context, controller.text.trim());
                }
              },
              child: const Text('생성'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (!mounted || name == null) return;

    // 6자리 숫자 초대 코드 생성
    String code;

    do {
      code = (100000 + Random().nextInt(900000)).toString();
    } while (_teams.any((team) => team.inviteCode == code));

    setState(() {
      _teams.add(TeamInfo(name: name, inviteCode: code, memberCount: 1));
    });

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$name 팀이 생성되었습니다.')));
  }

  Future<void> _joinTeam() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    // 입력한 코드가 존재하는 팀 코드인지 확인
    String? validateCode(String? value) {
      if (value == null || value.length != 6) {
        return '6자리를 입력해 주세요.';
      }

      final matchingIndex = _teams.indexWhere(
        (team) => team.inviteCode == value,
      );

      if (matchingIndex == -1) {
        return '존재하지 않는 팀입니다.';
      }

      return null;
    }

    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('팀 참여하기'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              autovalidateMode: AutovalidateMode.disabled,
              validator: validateCode,
              decoration: const InputDecoration(
                hintText: '6자리 초대 코드 입력',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, controller.text);
                }
              },
              child: const Text('참여하기'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (code == null) return;

    final matchingIndex = _teams.indexWhere((team) => team.inviteCode == code);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('이미 참여 중인 팀입니다: ${_teams[matchingIndex].name}')),
    );
  }

  // 팀 카드
  Widget _buildTeamCard(TeamInfo team) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.groups, color: mainBlue, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      team.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '팀원 ${team.memberCount}명',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),

          const SizedBox(height: 17),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F7FA),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '초대 코드',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                Row(
                  children: [
                    Text(
                      team.inviteCode,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(width: 5),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('실제 코드 복사는 Firebase 연동 후 구현합니다.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 17, color: mainBlue),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 13),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const MeetingSettingScreen(),
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: mainBlue,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text('팀 일정 확인'),
            ),
          ),
          const SizedBox(height: 8),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ConfirmedMeetingsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.event_available),
              label: const Text('확정된 일정 확인'),
              style: OutlinedButton.styleFrom(
                foregroundColor: mainBlue,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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

          const SizedBox(height: 25),

          // 팀 생성 및 참여 버튼
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _createTeam,
                  icon: const Icon(Icons.add),
                  label: const Text('팀 만들기'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mainBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _joinTeam,
                  icon: const Icon(Icons.group_add),
                  label: const Text('팀 참여하기'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: mainBlue,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 32),

          // 팀 목록
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '참여 중인 팀',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              Text(
                '${_teams.length}개',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),

          const SizedBox(height: 15),

          if (_teams.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  children: [
                    Icon(Icons.groups_outlined, size: 55, color: Colors.grey),
                    SizedBox(height: 12),
                    Text(
                      '참여 중인 팀이 없습니다.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._teams.map(_buildTeamCard),
        ],
      ),
    );
  }
}
