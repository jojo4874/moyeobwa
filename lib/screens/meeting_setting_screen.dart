import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'meeting_result_screen.dart';

class MeetingSettingScreen extends StatefulWidget {
  final int? editingMeetingIndex;

  // 기존 모임 설정값
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;
  final int? initialMinimumDuration;
  final int? initialExcludeStartMinute;
  final int? initialExcludeEndMinute;

  const MeetingSettingScreen({
    super.key,
    this.editingMeetingIndex,
    this.initialStartDate,
    this.initialEndDate,
    this.initialMinimumDuration,
    this.initialExcludeStartMinute,
    this.initialExcludeEndMinute,
  });

  @override
  State<MeetingSettingScreen> createState() => _MeetingSettingScreenState();
}

class _MeetingSettingScreenState extends State<MeetingSettingScreen> {
  final Color mainColor = const Color(0xFF3678DB);

  DateTime? startDate;
  DateTime? endDate;

  int minimumDuration = 60;
  final TextEditingController durationController = TextEditingController(
    text: '60',
  );

  TimeOfDay excludeStartTime = const TimeOfDay(hour: 0, minute: 0);

  TimeOfDay excludeEndTime = const TimeOfDay(hour: 7, minute: 0);

  @override
  void initState() {
    super.initState();

    startDate = widget.initialStartDate;
    endDate = widget.initialEndDate;

    minimumDuration = widget.initialMinimumDuration ?? 60;
    durationController.text = minimumDuration.toString();

    final excludeStart = widget.initialExcludeStartMinute ?? 0;
    final excludeEnd = widget.initialExcludeEndMinute ?? 420;

    excludeStartTime = TimeOfDay(
      hour: excludeStart ~/ 60,
      minute: excludeStart % 60,
    );

    excludeEndTime = TimeOfDay(hour: excludeEnd ~/ 60, minute: excludeEnd % 60);
  }

  // 날짜 선택
  Future<void> selectDate(bool isStart) async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: isStart
          ? (startDate ?? DateTime.now())
          : (endDate ?? startDate ?? DateTime.now()),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (selectedDate == null) return;

    setState(() {
      if (isStart) {
        startDate = selectedDate;

        if (endDate != null && endDate!.isBefore(selectedDate)) {
          endDate = null;
        }
      } else {
        if (startDate == null || selectedDate.isBefore(startDate!)) {
          return;
        }

        endDate = selectedDate;
      }
    });
  }

  // 시간 선택
  Future<void> selectTime(bool isStart) async {
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: isStart ? excludeStartTime : excludeEndTime,
    );

    if (selectedTime == null) return;

    setState(() {
      if (isStart) {
        excludeStartTime = selectedTime;
      } else {
        excludeEndTime = selectedTime;
      }
    });
  }

  // 날짜 표시
  String formatDate(DateTime? date) {
    if (date == null) return '날짜 선택';

    return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text(
          '모임 일정 설정',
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
              '모임 날짜를 설정해 주세요',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              '선택한 기간 안에서 팀원들의 가능한 시간을 찾아요.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),

            const SizedBox(height: 28),

            // 날짜 설정
            _buildSectionTitle('1. 모임 가능 날짜'),

            Row(
              children: [
                Expanded(
                  child: _buildSelectBox(
                    title: '시작일',
                    value: formatDate(startDate),
                    onTap: () => selectDate(true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildSelectBox(
                    title: '종료일',
                    value: formatDate(endDate),
                    onTap: () => selectDate(false),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // 최소 모임 시간
            _buildSectionTitle('2. 최소 모임 시간'),

            const SizedBox(height: 12),

            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [30, 60, 90, 120, 150, 180].map((minute) {
                final isSelected = minimumDuration == minute;

                return ChoiceChip(
                  label: Text('${minute}분'),
                  selected: isSelected,
                  selectedColor: mainColor.withOpacity(0.15),
                  checkmarkColor: mainColor,
                  labelStyle: TextStyle(
                    color: isSelected ? mainColor : Colors.black87,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        minimumDuration = minute;

                        // 직접 입력했던 숫자 삭제
                        durationController.clear();
                      });
                    }
                  },
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            const Text(
              '직접 입력 (분)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: durationController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                hintText: '예: 70',
                suffixText: '분',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              onChanged: (value) {
                final duration = int.tryParse(value);

                if (duration != null && duration > 0) {
                  setState(() {
                    minimumDuration = duration;
                  });
                }
              },
            ),

            const SizedBox(height: 28),

            // 제외 시간
            _buildSectionTitle('3. 제외할 시간'),

            const SizedBox(height: 8),

            const Text(
              '모임을 진행하지 않을 시간대를 설정해 주세요.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildSelectBox(
                    title: '시작 시간',
                    value: excludeStartTime.format(context),
                    onTap: () => selectTime(true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildSelectBox(
                    title: '종료 시간',
                    value: excludeEndTime.format(context),
                    onTap: () => selectTime(false),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: mainColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: mainColor, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '기본 설정은 00:00 ~ 07:00입니다.',
                      style: TextStyle(fontSize: 12, color: Colors.black87),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 36),

            // 추천 버튼
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  if (startDate == null || endDate == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('모임 날짜를 선택해 주세요.')),
                    );
                    return;
                  }

                  if (excludeStartTime.hour * 60 + excludeStartTime.minute >=
                      excludeEndTime.hour * 60 + excludeEndTime.minute) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('제외 시간 범위를 확인해 주세요.')),
                    );
                    return;
                  }

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => MeetingResultScreen(
                        startDate: startDate!,
                        endDate: endDate!,
                        minimumDuration: minimumDuration,
                        excludeStartTime: excludeStartTime,
                        excludeEndTime: excludeEndTime,
                        editingMeetingIndex: widget.editingMeetingIndex,
                      ),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '추천 일정 확인하기',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 섹션 제목
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  // 선택 상자
  Widget _buildSelectBox({
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: Color(0xFF3678DB),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
