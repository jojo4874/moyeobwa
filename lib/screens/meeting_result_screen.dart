import 'package:flutter/material.dart';

import 'meeting_confirm_screen.dart';
import 'confirmed_meetings_screen.dart';

import 'package:moyeobwa/main.dart';

class MeetingResultScreen extends StatefulWidget {
  final DateTime startDate;
  final DateTime endDate;
  final int minimumDuration;
  final TimeOfDay excludeStartTime;
  final TimeOfDay excludeEndTime;

  final int? editingMeetingIndex;

  const MeetingResultScreen({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.minimumDuration,
    required this.excludeStartTime,
    required this.excludeEndTime,
    this.editingMeetingIndex,
  });

  @override
  State<MeetingResultScreen> createState() => _MeetingResultScreenState();
}

class _MeetingResultScreenState extends State<MeetingResultScreen> {
  final Color mainBlue = const Color(0xFF3678DB);

  late List<_MeetingSlot> firstPriority;
  late List<_MeetingSlot> secondPriority;
  late List<_MeetingSlot> thirdPriority;
  _MeetingSlot? _confirmedSlot;

  // 가상 팀원 4명의 일정
  // 요일: 월요일 1 ~ 일요일 7
  final List<List<_BusyPeriod>> memberSchedules = [
    [
      _BusyPeriod(1, 9 * 60, 12 * 60),
      _BusyPeriod(2, 13 * 60, 17 * 60),
      _BusyPeriod(3, 9 * 60, 12 * 60),
      _BusyPeriod(4, 14 * 60, 18 * 60),
      _BusyPeriod(5, 9 * 60, 11 * 60),
    ],
    [
      _BusyPeriod(1, 13 * 60, 17 * 60),
      _BusyPeriod(2, 9 * 60, 12 * 60),
      _BusyPeriod(3, 14 * 60, 18 * 60),
      _BusyPeriod(4, 9 * 60, 12 * 60),
      _BusyPeriod(5, 13 * 60, 16 * 60),
    ],
    [
      _BusyPeriod(1, 9 * 60, 11 * 60),
      _BusyPeriod(2, 14 * 60, 18 * 60),
      _BusyPeriod(3, 9 * 60, 12 * 60),
      _BusyPeriod(4, 13 * 60, 17 * 60),
      _BusyPeriod(5, 10 * 60, 12 * 60),
    ],
    [
      _BusyPeriod(1, 14 * 60, 18 * 60),
      _BusyPeriod(2, 9 * 60, 11 * 60),
      _BusyPeriod(3, 13 * 60, 17 * 60),
      _BusyPeriod(4, 9 * 60, 11 * 60),
      _BusyPeriod(5, 14 * 60, 18 * 60),
    ],
  ];

  @override
  void initState() {
    super.initState();
    _generateRecommendations();
  }

  // 특정 시간에 참석 가능한 인원 계산
  int _getAvailableCount(DateTime date, int minute) {
    int count = 0;

    for (final schedules in memberSchedules) {
      final isBusy = schedules.any((schedule) {
        return schedule.weekday == date.weekday &&
            minute >= schedule.startMinute &&
            minute < schedule.endMinute;
      });

      if (!isBusy) {
        count++;
      }
    }

    return count;
  }

  // 제외 시간인지 확인
  bool _isExcluded(int minute) {
    final start =
        widget.excludeStartTime.hour * 60 + widget.excludeStartTime.minute;

    final end = widget.excludeEndTime.hour * 60 + widget.excludeEndTime.minute;

    return minute >= start && minute < end;
  }

  // 추천 일정 생성
  void _generateRecommendations() {
    firstPriority = [];
    secondPriority = [];
    thirdPriority = [];

    final startDate = DateTime(
      widget.startDate.year,
      widget.startDate.month,
      widget.startDate.day,
    );

    final endDate = DateTime(
      widget.endDate.year,
      widget.endDate.month,
      widget.endDate.day,
    );

    for (
      DateTime date = startDate;
      !date.isAfter(endDate);
      date = date.add(const Duration(days: 1))
    ) {
      int? currentCount;
      int segmentStart = 0;

      for (int minute = 0; minute < 1440; minute++) {
        final count = _isExcluded(minute)
            ? -1
            : _getAvailableCount(date, minute);

        if (currentCount == null) {
          currentCount = count;
          segmentStart = minute;
        } else if (count != currentCount) {
          _addSegment(date, segmentStart, minute, currentCount);

          currentCount = count;
          segmentStart = minute;
        }
      }

      if (currentCount != null) {
        _addSegment(date, segmentStart, 1440, currentCount);
      }
    }

    // 3순위: 참석 가능 인원이 많은 순서
    thirdPriority.sort((a, b) {
      final countCompare = b.availableCount.compareTo(a.availableCount);

      if (countCompare != 0) return countCompare;

      return b.duration.compareTo(a.duration);
    });

    // 3순위는 최대 3개
    if (thirdPriority.length > 3) {
      thirdPriority = thirdPriority.take(3).toList();
    }
  }

  // 연속된 시간대 저장
  void _addSegment(DateTime date, int start, int end, int availableCount) {
    if (availableCount < 0) return;

    final duration = end - start;

    if (duration < widget.minimumDuration) return;

    final slot = _MeetingSlot(
      date: date,
      startMinute: start,
      endMinute: end,
      availableCount: availableCount,
    );

    if (availableCount == memberSchedules.length) {
      firstPriority.add(slot);
    } else if (availableCount == memberSchedules.length - 1) {
      secondPriority.add(slot);
    } else {
      thirdPriority.add(slot);
    }
  }

  String _formatDate(DateTime date) {
    return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  }

  String _formatTime(int minute) {
    if (minute == 1440) {
      return '12:00 AM';
    }

    return TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);
  }

  // 추천 결과 섹션
  Widget _buildSection(
    String title,
    String description,
    List<_MeetingSlot> slots,
    Color color,
    String priority,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text(
              '${slots.length}개',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 12),

        if (slots.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              '추천 가능한 일정이 없습니다.',
              style: TextStyle(color: Colors.grey),
            ),
          ),

        ...slots.map((slot) {
          final isConfirmed = _confirmedSlot == slot;

          return InkWell(
            onTap: () async {
              final confirmed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (context) => MeetingConfirmScreen(
                    date: slot.date,
                    startMinute: slot.startMinute,
                    endMinute: slot.endMinute,
                    availableCount: slot.availableCount,
                    totalMembers: memberSchedules.length,
                    priority: priority,
                  ),
                ),
              );

              if (confirmed == true && mounted) {
                setState(() {
                  _confirmedSlot = slot;
                });

                // 새로 확정할 일정 생성
                final newMeeting = ConfirmedMeeting(
                  date: slot.date,
                  startMinute: slot.startMinute,
                  endMinute: slot.endMinute,
                  availableCount: slot.availableCount,
                  totalMembers: memberSchedules.length,
                  priority: priority,

                  // 추천에 사용한 설정값 저장
                  searchStartDate: widget.startDate,
                  searchEndDate: widget.endDate,
                  minimumDuration: widget.minimumDuration,
                  excludeStartMinute:
                      widget.excludeStartTime.hour * 60 +
                      widget.excludeStartTime.minute,
                  excludeEndMinute:
                      widget.excludeEndTime.hour * 60 +
                      widget.excludeEndTime.minute,
                );

                // 수정 모드라면 기존 일정 교체
                final editIndex = widget.editingMeetingIndex;

                if (editIndex != null &&
                    editIndex >= 0 &&
                    editIndex < ConfirmedMeetingStore.meetings.length) {
                  ConfirmedMeetingStore.meetings[editIndex] = newMeeting;
                } else {
                  // 신규 등록이라면 목록에 추가
                  ConfirmedMeetingStore.meetings.add(newMeeting);
                }

                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ConfirmedMeetingsScreen(),
                  ),
                  (route) => false,
                );

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('모임 일정이 확정되었습니다.')),
                );
              }
            },
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isConfirmed ? const Color(0xFFEAF2FF) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isConfirmed ? mainBlue : color.withOpacity(0.25),
                  width: isConfirmed ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isConfirmed)
                    const Text(
                      '✓ 확정된 일정',
                      style: TextStyle(
                        color: Color(0xFF3678DB),
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                  Text(
                    _formatDate(slot.date),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    '${_formatTime(slot.startMinute)} - ${_formatTime(slot.endMinute)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    '참석 가능 인원: ${slot.availableCount}/${memberSchedules.length}명',
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  Text(
                    '가능 시간: ${slot.duration}분',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text(
          '추천 일정',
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
            const Text(
              '모임 추천 결과',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              '팀원 4명의 일정을 비교한 결과입니다.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 24),

            _buildSection(
              '1순위 · 모든 팀원 참석 가능',
              '팀원 4명 모두 일정이 비어 있는 시간',
              firstPriority,
              const Color(0xFF3678DB),
              '1순위',
            ),

            const SizedBox(height: 28),

            _buildSection(
              '2순위 · 한 명만 참석 불가',
              '팀원 중 3명이 참석 가능한 시간',
              secondPriority,
              const Color(0xFF269B79),
              '2순위',
            ),

            const SizedBox(height: 28),

            _buildSection(
              '3순위 · 그 외 추천 일정',
              '참석 가능 인원이 많은 순서로 최대 3개',
              thirdPriority,
              const Color(0xFFE39A38),
              '3순위',
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// 팀원의 기존 일정
class _BusyPeriod {
  final int weekday;
  final int startMinute;
  final int endMinute;

  _BusyPeriod(this.weekday, this.startMinute, this.endMinute);
}

// 추천 가능한 시간
class _MeetingSlot {
  final DateTime date;
  final int startMinute;
  final int endMinute;
  final int availableCount;

  _MeetingSlot({
    required this.date,
    required this.startMinute,
    required this.endMinute,
    required this.availableCount,
  });

  int get duration => endMinute - startMinute;
}
