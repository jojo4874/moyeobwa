import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_store.dart';
import '../models/team.dart';
import '../widgets/common.dart';
import 'team_detail_screen.dart';

/// 홈/팀 화면에서 함께 쓰는 팀 생성·참여 흐름

Future<void> createTeamFlow(BuildContext context) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _TeamNameDialog(title: '팀 만들기', confirmLabel: '생성'),
  );
  if (name == null || !context.mounted) return;

  final Team team;
  try {
    team = await _withProgress(context, AppStore.instance.createTeam(name));
  } catch (e) {
    if (context.mounted) showSnack(context, '팀을 만들지 못했습니다. 다시 시도해 주세요.');
    return;
  }
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => _InviteCodeDialog(team: team),
  );
  if (!context.mounted) return;
  openTeamDetail(context, team.id);
}

Future<void> joinTeamFlow(BuildContext context) async {
  // 참여에 성공하면 (teamId, teamName)을 돌려받음
  final joined = await showDialog<(String, String?)>(
    context: context,
    builder: (_) => const _JoinDialog(),
  );
  if (joined == null || !context.mounted) return;

  final (teamId, teamName) = joined;
  showSnack(context, '${teamName ?? '팀'}에 참여했습니다.');
  openTeamDetail(context, teamId);
}

/// 서버 작업 동안 진행 표시
Future<T> _withProgress<T>(BuildContext context, Future<T> future) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    return await future;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

Future<String?> renameTeamDialog(BuildContext context, String current) {
  return showDialog<String>(
    context: context,
    builder: (_) =>
        _TeamNameDialog(title: '팀 이름 변경', confirmLabel: '변경', initial: current),
  );
}

void openTeamDetail(BuildContext context, String teamId) {
  Navigator.push(
    context,
    MaterialPageRoute(
      settings: const RouteSettings(name: TeamDetailScreen.routeName),
      builder: (_) => TeamDetailScreen(teamId: teamId),
    ),
  );
}

void copyInviteCode(BuildContext context, Team team) {
  Clipboard.setData(
    ClipboardData(
      text: '[모여봐] "${team.name}" 팀에 초대합니다!\n참여 코드: ${team.inviteCode}',
    ),
  );
  showSnack(context, '초대 메시지가 복사되었습니다. 팀원에게 공유해 주세요.');
}

class _TeamNameDialog extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String initial;

  const _TeamNameDialog({
    required this.title,
    required this.confirmLabel,
    this.initial = '',
  });

  @override
  State<_TeamNameDialog> createState() => _TeamNameDialogState();
}

class _TeamNameDialogState extends State<_TeamNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 20,
        decoration: const InputDecoration(
          hintText: '팀 이름을 입력하세요.',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        ElevatedButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

class _JoinDialog extends StatefulWidget {
  const _JoinDialog();

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  String? _serverError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    if (value == null || value.length != 6) return '6자리 코드를 입력해 주세요.';
    return _serverError;
  }

  Future<void> _submit() async {
    if (_loading) return;
    _serverError = null;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      final (result, teamId, teamName) = await AppStore.instance.joinTeam(
        _controller.text,
      );
      if (!mounted) return;
      switch (result) {
        case JoinTeamResult.joined:
          Navigator.pop(context, (teamId!, teamName));
          return;
        case JoinTeamResult.notFound:
          _serverError = '존재하지 않는 참여 코드입니다.';
        case JoinTeamResult.alreadyJoined:
          _serverError = '이미 참여 중인 팀입니다. (${teamName ?? ''})';
      }
    } catch (e) {
      _serverError = '참여하지 못했습니다. 네트워크를 확인해 주세요.';
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _formKey.currentState!.validate();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('팀 참여하기'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '팀장에게 받은 6자리 참여 코드를 입력하세요.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              validator: _validate,
              onFieldSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontSize: 20,
                letterSpacing: 6,
                fontWeight: FontWeight.bold,
              ),
              decoration: const InputDecoration(
                hintText: '000000',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        ElevatedButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('참여하기'),
        ),
      ],
    );
  }
}

class _InviteCodeDialog extends StatelessWidget {
  final Team team;

  const _InviteCodeDialog({required this.team});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('팀이 생성되었어요!'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '아래 참여 코드를 팀원에게 공유해\n${team.name}에 초대하세요.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              team.inviteCode,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
                color: AppColors.mainBlue,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () => copyInviteCode(context, team),
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('코드 복사'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('확인'),
        ),
      ],
    );
  }
}
