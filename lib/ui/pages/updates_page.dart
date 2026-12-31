import 'package:material_ui/material_ui.dart';

import '../../backend/commands.dart';
import '../../models/ostree_models.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  String _filter = 'all';
  String _query = '';
  String? _fromCommit;
  String? _toCommit;
  final _diffScrollCtrl = ScrollController();

  AppController get c => widget.controller;

  @override
  void dispose() {
    _diffScrollCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      c.ensureDiffLoaded();
    });
  }

  List<PackageDiffEntry> get _filtered {
    var list = c.diffEntries;
    if (_filter != 'all') {
      list = list
          .where((e) => switch (_filter) {
                'upgraded' => e.changeType == PackageChangeType.upgraded,
                'added' => e.changeType == PackageChangeType.added,
                'removed' => e.changeType == PackageChangeType.removed,
                'downgraded' => e.changeType == PackageChangeType.downgraded,
                _ => true,
              })
          .toList();
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list.where((e) => e.name.toLowerCase().contains(q)).toList();
    }
    return list;
  }

  int _count(PackageChangeType t) =>
      c.diffEntries.where((e) => e.changeType == t).length;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.operationNotifier]),
      builder: (context, _) {
        final filteredDiff = _filtered;
        final staged = c.status?.stagedDeployment;
        final hasOutput = c.checkUpdateOutput != null;
        final lastChecked = c.lastCheckedAt;

        return PageScaffold(
          title: 'Updates',
          subtitle:
              'Check for updates, roll back, free space, and review package changes.',
          actions: [
            SoftIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh diff',
              onPressed: c.loadingDiff
                  ? null
                  : () => c.refreshDiff(
                        fromCommit: _fromCommit,
                        toCommit: _toCommit,
                      ),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Primary update flow
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: BazziteColors.purpleSoft,
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                          ),
                          child: const Icon(
                            Icons.system_update_alt_rounded,
                            color: BazziteColors.purpleLight,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('System updates', style: AppType.headline()),
                              const SizedBox(height: 2),
                              Text(
                                lastChecked == null
                                    ? 'Not checked yet this session'
                                    : 'Last checked ${relativeTime(lastChecked)}',
                                style: AppType.caption(),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: c.isRunningOperation
                              ? null
                              : () => c.checkForUpdates(preview: true),
                          child: const Text('Check for updates'),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton.icon(
                          onPressed: c.isRunningOperation
                              ? null
                              : () => runConfirmedOperation(
                                    context,
                                    c,
                                    title: 'Update System',
                                    message:
                                        'Download and stage the latest image for your current channel. Continue using the system until you reboot.',
                                    spec: OstreeCommands.upgrade,
                                    confirmLabel: 'Update Now',
                                    onOpenLog: widget.onOpenLog,
                                  ),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Update now'),
                        ),
                      ],
                    ),
                    if (hasOutput) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 180),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: BazziteColors.bg,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: BazziteColors.border),
                        ),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            c.checkUpdateOutput!,
                            style: AppType.mono(
                              size: 12,
                              color: BazziteColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              // Cached update banner (from rpm-ostreed)
              if (c.status?.hasCachedUpdate == true) ...[
                AppCard(
                  borderColor: BazziteColors.cyan.withValues(alpha: 0.4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.new_releases_outlined,
                        color: BazziteColors.cyan,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cached update available: ${c.status?.cachedUpdateVersion ?? 'new build'}',
                              style: AppType.bodyStrong(),
                            ),
                            if (c.status?.cachedUpdateTimestamp != null)
                              Text(
                                'Built ${formatUtcTimestamp(c.status!.cachedUpdateTimestamp!)}',
                                style: AppType.caption(),
                              ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: c.isRunningOperation
                            ? null
                            : () => runConfirmedOperation(
                                  context,
                                  c,
                                  title: 'Upgrade Bazzite',
                                  message:
                                      'Download and stage the latest OS image. Your current deployment remains intact until you reboot.',
                                  spec: OstreeCommands.upgrade,
                                  confirmLabel: 'Upgrade',
                                  onOpenLog: widget.onOpenLog,
                                ),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Stage update'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              // Universal Update (uupd) card
              if (c.uupdStatus.available) ...[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: BazziteColors.cyanSoft,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md),
                            ),
                            child: const Icon(
                              Icons.all_inclusive_rounded,
                              color: BazziteColors.cyan,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Universal Update (uupd)',
                                      style: AppType.headline(),
                                    ),
                                    if (c.uupdStatus.canRunPasswordless) ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      const StatusPill(
                                        label: 'Passwordless',
                                        color: BazziteColors.green,
                                        compact: true,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Updates the OS image, Flatpaks, Distrobox containers, and Homebrew in one pass.',
                                  style: AppType.caption(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          FilledButton.tonalIcon(
                            onPressed: c.isRunningOperation
                                ? null
                                : () async {
                                    final ok = await c.runUupd();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ok
                                              ? 'Universal update (uupd) finished.'
                                              : (c.lastOperationError ??
                                                  'Universal update failed.'),
                                        ),
                                        action: SnackBarAction(
                                          label: 'View log',
                                          onPressed: widget.onOpenLog,
                                        ),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.bolt_rounded, size: 18),
                            label: const Text('Update everything'),
                          ),
                        ],
                      ),
                      if (c.uupdStatus.lastRunSummary != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: BazziteColors.bg,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: BazziteColors.border),
                          ),
                          child: Text(
                            'Last uupd run: ${c.uupdStatus.lastRunSummary}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.mono(
                              size: 11.5,
                              color: BazziteColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              // Secondary actions (equal-height cards)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Rollback & staged', style: AppType.headline()),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Undo a bad update or cancel a staged deployment.',
                            style: AppType.caption(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              OutlinedButton.icon(
                                onPressed: c.isRunningOperation
                                    ? null
                                    : () => runConfirmedOperation(
                                          context,
                                          c,
                                          title: 'Rollback',
                                          message:
                                              'Switch the default boot deployment back to the previous rollback deployment. Reboot to apply.',
                                          spec: OstreeCommands.rollback,
                                          confirmLabel: 'Rollback',
                                          destructive: true,
                                          onOpenLog: widget.onOpenLog,
                                        ),
                                icon: const Icon(Icons.undo_rounded, size: 16),
                                label: const Text('Rollback'),
                              ),
                              OutlinedButton.icon(
                                onPressed: c.isRunningOperation || staged == null
                                    ? null
                                    : () => runConfirmedOperation(
                                          context,
                                          c,
                                          title: 'Cancel Staged Update',
                                          message:
                                              'Remove the pending staged deployment so the next boot stays on the current system.',
                                          spec: OstreeCommands.cleanupPending,
                                          confirmLabel: 'Cancel Staged',
                                          destructive: true,
                                          onOpenLog: widget.onOpenLog,
                                        ),
                                icon: const Icon(Icons.cancel_outlined,
                                    size: 16),
                                label: const Text('Cancel staged'),
                              ),
                              Tooltip(
                                message: 'rpm-ostree upgrade --check',
                                child: OutlinedButton(
                                  onPressed: c.isRunningOperation
                                      ? null
                                      : () => c.checkForUpdates(preview: false),
                                  child: const Text('Quick check'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Free up space', style: AppType.headline()),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Remove old rollbacks and cached metadata.',
                            style: AppType.caption(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              Tooltip(
                                message: 'rpm-ostree cleanup -r',
                                child: OutlinedButton(
                                  onPressed: c.isRunningOperation
                                      ? null
                                      : () => runConfirmedOperation(
                                            context,
                                            c,
                                            title: 'Remove Rollback Deployments',
                                            message:
                                                'Delete unused rollback deployments to free disk space. Pinned deployments are kept.',
                                            spec: OstreeCommands.cleanupRollback,
                                            confirmLabel: 'Clean Rollbacks',
                                            destructive: true,
                                            onOpenLog: widget.onOpenLog,
                                          ),
                                  child: const Text('Old rollbacks'),
                                ),
                              ),
                              Tooltip(
                                message: 'rpm-ostree cleanup -m',
                                child: OutlinedButton(
                                  onPressed: c.isRunningOperation
                                      ? null
                                      : () => runConfirmedOperation(
                                            context,
                                            c,
                                            title: 'Clean Metadata Cache',
                                            message:
                                                'Clear cached rpm-ostree metadata. Safe; it will be re-downloaded when needed.',
                                            spec:
                                                OstreeCommands.cleanupMetadata,
                                            confirmLabel: 'Clean Metadata',
                                            onOpenLog: widget.onOpenLog,
                                          ),
                                  child: const Text('Metadata cache'),
                                ),
                              ),
                              Tooltip(
                                message: 'rpm-ostree cleanup -b',
                                child: OutlinedButton(
                                  onPressed: c.isRunningOperation
                                      ? null
                                      : () => runConfirmedOperation(
                                            context,
                                            c,
                                            title: 'Clean Temporary Base Files',
                                            message:
                                                'Remove temporary base compose files left from previous operations.',
                                            spec: OstreeCommands.cleanupBase,
                                            confirmLabel: 'Clean Temp',
                                            onOpenLog: widget.onOpenLog,
                                          ),
                                  child: const Text('Temp files'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionLabel('Package diff'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _DiffSelect(
                            label: 'From',
                            value: _fromCommit,
                            deployments: c.status?.deployments ?? const [],
                            onChanged: (v) {
                              setState(() => _fromCommit = v);
                              c.refreshDiff(
                                fromCommit: v,
                                toCommit: _toCommit,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _DiffSelect(
                            label: 'To',
                            value: _toCommit,
                            deployments: c.status?.deployments ?? const [],
                            onChanged: (v) {
                              setState(() => _toCommit = v);
                              c.refreshDiff(
                                fromCommit: _fromCommit,
                                toCommit: v,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            onChanged: (v) => setState(() => _query = v),
                            decoration: const InputDecoration(
                              hintText: 'Search packages…',
                              prefixIcon: Icon(Icons.search_rounded, size: 18),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        SegmentedFilter(
                          selected: _filter,
                          onChanged: (v) => setState(() => _filter = v),
                          items: [
                            (id: 'all', label: 'All (${c.diffEntries.length})'),
                            (
                              id: 'upgraded',
                              label: 'Upgraded (${_count(PackageChangeType.upgraded)})'
                            ),
                            (
                              id: 'added',
                              label: 'Added (${_count(PackageChangeType.added)})'
                            ),
                            (
                              id: 'removed',
                              label: 'Removed (${_count(PackageChangeType.removed)})'
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (c.loadingDiff)
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (c.diffError != null)
                      Text(c.diffError!,
                          style: AppType.body(color: BazziteColors.red))
                    else if (filteredDiff.isEmpty)
                      const EmptyState(
                        icon: Icons.compare_arrows_rounded,
                        title: 'No package changes',
                        message:
                            'Nothing matches this filter, or the two deployments are identical.',
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 420),
                        child: RepaintBoundary(
                          child: Scrollbar(
                            controller: _diffScrollCtrl,
                            thumbVisibility: true,
                            child: ListView.separated(
                              controller: _diffScrollCtrl,
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(right: AppSpacing.sm),
                          itemCount: filteredDiff.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final e = filteredDiff[i];
                            return _DiffRow(entry: e);
                          },
                            ),
                          ),
                        ),
                      ),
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

class _DiffSelect extends StatelessWidget {
  const _DiffSelect({
    required this.label,
    required this.value,
    required this.deployments,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<OstreeDeployment> deployments;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.caption()),
        const SizedBox(height: 4),
        DropdownButtonFormField<String?>(
          // ignore: deprecated_member_use
          value: value,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Default (Booted / Staged)'),
            ),
            ...deployments.map(
              (d) => DropdownMenuItem<String?>(
                value: d.checksum,
                child: Text(
                  '#${d.index} ${d.version}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _DiffRow extends StatelessWidget {
  const _DiffRow({required this.entry});

  final PackageDiffEntry entry;

  Color get _color => switch (entry.changeType) {
        PackageChangeType.upgraded => BazziteColors.cyan,
        PackageChangeType.added => BazziteColors.green,
        PackageChangeType.removed => BazziteColors.red,
        PackageChangeType.downgraded => BazziteColors.amber,
      };

  String get _abbr => switch (entry.changeType) {
        PackageChangeType.upgraded => 'UPG',
        PackageChangeType.added => 'ADD',
        PackageChangeType.removed => 'REM',
        PackageChangeType.downgraded => 'DWN',
      };

  @override
  Widget build(BuildContext context) {
    final versionText = switch (entry.changeType) {
      PackageChangeType.upgraded || PackageChangeType.downgraded =>
        '${entry.oldVersion ?? '?'} → ${entry.newVersion ?? '?'}',
      PackageChangeType.added => entry.newVersion ?? '',
      PackageChangeType.removed => entry.oldVersion ?? '',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              _abbr,
              textAlign: TextAlign.center,
              style: AppType.label(color: _color).copyWith(fontSize: 10.5),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(entry.name, style: AppType.bodyStrong()),
          ),
          Flexible(
            child: Text(
              versionText,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: AppType.mono(size: 11.5, color: BazziteColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
