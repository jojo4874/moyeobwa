import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../data/app_store.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';

enum _BulkMode { weekly, dates }

/// 매주 반복 등록의 한 줄 (예: 자료구조 / 월·수 / 09:00-10:30)
class _WeeklyEntry {
  final TextEditingController title = TextEditingController();
  Set<int> weekdays = {};
  int start = 9 * 60;
  int end = 10 * 60 + 30;

  void dispose() => title.dispose();
}

/// 일정 일괄 등록 화면
/// - 매주 반복: 학기 시간표처럼 기간 + 요일 + 시간으로 여러 항목을 한 번에 등록
/// - 날짜 선택: 같은 일정을 여러 날짜에 한 번에 등록
class BulkScheduleScreen extends StatefulWidget {
  const BulkScheduleScreen({super.key});

  @override
  State<BulkScheduleScreen> createState() => _BulkScheduleScreenState();
}

class _BulkScheduleScreenState extends State<BulkScheduleScreen> {
  final AppStore _store = AppStore.instance;

  _BulkMode _mode = _BulkMode.weekly;
  late bool _isPrivate = _store.me.defaultPrivate;

  // 매주 반복
  late DateTime _periodStart = dateOnly(DateTime.now());
  late DateTime _periodEnd = _periodStart.add(const Duration(days: 7 * 16 - 1));
  final List<_WeeklyEntry> _entries = [_WeeklyEntry()];

  // 날짜 선택
  final _datesTitle = TextEditingController();
  final Set<DateTime> _selectedDates = {};
  DateTime _focusedDay = DateTime.now();
  int _datesStart = 9 * 60;
  int _datesEnd = 10 * 60;

  @override
  void dispose() {
    for (final e in _entries) {
      e.dispose();
    }
    _datesTitle.dispose();
    super.dispose();
  }

  List<DateTime> _datesFor(Set<int> weekdays) => [
    for (
      var d = _periodStart;
      !d.isAfter(_periodEnd);
      d = DateTime(d.year, d.month, d.day + 1)
    )
      if (weekdays.contains(d.weekday)) d,
  ];

  int get _previewCount {
    if (_mode == _BulkMode.dates) return _selectedDates.length;
    return _entries.fold(0, (sum, e) => sum + _datesFor(e.weekdays).length);
  }

  Future<void> _pickPeriod() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
      initialDateRange: DateTimeRange(start: _periodStart, end: _periodEnd),
    );
    if (range == null) return;
    setState(() {
      _periodStart = dateOnly(range.start);
      _periodEnd = dateOnly(range.end);
    });
  }

  Future<int?> _pickTime(int initial, {bool isEnd = false}) async {
    final m = await pickMinute(context, initial);
    if (m == null) return null;
    return isEnd && m == 0 ? 1440 : m;
  }

  void _save() {
    var total = 0;

    if (_mode == _BulkMode.weekly) {
      for (final (i, e) in _entries.indexed) {
        final label = '${i + 1}번 항목';
        if (e.title.text.trim().isEmpty) {
          return showSnack(context, '$label의 일정 이름을 입력해 주세요.');
        }
        if (e.weekdays.isEmpty) {
          return showSnack(context, '$label의 요일을 선택해 주세요.');
        }
        if (e.end <= e.start) {
          return showSnack(context, '$label의 종료 시간이 시작 시간보다 늦어야 합니다.');
        }
      }
      for (final e in _entries) {
        total += _store.addSchedulesBulk(
          title: e.title.text.trim(),
          dates: _datesFor(e.weekdays),
          startMinute: e.start,
          endMinute: e.end,
          isPrivate: _isPrivate,
        );
      }
    } else {
      if (_datesTitle.text.trim().isEmpty) {
        return showSnack(context, '일정 이름을 입력해 주세요.');
      }
      if (_selectedDates.isEmpty) {
        return showSnack(context, '달력에서 날짜를 선택해 주세요.');
      }
      if (_datesEnd <= _datesStart) {
        return showSnack(context, '종료 시간이 시작 시간보다 늦어야 합니다.');
      }
      total = _store.addSchedulesBulk(
        title: _datesTitle.text.trim(),
        dates: _selectedDates.toList()..sort(),
        startMinute: _datesStart,
        endMinute: _datesEnd,
        isPrivate: _isPrivate,
      );
    }

    showSnack(context, '일정 $total개가 등록되었습니다.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('일정 일괄 등록')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<_BulkMode>(
            segments: const [
              ButtonSegment(
                value: _BulkMode.weekly,
                icon: Icon(Icons.repeat),
                label: Text('매주 반복'),
              ),
              ButtonSegment(
                value: _BulkMode.dates,
                icon: Icon(Icons.date_range),
                label: Text('날짜 여러 개'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 10),
          Text(
            _mode == _BulkMode.weekly
                ? '수업 시간표처럼 매주 반복되는 일정을 기간 단위로 한 번에 등록해요.'
                : '같은 일정을 달력에서 고른 여러 날짜에 한 번에 등록해요.',
            style: const TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const SizedBox(height: 20),
          if (_mode == _BulkMode.weekly)
            ..._buildWeekly()
          else
            ..._buildDates(),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPrivate,
              activeThumbColor: AppColors.mainBlue,
              onChanged: (v) => setState(() => _isPrivate = v),
              title: const Text(
                '비공개로 등록',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                '팀원에게 일정 이름을 숨깁니다.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionButton(
        label: _previewCount == 0 ? '등록하기' : '일정 $_previewCount개 등록하기',
        onPressed: _save,
      ),
    );
  }

  List<Widget> _buildWeekly() {
    return [
      SelectBox(
        label: '반복 기간',
        value: '${formatDateDot(_periodStart)} ~ ${formatDateDot(_periodEnd)}',
        onTap: _pickPeriod,
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        children: [
          for (final (label, weeks) in [
            ('4주', 4),
            ('8주', 8),
            ('16주(한 학기)', 16),
          ])
            ActionChip(
              label: Text(label, style: const TextStyle(fontSize: 12)),
              onPressed: () => setState(() {
                _periodEnd = _periodStart.add(Duration(days: 7 * weeks - 1));
              }),
            ),
        ],
      ),
      const SizedBox(height: 16),
      for (final (i, e) in _entries.indexed) _buildEntryCard(i, e),
      OutlinedButton.icon(
        onPressed: () => setState(() => _entries.add(_WeeklyEntry())),
        icon: const Icon(Icons.add),
        label: const Text('항목 추가'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.mainBlue,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    ];
  }

  Widget _buildEntryCard(int index, _WeeklyEntry e) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${index + 1}번 항목',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.mainBlue,
                ),
              ),
              const Spacer(),
              if (_entries.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    _entries.removeAt(index).dispose();
                  }),
                  icon: const Icon(Icons.close, size: 20, color: Colors.grey),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: e.title,
            decoration: const InputDecoration(
              hintText: '일정 이름 (예: 자료구조 수업)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final weekday = i + 1;
              final selected = e.weekdays.contains(weekday);
              return GestureDetector(
                onTap: () => setState(() {
                  selected
                      ? e.weekdays.remove(weekday)
                      : e.weekdays.add(weekday);
                }),
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.mainBlue : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? AppColors.mainBlue
                          : Colors.grey.shade300,
                    ),
                  ),
                  child: Text(
                    weekdayLabels[i],
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: selected
                          ? Colors.white
                          : (weekday >= 6 ? Colors.redAccent : Colors.black87),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SelectBox(
                  label: '시작',
                  value: formatMinute(e.start),
                  icon: Icons.schedule,
                  onTap: () async {
                    final m = await _pickTime(e.start);
                    if (m != null) setState(() => e.start = m);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectBox(
                  label: '종료',
                  value: formatMinute(e.end),
                  icon: Icons.schedule,
                  onTap: () async {
                    final m = await _pickTime(e.end, isEnd: true);
                    if (m != null) setState(() => e.end = m);
                  },
                ),
              ),
            ],
          ),
          if (e.weekdays.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '→ ${_datesFor(e.weekdays).length}개 일정',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildDates() {
    return [
      TextField(
        controller: _datesTitle,
        decoration: const InputDecoration(
          hintText: '일정 이름 (예: 아르바이트)',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: SelectBox(
              label: '시작',
              value: formatMinute(_datesStart),
              icon: Icons.schedule,
              onTap: () async {
                final m = await _pickTime(_datesStart);
                if (m != null) setState(() => _datesStart = m);
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SelectBox(
              label: '종료',
              value: formatMinute(_datesEnd),
              icon: Icons.schedule,
              onTap: () async {
                final m = await _pickTime(_datesEnd, isEnd: true);
                if (m != null) setState(() => _datesEnd = m);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: TableCalendar<void>(
          firstDay: DateTime.utc(2020, 1, 1),
          lastDay: DateTime.utc(2035, 12, 31),
          focusedDay: _focusedDay,
          rowHeight: 42,
          headerStyle: HeaderStyle(
            titleCentered: true,
            formatButtonVisible: false,
            titleTextFormatter: (date, locale) =>
                '${date.year}년 ${date.month}월',
          ),
          daysOfWeekStyle: DaysOfWeekStyle(
            dowTextFormatter: (date, locale) => weekdayLabel(date.weekday),
          ),
          calendarStyle: const CalendarStyle(
            outsideDaysVisible: false,
            selectedDecoration: BoxDecoration(
              color: AppColors.mainBlue,
              shape: BoxShape.circle,
            ),
          ),
          selectedDayPredicate: (day) => _selectedDates.contains(dateOnly(day)),
          onDaySelected: (day, focused) {
            setState(() {
              final d = dateOnly(day);
              _selectedDates.contains(d)
                  ? _selectedDates.remove(d)
                  : _selectedDates.add(d);
              _focusedDay = focused;
            });
          },
          onPageChanged: (focused) => _focusedDay = focused,
        ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Text(
            '선택한 날짜 ${_selectedDates.length}개',
            style: const TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const Spacer(),
          if (_selectedDates.isNotEmpty)
            TextButton(
              onPressed: () => setState(_selectedDates.clear),
              child: const Text('선택 초기화'),
            ),
        ],
      ),
    ];
  }
}
