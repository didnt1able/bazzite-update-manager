import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../models/ostree_models.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class LogPage extends StatefulWidget {
  const LogPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  final _scroll = ScrollController();
  bool _autoScroll = true;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onLog);
  }

  @override
  void dispose() {
    c.removeListener(_onLog);
    _scroll.dispose();
    super.dispose();
  }

  void _onLog() {
    if (!_autoScroll || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Color _colorFor(LogStream stream) => switch (stream) {
        LogStream.command => BazziteColors.purpleLight,
        LogStream.stdout => BazziteColors.textSecondary,
        LogStream.stderr => BazziteColors.amber,
        LogStream.info => BazziteColors.cyan,
        LogStream.success => BazziteColors.green,
        LogStream.error => BazziteColors.red,
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final logs = c.logs;
        return PageScaffold(
          title: 'Log',
          subtitle:
              'Live stdout/stderr from rpm-ostree, ostree, and systemctl.',
          actions: [
            FilterChip(
              selected: _autoScroll,
              label: const Text('Auto-scroll'),
              onSelected: (v) => setState(() => _autoScroll = v),
            ),
            SoftIconButton(
              icon: Icons.copy_all_rounded,
              tooltip: 'Copy all',
              onPressed: logs.isEmpty
                  ? null
                  : () {
                      final text = logs
                          .map((e) =>
                              '[${e.timestamp.toIso8601String()}] ${e.text}')
                          .join('\n');
                      Clipboard.setData(ClipboardData(text: text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Log copied')),
                      );
                    },
            ),
            SoftIconButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Clear',
              onPressed: logs.isEmpty ? null : () => c.clearLogs(),
            ),
          ],
          child: AppCard(
            padding: EdgeInsets.zero,
            color: BazziteColors.bg,
            child: SizedBox(
              height: 560,
              child: logs.isEmpty
                  ? const EmptyState(
                      icon: Icons.terminal_rounded,
                      title: 'No operations yet',
                      message:
                          'Output from upgrades, rebases, pin/unpin, kargs, and cleanups will stream here.',
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      itemCount: logs.length,
                      itemBuilder: (context, i) {
                        final e = logs[i];
                        final ts =
                            '${e.timestamp.hour.toString().padLeft(2, '0')}:'
                            '${e.timestamp.minute.toString().padLeft(2, '0')}:'
                            '${e.timestamp.second.toString().padLeft(2, '0')}';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: SelectableText.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$ts  ',
                                  style: AppType.mono(
                                    size: 11.5,
                                    color: BazziteColors.textMuted,
                                  ),
                                ),
                                TextSpan(
                                  text: e.text,
                                  style: AppType.mono(
                                    size: 12.5,
                                    color: _colorFor(e.stream),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        );
      },
    );
  }
}
