
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

class ScheduleItem {
  final String title;
  final String time;

  ScheduleItem({
    required this.title,
    required this.time,
  });
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const Color mainBlue = Color(0xFF3678DB);

  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  late Map<DateTime, List<ScheduleItem>> _events;

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  @override
  void initState() {
    super.initState();

    final today = _dateOnly(DateTime.now());

    _events = {
      today: [
        ScheduleItem(
          title: '자료구조 수업',
          time: '09:00 AM - 12:00 PM',
        ),
      ],
      today.add(const Duration(days: 2)): [
        ScheduleItem(
          title: '팀 프로젝트 회의',
          time: '2:00 PM - 3:30',
        ),
      ],
      today.add(const Duration(days: 4)): [
        ScheduleItem(
          title: '자바 수업',
          time: '10:00 AM - 12:00 PM',
        ),
      ],
    };
  }

  List<ScheduleItem> _getEvents(DateTime day) {
    return _events[_dateOnly(day)] ?? [];
  }

  Future<void> _addSchedule() async {
    final controller = TextEditingController();

    final title = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('일정 추가'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '일정 이름을 입력하세요.',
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
                  Navigator.pop(
                    context,
                    controller.text.trim(),
                  );
                }
              },
              child: const Text('다음'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (!mounted || title == null) return;

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );

    if (!mounted || selectedTime == null) return;

    final endTime = TimeOfDay(
      hour: (selectedTime.hour + 1) % 24,
      minute: selectedTime.minute,
    );

    final newSchedule = ScheduleItem(
      title: title,
      time:
          '${selectedTime.format(context)} - ${endTime.format(context)}',
    );

    setState(() {
      final date = _dateOnly(_selectedDay);

      _events.putIfAbsent(date, () => []);
      _events[date]!.add(newSchedule);

      _events[date]!.sort(
        (a, b) => a.time.compareTo(b.time),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final schedules = _getEvents(_selectedDay);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 상단 제목
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '내 일정',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                onPressed: _addSchedule,
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: mainBlue,
                  size: 28,
                ),
              ),
            ],
          ),
        ),

        // 달력
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TableCalendar<ScheduleItem>(
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.utc(2035, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) {
              return isSameDay(_selectedDay, day);
            },
            eventLoader: _getEvents,
            startingDayOfWeek: StartingDayOfWeek.sunday,
            headerStyle: HeaderStyle(
              titleCentered: true,
              formatButtonVisible: false,
              titleTextStyle: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              headerPadding: const EdgeInsets.symmetric(
                vertical: 12,
              ),
              leftChevronIcon: const Icon(
                Icons.chevron_left,
                color: mainBlue,
              ),
              rightChevronIcon: const Icon(
                Icons.chevron_right,
                color: mainBlue,
              ),
              titleTextFormatter: (date, locale) {
                return '${date.year}년 ${date.month}월';
              },
            ),
            daysOfWeekHeight: 35,
            daysOfWeekStyle: const DaysOfWeekStyle(
              weekdayStyle: TextStyle(
                color: Colors.black54,
                fontWeight: FontWeight.w600,
              ),
              weekendStyle: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
            calendarStyle: CalendarStyle(
              outsideDaysVisible: false,
              selectedDecoration: const BoxDecoration(
                color: mainBlue,
                shape: BoxShape.circle,
              ),
              todayDecoration: BoxDecoration(
                color: mainBlue.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              todayTextStyle: const TextStyle(
                color: mainBlue,
                fontWeight: FontWeight.bold,
              ),
              selectedTextStyle: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
              markerDecoration: const BoxDecoration(
                color: mainBlue,
                shape: BoxShape.circle,
              ),
              markersMaxCount: 3,
              markerSize: 5,
              cellMargin: const EdgeInsets.all(5),
            ),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
            },
          ),
        ),

        const Divider(height: 25),

        // 선택한 날짜 및 일정 목록
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_selectedDay.month}월 ${_selectedDay.day}일 일정',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 15),

                Expanded(
                  child: schedules.isEmpty
                      ? const Center(
                          child: Text(
                            '등록된 일정이 없습니다.',
                            style: TextStyle(
                              color: Colors.grey,
                              fontSize: 14,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: schedules.length,
                          separatorBuilder: (context, index) {
                            return const SizedBox(height: 10);
                          },
                          itemBuilder: (context, index) {
                            final schedule = schedules[index];

                            return Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: Colors.grey.shade200,
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEAF2FF),
                                      borderRadius:
                                          BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.event_note,
                                      color: mainBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          schedule.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          schedule.time,
                                          style: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),

        // 일정 추가 버튼
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 15),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _addSchedule,
              icon: const Icon(Icons.add),
              label: const Text('일정 추가'),
              style: ElevatedButton.styleFrom(
                backgroundColor: mainBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
