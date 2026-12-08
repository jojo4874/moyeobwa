import 'package:flutter/material.dart';
import 'package:moyeobwa/main.dart';

import 'meeting_setting_screen.dart';

// 확정된 일정 정보

// 확정된 일정 정보
class ConfirmedMeeting {
  DateTime date;
  int startMinute;
  int endMinute;
  final int availableCount;
  final int totalMembers;
  final String priority;

  // 일정을 추천받을 때 사용한 설정값
  final DateTime searchStartDate;
  final DateTime searchEndDate;
  final int minimumDuration;
  final int excludeStartMinute;
  final int excludeEndMinute;

  ConfirmedMeeting({
    required this.date,
    required this.startMinute,
    required this.endMinute,
    required this.availableCount,
    required this.totalMembers,
    required this.priority,
    required this.searchStartDate,
    required this.searchEndDate,
    required this.minimumDuration,
    required this.excludeStartMinute,
    required this.excludeEndMinute,
  });

  int get duration => endMinute - startMinute;
}

// 확정된 일정 임시 저장소
class ConfirmedMeetingStore {
  static final List<ConfirmedMeeting> meetings = [];
}

// 확정된 일정 확인 화면
class ConfirmedMeetingsScreen extends StatefulWidget {
  const ConfirmedMeetingsScreen({super.key});

  @override
  State<ConfirmedMeetingsScreen> createState() =>
      _ConfirmedMeetingsScreenState();
}

class _ConfirmedMeetingsScreenState extends State<ConfirmedMeetingsScreen> {
  final Color mainBlue = const Color(0xFF3678DB);

  String _formatTime(int minute) {
    final hour = minute ~/ 60;
    final min = minute % 60;

    final period = hour < 12 ? 'AM' : 'PM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$period $displayHour:${min.toString().padLeft(2, '0')}';
  }

  String _formatDate(DateTime date) {
    return '${date.year}년 ${date.month}월 ${date.day}일';
  }

  // 모임 설정 화면으로 이동하여 일정 수정
  void _editMeeting(int index) {
    final meeting = ConfirmedMeetingStore.meetings[index];

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MeetingSettingScreen(
          editingMeetingIndex: index,
          initialStartDate: meeting.searchStartDate,
          initialEndDate: meeting.searchEndDate,
          initialMinimumDuration: meeting.minimumDuration,
          initialExcludeStartMinute: meeting.excludeStartMinute,
          initialExcludeEndMinute: meeting.excludeEndMinute,
        ),
      ),
    );
  }

  // 일정 취소 확인
  void _cancelMeeting(int index) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('일정 취소'),
          content: const Text('이 확정된 모임 일정을 취소하시겠습니까?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('아니요'),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  ConfirmedMeetingStore.meetings.removeAt(index);
                });

                Navigator.pop(dialogContext);

                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('일정이 취소되었습니다.')));
              },
              child: const Text('취소하기', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final meetings = ConfirmedMeetingStore.meetings;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text(
          '확정된 모임 일정',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(
                builder: (context) => const MainScreen(initialIndex: 2),
              ),
              (route) => false,
            );
          },
        ),
      ),
      body: meetings.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 60,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '확정된 모임 일정이 없습니다.',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '추천 일정에서 원하는 시간을 확정해 주세요.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: meetings.length,
              itemBuilder: (context, index) {
                final meeting = meetings[index];

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: mainBlue.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.event_available, color: mainBlue),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              '확정된 일정',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF3678DB),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              _editMeeting(index);
                            },
                            icon: Icon(Icons.edit_outlined, color: mainBlue),
                            tooltip: '일정 수정',
                          ),
                          IconButton(
                            onPressed: () {
                              _cancelMeeting(index);
                            },
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                            tooltip: '일정 취소',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _formatDate(meeting.date),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${_formatTime(meeting.startMinute)} ~ ${_formatTime(meeting.endMinute)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Divider(height: 24),
                      Text(
                        '참석 가능 인원: ${meeting.availableCount}/${meeting.totalMembers}명',
                      ),
                      const SizedBox(height: 6),
                      Text('모임 시간: ${meeting.duration}분'),
                      const SizedBox(height: 6),
                      Text('추천 우선순위: ${meeting.priority}'),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
