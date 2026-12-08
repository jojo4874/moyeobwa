import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../utils/date_utils.dart';
import '../widgets/common.dart';

/// 개인 일정 추가 / 수정 화면
///
/// [scheduleId]가 있으면 수정 모드, 없으면 [initialDate]에 새 일정 추가
class ScheduleEditScreen extends StatefulWidget {
  final String? scheduleId;
  final DateTime? initialDate;

  const ScheduleEditScreen({super.key, this.scheduleId, this.initialDate});

  @override
  State<ScheduleEditScreen> createState() => _ScheduleEditScreenState();
}

class _ScheduleEditScreenState extends State<ScheduleEditScreen> {
  final AppStore _store = AppStore.instance;
  final _titleController = TextEditingController();

  late DateTime _date;
  int _start = 9 * 60;
  int _end = 10 * 60;
  bool _isPrivate = false;
  String? _groupId;

  bool get _isEdit => widget.scheduleId != null;

  @override
  void initState() {
    super.initState();
    final s = widget.scheduleId == null
        ? null
        : _store.scheduleById(widget.scheduleId!);
    if (s != null) {
      _titleController.text = s.title;
      _date = s.date;
      _start = s.startMinute;
      _end = s.endMinute;
      _isPrivate = s.isPrivate;
      _groupId = s.groupId;
    } else {
      _date = dateOnly(widget.initialDate ?? DateTime.now());
      _isPrivate = _store.me.defaultPrivate;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  Future<void> _pickStart() async {
    final m = await pickMinute(context, _start);
    if (m == null) return;
    setState(() {
      final length = _end - _start;
      _start = m;
      // 종료 시간이 시작보다 앞서면 기존 길이를 유지해 함께 이동
      if (_end <= _start) _end = (_start + length).clamp(_start + 10, 1440);
    });
  }

  Future<void> _pickEnd() async {
    final m = await pickMinute(context, _end);
    if (m == null) return;
    setState(() => _end = m == 0 ? 1440 : m); // 00:00은 자정(24:00)으로 처리
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showSnack(context, '일정 이름을 입력해 주세요.');
      return;
    }
    if (_end <= _start) {
      showSnack(context, '종료 시간은 시작 시간보다 늦어야 합니다.');
      return;
    }

    if (_isEdit) {
      _store.updateSchedule(
        widget.scheduleId!,
        title: title,
        date: _date,
        startMinute: _start,
        endMinute: _end,
        isPrivate: _isPrivate,
      );
      showSnack(context, '일정이 수정되었습니다.');
    } else {
      _store.addSchedule(
        title: title,
        date: _date,
        startMinute: _start,
        endMinute: _end,
        isPrivate: _isPrivate,
      );
      showSnack(context, '일정이 추가되었습니다.');
    }
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final groupId = _groupId;
    final groupCount = groupId == null ? 0 : _store.groupSize(groupId);

    if (groupId != null && groupCount > 1) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  '반복 일정 삭제',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.event_busy),
                title: const Text('이 일정만 삭제'),
                onTap: () => Navigator.pop(ctx, 'one'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_sweep, color: AppColors.red),
                title: Text(
                  '함께 등록된 일정 전체 삭제 ($groupCount개)',
                  style: const TextStyle(color: AppColors.red),
                ),
                onTap: () => Navigator.pop(ctx, 'all'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'all') {
        _store.deleteScheduleGroup(groupId);
      } else {
        _store.deleteSchedule(widget.scheduleId!);
      }
    } else {
      final ok = await confirmDialog(
        context,
        title: '일정 삭제',
        message: '이 일정을 삭제하시겠습니까?',
        confirmLabel: '삭제',
        destructive: true,
      );
      if (!ok || !mounted) return;
      _store.deleteSchedule(widget.scheduleId!);
    }
    if (!mounted) return;
    showSnack(context, '일정이 삭제되었습니다.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEdit ? '일정 수정' : '일정 추가'),
        actions: [
          if (_isEdit)
            IconButton(
              onPressed: _delete,
              tooltip: '삭제',
              icon: const Icon(Icons.delete_outline, color: AppColors.red),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '일정 이름',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              autofocus: !_isEdit,
              maxLength: 30,
              decoration: const InputDecoration(
                hintText: '예: 자료구조 수업',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '날짜',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            SelectBox(
              label: '날짜',
              value: formatDateLong(_date),
              onTap: _pickDate,
            ),
            const SizedBox(height: 22),
            const Text(
              '시간',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SelectBox(
                    label: '시작',
                    value: formatMinute(_start),
                    icon: Icons.schedule,
                    onTap: _pickStart,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('~'),
                ),
                Expanded(
                  child: SelectBox(
                    label: '종료',
                    value: formatMinute(_end),
                    icon: Icons.schedule,
                    onTap: _pickEnd,
                  ),
                ),
              ],
            ),
            if (_end > _start)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '총 ${formatDuration(_end - _start)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            const SizedBox(height: 22),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isPrivate,
                activeThumbColor: AppColors.mainBlue,
                onChanged: (v) => setState(() => _isPrivate = v),
                secondary: Icon(
                  _isPrivate ? Icons.lock_outline : Icons.lock_open,
                  color: AppColors.mainBlue,
                ),
                title: const Text(
                  '비공개 일정',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  _isPrivate
                      ? '팀원에게 "비공개 일정"으로만 표시됩니다.'
                      : '팀원이 일정 이름을 볼 수 있습니다.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            if (_store.me.hideAllDetails)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '※ 마이페이지에서 "모든 일정 상세 비공개"가 켜져 있어 모든 일정이 비공개로 표시됩니다.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              '비공개여도 일정이 있는 시간은 모임 추천에 반영됩니다.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionButton(
        label: _isEdit ? '수정 완료' : '저장',
        onPressed: _save,
      ),
    );
  }
}
