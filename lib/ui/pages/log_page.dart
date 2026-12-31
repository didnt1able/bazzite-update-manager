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
  bool _stickToBottom = true;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    c.logNotifier.addListener(_onLogsChanged);
  }

  @override
  void dispose() {
    c.logNotifier.removeListener(_onLogsChanged);
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    _stickToBottom = (pos.maxScrollExtent - pos.pixels) < 48;
  }

  void _onLogsChanged() {
    if (!_stickToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients && _stickToBottom) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Color _streamColor(LogStream s) {
    return switch (s) {
      LogStream.command => BazziteColors.purpleLight,
      LogStream.stdout => BazziteColors.textPrimary,
      LogStream.stderr => BazziteColors.amber,
      LogStream.info => BazziteColors.cyan,
      LogStream.success => BazziteColors.green,
      LogStream.error => BazziteColors.red,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        c.logNotifier,
        c.operationNotifier,
      ]),
      builder: (context, _) {
        final entries = c.logNotifier.entries;
        final op = c.operationNotifier.value;

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.xl,
            AppSpacing.page,
            AppSpacing.xl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpacing.maxContent),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: 'Log',
                    subtitle:
                        'Live output from rpm-ostree, D-Bus transactions, uupd, and systemctl.',
                    actions: [
                      if (op.isRunning)
                        OutlinedButton.icon(
                          onPressed: op.cancelling ? null : c.cancelOperation,
                          icon: const Icon(Icons.close_rounded, size: 16),
                          label: Text(
                            op.cancelling ? 'Cancelling…' : 'Cancel',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: BazziteColors.red,
                            side: BorderSide(
                              color: BazziteColors.red.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: entries.isEmpty
                            ? null
                            : () {
                                final text = entries
                                    .map((e) =>
                                        '[${formatUtcTimestamp(e.timestamp)}] ${e.text}')
                                    .join('\n');
                                Clipboard.setData(ClipboardData(text: text));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Copied log to clipboard'),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy'),
                      ),
                      OutlinedButton.icon(
                        onPressed: entries.isEmpty ? null : c.clearLogs,
                        icon:
                            const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const Text('Clear'),
                      ),
                    ],
                  ),
                  if (op.isRunning) ...[
                    ValueListenableBuilder<OperationProgress?>(
                      valueListenable: c.progressNotifier,
                      builder: (context, prog, _) => AppCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: BazziteColors.purpleLight,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  prog?.label ?? op.label ?? 'Running…',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodyStrong().copyWith(fontSize: 13),
                                ),
                              ),
                              if (prog?.percent != null)
                                Text(
                                  '${prog!.percent!.round()}%',
                                  style: AppType.mono(
                                    size: 12,
                                    color: BazziteColors.purpleLight,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: LinearProgressIndicator(
                              value: prog?.percent != null
                                  ? (prog!.percent! / 100.0).clamp(0.0, 1.0)
                                  : null,
                              minHeight: 5,
                              backgroundColor: BazziteColors.border,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                BazziteColors.purpleLight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A090F),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(color: BazziteColors.border),
                      ),
                      child: entries.isEmpty
                          ? const Center(
                              child: EmptyState(
                                icon: Icons.terminal_rounded,
                                title: 'No output yet',
                                message:
                                    'Run a check, update, pin, rebase, or uupd action to follow it here.',
                              ),
                            )
                          : SelectionArea(
                              child: RepaintBoundary(
                                child: Scrollbar(
                                  controller: _scroll,
                                  thumbVisibility: true,
                                  child: ListView.builder(
                                    controller: _scroll,
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                itemCount: entries.length,
                                itemBuilder: (context, i) {
                                  final e = entries[i];
                                  return Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text:
                                                '${e.timestamp.toLocal().hour.toString().padLeft(2, '0')}:'
                                                '${e.timestamp.toLocal().minute.toString().padLeft(2, '0')}:'
                                                '${e.timestamp.toLocal().second.toString().padLeft(2, '0')}  ',
                                            style: AppType.mono(
                                              size: 12,
                                              color: BazziteColors.textMuted,
                                            ),
                                          ),
                                          TextSpan(
                                            text: e.text,
                                            style: AppType.mono(
                                              size: 12.5,
                                              color: _streamColor(e.stream),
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
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
