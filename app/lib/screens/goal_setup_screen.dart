import 'package:material_ui/material_ui.dart';

import '../domain/goal.dart';

class GoalSetupScreen extends StatefulWidget {
  const GoalSetupScreen({
    super.key,
    this.initialGoal,
    required this.onSave,
    this.onCancel,
  });

  final Goal? initialGoal;
  final Future<void> Function(Goal) onSave;
  final VoidCallback? onCancel;

  @override
  State<GoalSetupScreen> createState() => _GoalSetupScreenState();
}

class _GoalSetupScreenState extends State<GoalSetupScreen> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: '${widget.initialGoal?.minutes ?? 10}',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final goal = Goal.parse(_controller.text);
    if (goal == null) {
      setState(() => _error = 'Vui lòng nhập số phút từ 1 đến 180.');
      return;
    }
    final minutes = (goal.minutes + delta).clamp(1, 180);
    setState(() {
      _controller.text = '$minutes';
      _error = null;
    });
  }

  Future<void> _save() async {
    final goal = Goal.parse(_controller.text);
    if (goal == null) {
      setState(() => _error = 'Vui lòng nhập số phút từ 1 đến 180.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(goal);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể lưu mục tiêu. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thiết lập mục tiêu')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Mỗi ngày bạn muốn dành bao nhiêu phút?',
                style: TextStyle(fontSize: 26),
              ),
              const SizedBox(height: 24),
              const Text('Số phút mỗi ngày'),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton(
                    onPressed: _saving ? null : () => _step(-1),
                    child: const Text('−', semanticsLabel: 'Giảm một phút'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _controller,
                          keyboardType: TextInputType.number,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            isDense: false,
                          ),
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(_error!),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _saving ? null : () => _step(1),
                    child: const Text('+', semanticsLabel: 'Tăng một phút'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Tiếp tục'),
                ),
              ),
              if (widget.onCancel != null)
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: _saving ? null : widget.onCancel,
                    child: const Text('Hủy'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
