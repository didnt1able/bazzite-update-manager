import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../backend/commands.dart';
import '../../backend/input_validator.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class KargsPage extends StatefulWidget {
  const KargsPage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  State<KargsPage> createState() => _KargsPageState();
}

class _KargsPageState extends State<KargsPage> {
  final _appendCtrl = TextEditingController();
  String? _appendError;
  String _query = '';

  AppController get c => widget.controller;

  @override
  void dispose() {
    _appendCtrl.dispose();
    super.dispose();
  }

  bool _isCritical(String arg) {
    final key = arg.split('=').first;
    return key == 'root' ||
        key == 'rd.luks.uuid' ||
        key.startsWith('ostree') ||
        key == 'boot';
  }

  Future<void> _editArg(String oldArg) async {
    final editCtrl = TextEditingController(text: oldArg);
    final newArg = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Replace kernel argument'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: editCtrl,
            autofocus: true,
            style: AppType.mono(size: 13),
            decoration: const InputDecoration(hintText: 'new=value'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, editCtrl.text.trim()),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (newArg == null || newArg.isEmpty || newArg == oldArg) return;
    if (!mounted) return;
    try {
      InputValidator.validateKarg(newArg);
    } on ArgumentError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message?.toString() ?? 'Invalid kernel argument'),
        ),
      );
      return;
    }
    await runConfirmedOperation(
      context,
      c,
      title: 'Replace Kernel Argument',
      message: 'Replace:\n  $oldArg\nwith:\n  $newArg',
      spec: OstreeCommands.replaceKarg(oldArg, newArg),
      confirmLabel: 'Replace',
      onOpenLog: widget.onOpenLog,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.operationNotifier]),
      builder: (context, _) {
        final args = c.kargs
            .where((a) =>
                _query.isEmpty || a.toLowerCase().contains(_query.toLowerCase()))
            .toList();

        return PageScaffold(
          title: 'Kernel Args',
          subtitle:
              'View, append, replace, or delete Linux kernel boot parameters.',
          actions: [
            SoftIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh',
              onPressed: c.loadingKargs ? null : () => c.refreshKargs(),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Append argument', style: AppType.headline()),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Changes stage a new deployment and take effect after reboot. Avoid removing root= or rd.luks.uuid=.',
                      style: AppType.caption(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _appendCtrl,
                            style: AppType.mono(size: 13),
                            onChanged: (_) {
                              if (_appendError != null) {
                                setState(() => _appendError = null);
                              }
                            },
                            decoration: InputDecoration(
                              hintText:
                                  'e.g. amd_pstate=active or mitigations=off',
                              errorText: _appendError,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton.icon(
                          onPressed: c.isRunningOperation
                              ? null
                              : () {
                                  final String arg;
                                  try {
                                    arg = InputValidator.validateKarg(
                                      _appendCtrl.text,
                                    );
                                    setState(() => _appendError = null);
                                  } on ArgumentError catch (e) {
                                    setState(
                                      () => _appendError =
                                          e.message?.toString() ??
                                              'Invalid kernel argument',
                                    );
                                    return;
                                  }
                                  runConfirmedOperation(
                                    context,
                                    c,
                                    title: 'Append Kernel Argument',
                                    message: 'Append "$arg" to kernel args.',
                                    spec: OstreeCommands.appendKarg(arg),
                                    confirmLabel: 'Append',
                                    onOpenLog: widget.onOpenLog,
                                  );
                                },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Append'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          Text('Active arguments', style: AppType.headline()),
                          const SizedBox(width: AppSpacing.sm),
                          StatusPill(
                            label: '${c.kargs.length} args',
                            color: BazziteColors.purpleLight,
                            compact: true,
                          ),
                          const Spacer(),
                          SizedBox(
                            width: 220,
                            child: TextField(
                              onChanged: (v) => setState(() => _query = v),
                              decoration: const InputDecoration(
                                hintText: 'Filter…',
                                isDense: true,
                                prefixIcon:
                                    Icon(Icons.search_rounded, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (c.loadingKargs)
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (c.kargsError != null)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          c.kargsError!,
                          style: AppType.body(color: BazziteColors.red),
                        ),
                      )
                    else if (args.isEmpty)
                      const EmptyState(
                        icon: Icons.memory_outlined,
                        title: 'No matching arguments',
                        message: 'Try clearing the filter.',
                      )
                    else
                      ...args.map((arg) {
                        final critical = _isCritical(arg);
                        return Column(
                          children: [
                            const Divider(height: 1),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  if (critical) ...[
                                    const Tooltip(
                                      message: 'Critical boot parameter',
                                      child: Icon(
                                        Icons.shield_outlined,
                                        size: 16,
                                        color: BazziteColors.amber,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Tooltip(
                                      message: arg,
                                      child: Text(
                                        arg,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.mono(
                                          size: 13,
                                          color: BazziteColors.purpleLight,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  SoftIconButton(
                                    icon: Icons.copy_rounded,
                                    tooltip: 'Copy',
                                    onPressed: () {
                                      Clipboard.setData(
                                          ClipboardData(text: arg));
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('Copied'),
                                          duration: Duration(seconds: 1),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 4),
                                  SoftIconButton(
                                    icon: Icons.edit_outlined,
                                    tooltip: 'Replace',
                                    onPressed: c.isRunningOperation
                                        ? null
                                        : () => _editArg(arg),
                                  ),
                                  const SizedBox(width: 4),
                                  SoftIconButton(
                                    icon: Icons.delete_outline_rounded,
                                    tooltip: 'Delete',
                                    color: BazziteColors.red,
                                    onPressed: c.isRunningOperation
                                        ? null
                                        : () => runConfirmedOperation(
                                              context,
                                              c,
                                              title: 'Delete Kernel Argument',
                                              message: critical
                                                  ? 'WARNING: "$arg" looks like a critical boot parameter. Deleting it may prevent your system from booting. Continue anyway?'
                                                  : 'Delete "$arg" from kernel args.',
                                              spec:
                                                  OstreeCommands.deleteKarg(arg),
                                              confirmLabel: 'Delete',
                                              destructive: true,
                                              onOpenLog: widget.onOpenLog,
                                            ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
