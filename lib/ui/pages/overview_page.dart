import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../backend/commands.dart';
import '../../models/ostree_models.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.operationNotifier]),
      builder: (context, _) {
        final status = controller.status;
        final booted = status?.bootedDeployment;
        final staged = status?.stagedDeployment;
        final deps = status?.deployments ?? const <OstreeDeployment>[];

        if (controller.loadingStatus && status == null) {
          return const _OverviewSkeleton();
        }

        final needsReboot = staged != null || controller.pendingRebootPrompt;
        final hasCached = status?.hasCachedUpdate ?? false;
        final cachedVer = status?.cachedUpdateVersion;
        final cachedTs = status?.cachedUpdateTimestamp;
        final checked = controller.lastCheckedAt != null;
        final checkFound = controller.lastCheckFoundUpdate == true;

        final String heroStatus;
        final Color heroColor;
        if (needsReboot) {
          heroStatus = 'Update ready — restart to apply';
          heroColor = BazziteColors.amber;
        } else if (hasCached) {
          final dateStr = cachedTs != null
              ? ' (${formatUtcTimestamp(cachedTs).split(' ').first})'
              : '';
          heroStatus =
              'Update available: ${cachedVer ?? 'new build'}$dateStr';
          heroColor = BazziteColors.cyan;
        } else if (checked && checkFound) {
          heroStatus = 'Update available';
          heroColor = BazziteColors.cyan;
        } else if (checked) {
          heroStatus = 'Up to date';
          heroColor = BazziteColors.green;
        } else {
          heroStatus = 'Not checked yet';
          heroColor = BazziteColors.textSecondary;
        }

        return PageScaffold(
          title: 'Overview',
          subtitle: booted == null
              ? 'Manage OSTree deployments on this Bazzite system.'
              : '${booted.imageName} · ${booted.tag}',
          actions: [
            SoftIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh status',
              onPressed:
                  controller.loadingStatus || controller.isRunningOperation
                      ? null
                      : () => controller.refreshStatus(),
            ),
            FilledButton.icon(
              onPressed: controller.isRunningOperation
                  ? null
                  : () => runConfirmedOperation(
                        context,
                        controller,
                        title: 'Update System',
                        message:
                            'Download and stage the latest image for your current channel (${booted?.tag ?? 'current'}). You can keep using the system until you reboot.',
                        spec: OstreeCommands.upgrade,
                        confirmLabel: 'Update Now',
                        onOpenLog: onOpenLog,
                      ),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Update'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (controller.statusError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: AppCard(
                    borderColor: BazziteColors.red.withValues(alpha: 0.5),
                    child: Text(
                      controller.statusError!,
                      style: AppType.body(color: BazziteColors.red),
                    ),
                  ),
                ),
              // Hero card
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                borderColor: heroColor.withValues(alpha: 0.35),
                color: BazziteColors.surface,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: heroColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        needsReboot
                            ? Icons.restart_alt_rounded
                            : Icons.check_circle_outline_rounded,
                        color: heroColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusPill(
                            label: heroStatus,
                            color: heroColor,
                            icon: needsReboot
                                ? Icons.schedule_rounded
                                : Icons.verified_outlined,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            booted?.version ?? 'Unknown version',
                            style: AppType.title(),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (booted != null)
                                StatusPill(
                                  label: booted.tag,
                                  color: channelColor(booted.tag),
                                  compact: true,
                                ),
                              Text(
                                booted == null
                                    ? ''
                                    : 'Built ${relativeTime(booted.timestamp)}',
                                style: AppType.caption(),
                              ),
                              Text('·', style: AppType.caption()),
                              Text(
                                'Daemon: ${status?.daemonState ?? 'unknown'}',
                                style: AppType.caption(),
                              ),
                            ],
                          ),
                          if (needsReboot && staged != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'Staged: ${staged.version}',
                              style: AppType.bodyStrong(
                                color: BazziteColors.amber,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (needsReboot)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FilledButton.icon(
                            onPressed: controller.isRunningOperation
                                ? null
                                : () => showRebootPromptDialog(
                                      context,
                                      controller,
                                    ),
                            icon: const Icon(Icons.restart_alt_rounded,
                                size: 18),
                            label: const Text('Reboot'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextButton(
                            onPressed: controller.isRunningOperation
                                ? null
                                : () => runConfirmedOperation(
                                      context,
                                      controller,
                                      title: 'Cancel Staged Update',
                                      message:
                                          'Remove the pending staged deployment so the next boot stays on the current system.',
                                      spec: OstreeCommands.cleanupPending,
                                      confirmLabel: 'Cancel Staged',
                                      destructive: true,
                                      onOpenLog: onOpenLog,
                                    ),
                            child: const Text('Cancel staged'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionLabel('Deployments'),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < deps.length; i++) ...[
                      _DeploymentRow(
                        deployment: deps[i],
                        controller: controller,
                        onOpenLog: onOpenLog,
                      ),
                      if (i < deps.length - 1)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    ],
                    if (deps.isEmpty)
                      const EmptyState(
                        icon: Icons.layers_outlined,
                        title: 'No deployments',
                        message:
                            'rpm-ostree status did not return any deployments.',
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

class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.maxContent),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ShimmerBlock(height: 32, width: 180),
              const SizedBox(height: 8),
              const ShimmerBlock(height: 14, width: 260),
              const SizedBox(height: 24),
              const ShimmerBlock(height: 120, radius: AppRadius.lg),
              const SizedBox(height: 24),
              const ShimmerBlock(height: 200, radius: AppRadius.lg),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeploymentRow extends StatefulWidget {
  const _DeploymentRow({
    required this.deployment,
    required this.controller,
    required this.onOpenLog,
  });

  final OstreeDeployment deployment;
  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  State<_DeploymentRow> createState() => _DeploymentRowState();
}

class _DeploymentRowState extends State<_DeploymentRow> {
  bool _expanded = false;

  OstreeDeployment get d => widget.deployment;

  String get _statusLabel {
    if (d.staged) return 'Staged';
    if (d.booted) return 'Booted';
    return 'Rollback';
  }

  Color get _statusColor {
    if (d.staged) return BazziteColors.amber;
    if (d.booted) return BazziteColors.green;
    return BazziteColors.textMuted;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                d.version,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodyStrong(),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            StatusPill(
                              label: _statusLabel,
                              color: _statusColor,
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${relativeTime(d.timestamp)} · #${d.index}',
                          style: AppType.caption(),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: d.pinned ? 'Unpin' : 'Pin',
                    onPressed: widget.controller.isRunningOperation
                        ? null
                        : () => runConfirmedOperation(
                              context,
                              widget.controller,
                              title: d.pinned
                                  ? 'Unpin Deployment'
                                  : 'Pin Deployment',
                              message: d.pinned
                                  ? 'Allow deployment #${d.index} (${d.version}) to be garbage-collected.'
                                  : 'Keep deployment #${d.index} (${d.version}) from being cleaned up.',
                              spec: d.pinned
                                  ? OstreeCommands.unpin(d.index)
                                  : OstreeCommands.pin(d.index),
                              confirmLabel: d.pinned ? 'Unpin' : 'Pin',
                              onOpenLog: widget.onOpenLog,
                            ),
                    icon: Icon(
                      d.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      size: 18,
                      color: widget.controller.isRunningOperation
                          ? BazziteColors.textMuted.withValues(alpha: 0.32)
                          : (d.pinned
                              ? BazziteColors.purpleLight
                              : BazziteColors.textMuted),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More actions',
                    enabled: !widget.controller.isRunningOperation,
                    onSelected: (value) async {
                      switch (value) {
                        case 'diff':
                          await widget.controller.refreshDiff(
                            fromCommit: widget.controller.status
                                    ?.bootedDeployment?.checksum ??
                                d.checksum,
                            toCommit: d.checksum,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Diff loaded — open Updates to review.',
                                ),
                              ),
                            );
                          }
                        case 'copy_digest':
                          await Clipboard.setData(
                            ClipboardData(
                              text: d.containerImageReferenceDigest,
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Digest copied')),
                            );
                          }
                        case 'copy_ref':
                          await Clipboard.setData(
                            ClipboardData(text: d.containerImageReference),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Image ref copied')),
                            );
                          }
                        case 'pin':
                          await runConfirmedOperation(
                            context,
                            widget.controller,
                            title: d.pinned
                                ? 'Unpin Deployment'
                                : 'Pin Deployment',
                            message: d.pinned
                                ? 'Allow deployment #${d.index} (${d.version}) to be garbage-collected.'
                                : 'Keep deployment #${d.index} (${d.version}) from being cleaned up.',
                            spec: d.pinned
                                ? OstreeCommands.unpin(d.index)
                                : OstreeCommands.pin(d.index),
                            confirmLabel: d.pinned ? 'Unpin' : 'Pin',
                            onOpenLog: widget.onOpenLog,
                          );
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'diff',
                        child: Text('Compare packages'),
                      ),
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(d.pinned ? 'Unpin' : 'Pin'),
                      ),
                      const PopupMenuItem(
                        value: 'copy_digest',
                        child: Text('Copy digest'),
                      ),
                      const PopupMenuItem(
                        value: 'copy_ref',
                        child: Text('Copy image ref'),
                      ),
                    ],
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      size: 18,
                      color: BazziteColors.textMuted,
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: BazziteColors.textMuted,
                    size: 20,
                  ),
                ],
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox(width: double.infinity),
                secondChild: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        d.containerImageReference,
                        style: AppType.mono(
                          size: 11.5,
                          color: BazziteColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          CopyableMonoChip(
                            label: 'digest ${d.shortDigest}',
                            copyValue: d.containerImageReferenceDigest,
                          ),
                          CopyableMonoChip(
                            label: 'commit ${d.shortChecksum}',
                            copyValue: d.checksum,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        d.hasModifications
                            ? 'Layered: ${d.layeredPackages.join(', ')}'
                            : 'Clean base image — no layered packages, removals, or overrides.',
                        style: AppType.caption(),
                      ),
                    ],
                  ),
                ),
                crossFadeState: _expanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                duration: const Duration(milliseconds: 180),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
