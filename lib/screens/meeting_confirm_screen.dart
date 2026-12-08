
import 'package:flutter/material.dart';

class MeetingConfirmScreen extends StatelessWidget {
  final DateTime date;
  final int startMinute;
  final int endMinute;
  final int availableCount;
  final int totalMembers;
  final String priority;

  const MeetingConfirmScreen({
    super.key,
    required this.date,
    required this.startMinute,
    required this.endMinute,
    required this.availableCount,
    required this.totalMembers,
    required this.priority,
  });

  String _formatTime(int minute) {
    final hour = minute ~/ 60;
    final min = minute % 60;

    final period = hour < 12 ? 'AM' : 'PM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$period $displayHour:${min.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final duration = endMinute - startMinute;

    return Scaffold(
      appBar: AppBar(
        title: const Text('모임 일정 확정'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '선택한 모임 일정',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F7FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF3678DB),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${date.year}년 ${date.month}월 ${date.day}일',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${_formatTime(startMinute)} ~ ${_formatTime(endMinute)}',
                    style: const TextStyle(
                      fontSize: 18,
                    ),
                  ),
                  const Divider(height: 28),
                  Text('참석 가능 인원: $availableCount명 / $totalMembers명'),
                  const SizedBox(height: 8),
                  Text('모임 시간: $duration분'),
                  const SizedBox(height: 8),
                  Text('추천 우선순위: $priority'),
                ],
              ),
            ),

            const Spacer(),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context, true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3678DB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '일정 확정하기',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
