import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_store.dart';
import '../models/meeting_condition.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'meeting_result_screen.dart';

/// 모임 추천 조건 설정 화면
/// (날짜 범위, 요일, 시간 범위, 최소 모임 시간, 완충 시간)
class MeetingSettingScreen extends StatefulWidget {
  final String teamId;

  /// 기존 확정 모임을 다시 조율할 때 그 모임 id
  final String? editingMeetingId;

  const MeetingSettingScreen({
    super.key,
    required this.teamId,
    this.editingMeetingId,
  });

  @override
  State<MeetingSettingScreen> createState() => _MeetingSettingScreenState();
}

class _MeetingSettingScreenState extends State<MeetingSettingScreen> {
  static const _durationPresets = [30, 60, 90, 120, 180];
  static const _bufferPresets = [10, 15, 30, 60];

  final AppStore _store = AppStore.instance;
  late MeetingCondition _c;
  final _durationController = TextEditingController();
  bool _bufferOn = false;

  @override
  void initState() {
    super.initState();
    final saved = _store.teamById(widget.teamId)?.condition;
    _c = saved?.copy() ?? MeetingCondition.defaults();

    // 저장된 날짜 범위가 이미 지났다면 오늘부터 다시 설정
    final today = dateOnly(DateTime.now());
    if (_c.endDate.isBefore(today)) {
      final length = _c.endDate.difference(_c.startDate).inDays;
      _c.startDate = today;
      _c.endDate = today.add(Duration(days: length));
    } else if (_c.startDate.isBefore(today)) {
      _c.startDate = today;
    }

    _bufferOn = _c.bufferMinutes > 0;
    if (!_durationPresets.contains(_c.minimumDuration)) {
      _durationController.text = '${_c.minimumDuration}';
    }
  }

  @override
  void dispose() {
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final today = dateOnly(DateTime.now());
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _c.startDate, end: _c.endDate),
    );
    if (range == null) return;
    setState(() {
      _c.startDate = dateOnly(range.start);
      _c.endDate = dateOnly(range.end);
    });
  }

  void _setRangeDays(int days) {
    final today = dateOnly(DateTime.now());
    setState(() {
      _c.startDate = today;
      _c.endDate = today.add(Duration(days: days - 1));
    });
  }

  void _setNextWeek() {
    final nextMonday = mondayOf(DateTime.now()).add(const Duration(days: 7));
    setState(() {
      _c.startDate = nextMonday;
      _c.endDate = nextMonday.add(const Duration(days: 6));
    });
  }

  void _submit() {
    if (_c.weekdays.isEmpty) {
      return showSnack(context, '요일을 하나 이상 선택해 주세요.');
    }
    if (_c.dayEndMinute <= _c.dayStartMinute) {
      return showSnack(context, '시간 범위의 종료 시간이 시작 시간보다 늦어야 합니다.');
    }
    if (_c.minimumDuration <= 0) {
      return showSnack(context, '최소 모임 시간을 입력해 주세요.');
    }
    if (_c.minimumDuration > _c.dayEndMinute - _c.dayStartMinute) {
      return showSnack(context, '최소 모임 시간이 설정한 시간 범위보다 깁니다.');
    }
    final matchingDays = List.generate(
      _c.endDate.difference(_c.startDate).inDays + 1,
      (i) => _c.startDate.add(Duration(days: i)),
    ).where((d) => _c.weekdays.contains(d.weekday));
    if (matchingDays.isEmpty) {
      return showSnack(context, '선택한 날짜 범위에 해당 요일이 없습니다.');
    }

    if (!_bufferOn) _c.bufferMinutes = 0;
    // 팀장만 팀 조건으로 저장 (팀원은 조회만)
    _store.saveCondition(widget.teamId, _c);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MeetingResultScreen(
          teamId: widget.teamId,
          condition: _c.copy(),
          editingMeetingId: widget.editingMeetingId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final team = _store.teamById(widget.teamId);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.editingMeetingId == null ? '모임 조건 설정' : '모임 다시 조율'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '${team?.name ?? ''} 모임 조건을 설정해 주세요',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            _store.isOwnerOf(widget.teamId)
                ? '설정한 조건 안에서 팀원들의 일정을 비교해 추천해요.\n조건은 팀원 모두에게 공유됩니다.'
                : '팀장이 저장한 조건을 불러왔어요. 바꿔서 조회해 볼 수 있지만\n조건 저장과 모임 확정은 팀장만 할 수 있어요.',
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 26),

          // 1. 날짜
          _title('1. 날짜 범위'),
          SelectBox(
            label: '기간 (${_c.endDate.difference(_c.startDate).inDays + 1}일)',
            value:
                '${formatDateShort(_c.startDate)} ~ ${formatDateShort(_c.endDate)}',
            onTap: _pickRange,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              _quickChip('오늘부터 1주', () => _setRangeDays(7)),
              _quickChip('다음 주', _setNextWeek),
              _quickChip('2주', () => _setRangeDays(14)),
              _quickChip('한 달', () => _setRangeDays(30)),
            ],
          ),
          const SizedBox(height: 26),

          // 2. 요일
          _title('2. 요일'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final weekday = i + 1;
              final selected = _c.weekdays.contains(weekday);
              return GestureDetector(
                onTap: () => setState(() {
                  selected
                      ? _c.weekdays.remove(weekday)
                      : _c.weekdays.add(weekday);
                }),
                child: Container(
                  width: 40,
                  height: 40,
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              _quickChip(
                '매일',
                () => setState(() => _c.weekdays = {1, 2, 3, 4, 5, 6, 7}),
              ),
              _quickChip(
                '평일',
                () => setState(() => _c.weekdays = {1, 2, 3, 4, 5}),
              ),
              _quickChip('주말', () => setState(() => _c.weekdays = {6, 7})),
            ],
          ),
          const SizedBox(height: 26),

          // 3. 시간 범위
          _title('3. 시간 범위'),
          Row(
            children: [
              Expanded(
                child: SelectBox(
                  label: '시작',
                  value: formatMinute(_c.dayStartMinute),
                  icon: Icons.schedule,
                  onTap: () async {
                    final m = await pickMinute(context, _c.dayStartMinute);
                    if (m != null) setState(() => _c.dayStartMinute = m);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('~'),
              ),
              Expanded(
                child: SelectBox(
                  label: '종료',
                  value: formatMinute(_c.dayEndMinute),
                  icon: Icons.schedule,
                  onTap: () async {
                    final m = await pickMinute(context, _c.dayEndMinute);
                    if (m != null) {
                      setState(() => _c.dayEndMinute = m == 0 ? 1440 : m);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final (label, s, e) in [
                ('오전 9~12시', 9, 12),
                ('오후 13~18시', 13, 18),
                ('저녁 18~22시', 18, 22),
                ('9~22시', 9, 22),
              ])
                _quickChip(
                  label,
                  () => setState(() {
                    _c.dayStartMinute = s * 60;
                    _c.dayEndMinute = e * 60;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 26),

          // 4. 최소 모임 시간
          _title('4. 최소 모임 시간'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _durationPresets.map((minute) {
              final selected =
                  _c.minimumDuration == minute &&
                  _durationController.text.isEmpty;
              return ChoiceChip(
                label: Text(formatDuration(minute)),
                selected: selected,
                selectedColor: AppColors.mainBlue.withValues(alpha: 0.15),
                checkmarkColor: AppColors.mainBlue,
                labelStyle: TextStyle(
                  color: selected ? AppColors.mainBlue : Colors.black87,
                  fontWeight: FontWeight.bold,
                ),
                onSelected: (_) => setState(() {
                  _c.minimumDuration = minute;
                  _durationController.clear();
                }),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _durationController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: const InputDecoration(
              labelText: '직접 입력',
              hintText: '예: 70',
              suffixText: '분',
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() {
              final d = int.tryParse(value);
              _c.minimumDuration = d ?? 60;
            }),
          ),
          const SizedBox(height: 26),

          // 5. 완충 시간
          _title('5. 완충 시간'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _bufferOn,
                  activeThumbColor: AppColors.mainBlue,
                  onChanged: (v) => setState(() {
                    _bufferOn = v;
                    if (v && _c.bufferMinutes == 0) _c.bufferMinutes = 30;
                  }),
                  title: const Text(
                    '일정 앞뒤 완충 시간 두기',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    '이동 시간 등을 고려해 각 일정 앞뒤로 여유를 둡니다.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                if (_bufferOn) ...[
                  Wrap(
                    spacing: 8,
                    children: _bufferPresets.map((m) {
                      final selected = _c.bufferMinutes == m;
                      return ChoiceChip(
                        label: Text('$m분'),
                        selected: selected,
                        selectedColor: AppColors.mainBlue.withValues(
                          alpha: 0.15,
                        ),
                        checkmarkColor: AppColors.mainBlue,
                        onSelected: (_) => setState(() => _c.bufferMinutes = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '예) 13:00~15:00 일정 → ${formatMinute(13 * 60 - _c.bufferMinutes)}~${formatMinute(15 * 60 + _c.bufferMinutes)}까지 일정이 있는 것으로 계산',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
      bottomNavigationBar: BottomActionButton(
        label: '추천 일정 확인하기',
        icon: Icons.auto_awesome,
        onPressed: _submit,
      ),
    );
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    ),
  );

  Widget _quickChip(String label, VoidCallback onTap) => ActionChip(
    label: Text(label, style: const TextStyle(fontSize: 12)),
    onPressed: onTap,
    visualDensity: VisualDensity.compact,
  );
}
