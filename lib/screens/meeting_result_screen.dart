import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/meeting_condition.dart';
import '../services/recommendation_engine.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';
import 'meeting_confirm_screen.dart';

/// 추천 결과 화면 (1순위 / 2순위 / 3순위)
class MeetingResultScreen extends StatefulWidget {
  final String teamId;
  final MeetingCondition condition;
  final String? editingMeetingId;

  const MeetingResultScreen({
    super.key,
    required this.teamId,
    required this.condition,
    this.editingMeetingId,
  });

  @override
  State<MeetingResultScreen> createState() => _MeetingResultScreenState();
}

class _MeetingResultScreenState extends State<MeetingResultScreen> {
  static const int _initialVisible = 5;

  final AppStore _store = AppStore.instance;
  final Set<int> _expanded = {};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final team = _store.teamById(widget.teamId);
        if (team == null) return Scaffold(appBar: AppBar());

        final result = _store.recommend(
          team,
          widget.condition,
          excludeMeetingId: widget.editingMeetingId,
        );
        final n = team.memberCount;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('추천 일정')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                '모임 추천 결과',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                '팀원 $n명의 일정을 비교했어요. 원하는 시간을 눌러 확정하세요.',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 16),
              _buildConditionSummary(),
              const SizedBox(height: 24),
              if (result.isEmpty)
                const EmptyView(
                  icon: Icons.search_off,
                  title: '조건에 맞는 시간이 없어요.',
                  message: '날짜 범위를 넓히거나 최소 모임 시간을 줄여 보세요.',
                )
              else ...[
                _buildSection(
                  priority: 1,
                  title: '1순위 · 모든 팀원 가능',
                  description: '팀원 $n명 모두 일정이 비어 있는 시간',
                  slots: result.first,
                ),
                const SizedBox(height: 26),
                _buildSection(
                  priority: 2,
                  title: '2순위 · 1명만 불가',
                  description: '팀원 중 1명만 참석하지 못하는 시간',
                  slots: result.second,
                ),
                const SizedBox(height: 26),
                _buildSection(
                  priority: 3,
                  title: '3순위 · 그 외 추천',
                  description:
                      '참석 가능 인원이 많은 순서로 최대 ${RecommendationEngine.thirdPriorityLimit}개',
                  slots: result.third,
                ),
              ],
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildConditionSummary() {
    final c = widget.condition;
    final weekdays = c.weekdays.length == 7
        ? '매일'
        : (c.weekdays.toList()..sort()).map(weekdayLabel).join('·');

    Widget item(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.mainBlue),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );

    return AppCard(
      color: AppColors.lightBlue,
      borderColor: AppColors.lightBlue,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        children: [
          item(
            Icons.date_range,
            '${formatDateShort(c.startDate)} ~ ${formatDateShort(c.endDate)} ($weekdays)',
          ),
          item(
            Icons.schedule,
            '${formatTimeRange(c.dayStartMinute, c.dayEndMinute)} 사이',
          ),
          item(
            Icons.timer_outlined,
            '최소 ${formatDuration(c.minimumDuration)}${c.bufferMinutes > 0 ? ' · 완충 ${c.bufferMinutes}분' : ''}',
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required int priority,
    required String title,
    required String description,
    required List<MeetingSlot> slots,
  }) {
    final color = AppColors.priority(priority);
    final expanded = _expanded.contains(priority);
    final visible = expanded ? slots : slots.take(_initialVisible).toList();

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
          const AppCard(
            child: Text(
              '추천 가능한 시간이 없습니다.',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ...visible.map((slot) => _buildSlotCard(slot, color)),
        if (slots.length > _initialVisible)
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() {
                expanded ? _expanded.remove(priority) : _expanded.add(priority);
              }),
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(
                expanded ? '접기' : '${slots.length - _initialVisible}개 더 보기',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSlotCard(MeetingSlot slot, Color color) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      borderColor: color.withValues(alpha: 0.3),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MeetingConfirmScreen(
            teamId: widget.teamId,
            slot: slot,
            minimumDuration: widget.condition.minimumDuration,
            editingMeetingId: widget.editingMeetingId,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDateShort(slot.date),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  formatTimeRange(slot.startMinute, slot.endMinute),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Pill(
                      '${slot.availableCount}/${slot.totalMembers}명 가능',
                      color: color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '최대 ${formatDuration(slot.duration)}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                if (slot.unavailableIds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.person_off_outlined,
                        size: 15,
                        color: AppColors.red,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '참석 불가: ${slot.unavailableIds.map(_store.userName).join(', ')}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.grey),
        ],
      ),
    );
  }
}
