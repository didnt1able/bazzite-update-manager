import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../backend/commands.dart';
import '../../models/ostree_models.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';

// ---------------------------------------------------------------------------
// Layout helpers
// ---------------------------------------------------------------------------

class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.maxContent),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.xl,
                AppSpacing.page,
                AppSpacing.xxl,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  PageHeader(
                    title: title,
                    subtitle: subtitle,
                    actions: actions,
                  ),
                  child,
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.display()),
                const SizedBox(height: AppSpacing.xs),
                Text(subtitle, style: AppType.body()),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: actions,
            ),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? BazziteColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: borderColor ?? BazziteColors.border),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        hoverColor: BazziteColors.surfaceHover.withValues(alpha: 0.35),
        child: content,
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        text.toUpperCase(),
        style: AppType.caption(color: BazziteColors.textMuted).copyWith(
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: BazziteColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: BazziteColors.border),
            ),
            child: Icon(icon, color: BazziteColors.textMuted, size: 26),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: AppType.headline()),
          const SizedBox(height: AppSpacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.body(),
            ),
          ),
        ],
      ),
    );
  }
}

class ShimmerBlock extends StatefulWidget {
  const ShimmerBlock({
    super.key,
    this.height = 16,
    this.width,
    this.radius = AppRadius.sm,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  State<ShimmerBlock> createState() => _ShimmerBlockState();
}

class _ShimmerBlockState extends State<ShimmerBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * _ctrl.value, 0),
              end: Alignment(1 + 2 * _ctrl.value, 0),
              colors: const [
                BazziteColors.surfaceElevated,
                BazziteColors.surfaceHover,
                BazziteColors.surfaceElevated,
              ],
            ),
          ),
        );
      },
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 12 : 13, color: color),
            SizedBox(width: compact ? 4 : 5),
          ],
          Text(
            label,
            style: AppType.label(color: color).copyWith(
              fontSize: compact ? 11.5 : 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Back-compat alias used by older page code during transition.
class StatusBadge extends StatusPill {
  const StatusBadge({
    super.key,
    required super.label,
    required super.color,
    super.icon,
  });
}

class SoftIconButton extends StatelessWidget {
  const SoftIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(
        icon,
        size: 18,
        color: onPressed == null
            ? (color ?? BazziteColors.textSecondary).withValues(alpha: 0.32)
            : (color ?? BazziteColors.textSecondary),
      ),
      style: IconButton.styleFrom(
        hoverColor: BazziteColors.surfaceHover,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        minimumSize: const Size(34, 34),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class CopyableMonoChip extends StatelessWidget {
  const CopyableMonoChip({
    super.key,
    required this.label,
    required this.copyValue,
    this.tooltip = 'Copy to clipboard',
  });

  final String label;
  final String copyValue;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () {
          Clipboard.setData(ClipboardData(text: copyValue));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Copied: $copyValue'),
              duration: const Duration(seconds: 2),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: BazziteColors.surfaceElevated,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: BazziteColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.mono(size: 12),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.copy_rounded,
                size: 13,
                color: BazziteColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SegmentedFilter extends StatelessWidget {
  const SegmentedFilter({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  final List<({String id, String label})> items;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: BazziteColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: BazziteColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            Flexible(
              child: _SegChip(
                label: item.label,
                selected: selected == item.id,
                onTap: () => onChanged(item.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegChip extends StatelessWidget {
  const _SegChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? BazziteColors.purpleSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: AppType.label(
              color: selected
                  ? BazziteColors.purpleLight
                  : BazziteColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  const Divider(height: 1, indent: 16, endIndent: 16),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.bodyStrong()),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppType.caption()),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

// ---------------------------------------------------------------------------
// Relative time + formatting
// ---------------------------------------------------------------------------

String formatUtcTimestamp(DateTime dt) {
  final local = dt.toLocal();
  String pad(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${pad(local.month)}-${pad(local.day)} '
      '${pad(local.hour)}:${pad(local.minute)}';
}

String relativeTime(DateTime dt) {
  final local = dt.toLocal();
  final now = DateTime.now();
  final diff = now.difference(local);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  return formatUtcTimestamp(local).split(' ').first;
}

Color channelColor(String channel) {
  return switch (channel.toLowerCase()) {
    'stable' => BazziteColors.green,
    'testing' => BazziteColors.cyan,
    'unstable' => BazziteColors.amber,
    _ => BazziteColors.purpleLight,
  };
}

// ---------------------------------------------------------------------------
// Dialogs / operations (feature-preserving)
// ---------------------------------------------------------------------------

Future<bool> confirmCommandDialog(
  BuildContext context, {
  required String title,
  required String message,
  required CommandSpec spec,
  String confirmLabel = 'Confirm',
  bool destructive = false,
  String? warningBanner,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: destructive
                  ? BazziteColors.redSoft
                  : BazziteColors.purpleSoft,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(
              destructive
                  ? Icons.warning_amber_rounded
                  : Icons.admin_panel_settings_outlined,
              color: destructive
                  ? BazziteColors.red
                  : BazziteColors.purpleLight,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(title, style: AppType.headline())),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (warningBanner != null && warningBanner.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: BazziteColors.amberSoft,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: BazziteColors.amber.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.gpp_maybe_outlined,
                        color: BazziteColors.amber,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          warningBanner,
                          style: AppType.label(color: BazziteColors.amber),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Text(message, style: AppType.body()),
              const SizedBox(height: AppSpacing.lg),
            Text('Command', style: AppType.caption()),
            const SizedBox(height: AppSpacing.xs),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: BazziteColors.bg,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: BazziteColors.border),
              ),
              child: SelectableText(
                spec.displayCommand,
                style: AppType.mono(
                  color: BazziteColors.purpleLight,
                  size: 12.5,
                ),
              ),
            ),
            if (spec.privileged) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'May require administrator authorization via PolicyKit.',
                style: AppType.caption(),
              ),
            ],
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: BazziteColors.redStrong,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

Future<void> runConfirmedOperation(
  BuildContext context,
  AppController controller, {
  required String title,
  required String message,
  required CommandSpec spec,
  String confirmLabel = 'Run',
  bool destructive = false,
  String? warningBanner,
  VoidCallback? onOpenLog,
}) async {
  if (controller.isRunningOperation) {
    final running = controller.activeOperationLabel ?? 'another operation';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Another operation is already running: $running'),
        action: onOpenLog != null
            ? SnackBarAction(label: 'View Log', onPressed: onOpenLog)
            : null,
      ),
    );
    return;
  }
  final ok = await confirmCommandDialog(
    context,
    title: title,
    message: message,
    spec: spec,
    confirmLabel: confirmLabel,
    destructive: destructive,
    warningBanner: warningBanner,
  );
  if (!ok || !context.mounted) return;

  final success = await controller.executeOperation(spec);
  if (!context.mounted) return;

  if (!success) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          controller.lastOperationError ?? 'Operation failed. Check Log.',
        ),
        action: onOpenLog != null
            ? SnackBarAction(label: 'View Log', onPressed: onOpenLog)
            : null,
      ),
    );
  } else if (spec.stagesDeployment) {
    showRebootPromptDialog(context, controller);
  }
}

Future<void> showRebootPromptDialog(
  BuildContext context,
  AppController controller,
) async {
  final rebootNow = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: BazziteColors.greenSoft,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Icon(
              Icons.restart_alt_rounded,
              color: BazziteColors.green,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          const Expanded(
            child: Text('Ready to reboot', style: TextStyle(
              fontFamily: AppType.fontSans,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            )),
          ),
        ],
      ),
      content: Text(
        'The new OSTree deployment is staged. Reboot now to boot into it?',
        style: AppType.body(),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('Reboot Now'),
        ),
      ],
    ),
  );
  if (rebootNow == true) {
    controller.dismissRebootPrompt();
    await controller.executeOperation(
      OstreeCommands.reboot,
      refreshAfter: false,
    );
  }
}
