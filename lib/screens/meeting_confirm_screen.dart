import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../services/recommendation_engine.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'team_detail_screen.dart';

/// 추천된 시간대 안에서 실제 모임 시작 시간과 길이를 정해 확정하는 화면
class MeetingConfirmScreen extends StatefulWidget {
  final String teamId;
  final MeetingSlot slot;
  final int minimumDuration;
  final String? editingMeetingId;

  const MeetingConfirmScreen({
    super.key,
    required this.teamId,
    required this.slot,
    required this.minimumDuration,
    this.editingMeetingId,
  });

  @override
  State<MeetingConfirmScreen> createState() => _MeetingConfirmScreenState();
}

class _MeetingConfirmScreenState extends State<MeetingConfirmScreen> {
  static const int _step = 10; // 10분 단위 조정

  final AppStore _store = AppStore.instance;
  final _titleController = TextEditingController();

  int _durationSteps = 0; // 최소 시간에서 추가로 늘린 단계 수
  int _offsetSteps = 0; // 추천 시작 시간에서 미룬 단계 수

  MeetingSlot get slot => widget.slot;

  int get _minDuration =>
      widget.minimumDuration.clamp(1, slot.duration).toInt();
  int get _maxDurationSteps => (slot.duration - _minDuration) ~/ _step;
  int get _duration => _minDuration + _durationSteps * _step;
  int get _maxOffsetSteps => (slot.duration - _duration) ~/ _step;
  int get _start => slot.startMinute + _offsetSteps * _step;
  int get _end => _start + _duration;

  @override
  void initState() {
    super.initState();
    final existing = widget.editingMeetingId == null
        ? null
        : _store.meetingById(widget.editingMeetingId!);
    final teamName = _store.teamById(widget.teamId)?.name ?? '팀';
    _titleController.text = existing?.title ?? '$teamName 회의';
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!_store.isOwnerOf(widget.teamId)) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showSnack(context, '모임 이름을 입력해 주세요.');
      return;
    }

    _store.confirmMeeting(
      teamId: widget.teamId,
      title: title,
      date: slot.date,
      startMinute: _start,
      endMinute: _end,
      attendeeIds: slot.availableIds,
      absenteeIds: slot.unavailableIds,
      priority: slot.priority,
      replaceMeetingId: widget.editingMeetingId,
    );

    Navigator.popUntil(
      context,
      (route) =>
          route.settings.name == TeamDetailScreen.routeName || route.isFirst,
    );
    showSnack(
      context,
      widget.editingMeetingId == null ? '모임 일정이 확정되었습니다.' : '모임 일정이 변경되었습니다.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.priority(slot.priority);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('모임 일정 확정')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Pill('${slot.priority}순위 추천', color: color),
                const SizedBox(height: 12),
                Text(
                  formatDateLong(slot.date),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatTimeRange(_start, _end),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatDuration(_duration)} · 추천 시간대 ${formatTimeRange(slot.startMinute, slot.endMinute)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _titleController,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: '모임 이름',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(),
            ),
          ),
          if (_maxDurationSteps > 0) ...[
            const SizedBox(height: 8),
            _sliderLabel('모임 길이', formatDuration(_duration)),
            Slider(
              value: _durationSteps.toDouble(),
              max: _maxDurationSteps.toDouble(),
              divisions: _maxDurationSteps,
              label: formatDuration(_duration),
              onChanged: (v) => setState(() {
                _durationSteps = v.round();
                if (_offsetSteps > _maxOffsetSteps) {
                  _offsetSteps = _maxOffsetSteps;
                }
              }),
            ),
          ],
          if (_maxOffsetSteps > 0) ...[
            _sliderLabel('시작 시간', formatMinute(_start)),
            Slider(
              value: _offsetSteps.toDouble(),
              max: _maxOffsetSteps.toDouble(),
              divisions: _maxOffsetSteps,
              label: formatMinute(_start),
              onChanged: (v) => setState(() => _offsetSteps = v.round()),
            ),
          ],
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '참석 가능 (${slot.availableIds.length}명)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: slot.availableIds
                      .map(
                        (id) => Chip(
                          avatar: const Icon(
                            Icons.check,
                            size: 16,
                            color: AppColors.green,
                          ),
                          label: Text(_store.userName(id)),
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                      .toList(),
                ),
                if (slot.unavailableIds.isNotEmpty) ...[
                  const Divider(height: 26),
                  Text(
                    '참석 불가 (${slot.unavailableIds.length}명)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.red,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: slot.unavailableIds
                        .map(
                          (id) => Chip(
                            avatar: const Icon(
                              Icons.close,
                              size: 16,
                              color: AppColors.red,
                            ),
                            label: Text(_store.userName(id)),
                            visualDensity: VisualDensity.compact,
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _store.isOwnerOf(widget.teamId)
          ? BottomActionButton(
              label: widget.editingMeetingId == null ? '일정 확정하기' : '변경 내용 확정하기',
              icon: Icons.check,
              onPressed: _confirm,
            )
          : const BottomActionButton(
              label: '팀장만 확정할 수 있어요',
              icon: Icons.lock_outline,
              onPressed: null,
            ),
    );
  }

  Widget _sliderLabel(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.mainBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}
