import 'package:material_ui/material_ui.dart';

import '../../backend/commands.dart';
import '../../backend/input_validator.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class PackagesPage extends StatefulWidget {
  const PackagesPage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  State<PackagesPage> createState() => _PackagesPageState();
}

class _PackagesPageState extends State<PackagesPage> {
  final _pkgCtrl = TextEditingController();
  String? _installError;

  AppController get c => widget.controller;

  @override
  void dispose() {
    _pkgCtrl.dispose();
    super.dispose();
  }

  List<String> _parsePackages(String raw) {
    return raw
        .split(RegExp(r'[\s,]+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.operationNotifier]),
      builder: (context, _) {
        final focus = c.status?.stagedDeployment ??
            c.status?.bootedDeployment;
        final layered = focus?.layeredPackages ?? const <String>[];
        final local = focus?.requestedLocalPackages ?? const <String>[];
        final removed = focus?.removedPackages ?? const <String>[];
        final overrides = focus?.overriddenPackages ?? const <String>[];

        return PageScaffold(
          title: 'Packages',
          subtitle: focus == null
              ? 'Layer RPM packages onto the base image.'
              : 'Inspecting ${focus.version}',
          actions: [
            Tooltip(
              message: (focus == null || (removed.isEmpty && overrides.isEmpty))
                  ? 'No base package overrides to reset'
                  : 'Reset all base package overrides',
              child: OutlinedButton.icon(
                onPressed: c.isRunningOperation ||
                        focus == null ||
                        (removed.isEmpty && overrides.isEmpty)
                    ? null
                  : () => runConfirmedOperation(
                        context,
                        c,
                        title: 'Reset All Package Overrides',
                        message:
                            'Reset all base package removals and replacements back to the default Bazzite image (rpm-ostree override reset --all).',
                        spec: OstreeCommands.resetOverrides,
                        confirmLabel: 'Reset Overrides',
                        destructive: true,
                        onOpenLog: widget.onOpenLog,
                      ),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('Reset overrides'),
              ),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Install layered packages', style: AppType.headline()),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Prefer Flatpak or Distrobox when possible to keep OS upgrades fast.',
                      style: AppType.caption(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _pkgCtrl,
                            onChanged: (_) {
                              if (_installError != null) {
                                setState(() => _installError = null);
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'e.g. tailscale virt-manager tmux',
                              errorText: _installError,
                              prefixIcon: const Icon(
                                Icons.inventory_2_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton.icon(
                          onPressed: c.isRunningOperation
                              ? null
                              : () {
                                  final rawPkgs = _parsePackages(_pkgCtrl.text);
                                  final List<String> pkgs;
                                  try {
                                    pkgs = InputValidator.validatePackageList(
                                      rawPkgs,
                                    );
                                    setState(() => _installError = null);
                                  } on ArgumentError catch (e) {
                                    setState(
                                      () => _installError =
                                          e.message?.toString() ??
                                              'Invalid package name',
                                    );
                                    return;
                                  }
                                  runConfirmedOperation(
                                    context,
                                    c,
                                    title: 'Install Packages',
                                    message:
                                        'Layer these RPM packages onto the image:\n${pkgs.join(', ')}',
                                    spec: OstreeCommands.installPackages(pkgs),
                                    confirmLabel: 'Install',
                                    onOpenLog: widget.onOpenLog,
                                  );
                                },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Install'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _PackageListCard(
                title: 'Layered packages',
                count: layered.length,
                color: BazziteColors.cyan,
                emptyTitle: 'No layered packages',
                emptyMessage:
                    'Your Bazzite base image is completely clean.',
                packages: layered,
                onRemove: (pkg) => runConfirmedOperation(
                  context,
                  c,
                  title: 'Uninstall Package',
                  message: 'Remove layered package "$pkg" from the image.',
                  spec: OstreeCommands.uninstallPackages([pkg]),
                  confirmLabel: 'Uninstall',
                  destructive: true,
                  onOpenLog: widget.onOpenLog,
                ),
                busy: c.isRunningOperation,
              ),
              const SizedBox(height: AppSpacing.lg),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MiniStatCard(
                        title: 'Local RPMs',
                      count: local.length,
                      color: BazziteColors.purpleLight,
                      empty: 'No local RPMs layered.',
                      items: local,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _MiniStatCard(
                      title: 'Removed base',
                      count: removed.length,
                      color: BazziteColors.red,
                      empty: 'No base packages removed.',
                      items: removed,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _MiniStatCard(
                      title: 'Overrides',
                      count: overrides.length,
                      color: BazziteColors.amber,
                      empty: 'No base package overrides.',
                      items: overrides,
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

class _PackageListCard extends StatelessWidget {
  const _PackageListCard({
    required this.title,
    required this.count,
    required this.color,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.packages,
    required this.onRemove,
    required this.busy,
  });

  final String title;
  final int count;
  final Color color;
  final String emptyTitle;
  final String emptyMessage;
  final List<String> packages;
  final ValueChanged<String> onRemove;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return AppCard(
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
                Text(title, style: AppType.headline()),
                const SizedBox(width: AppSpacing.sm),
                StatusPill(
                  label: '$count',
                  color: color,
                  compact: true,
                ),
              ],
            ),
          ),
          if (packages.isEmpty)
            EmptyState(
              icon: Icons.inventory_2_outlined,
              title: emptyTitle,
              message: emptyMessage,
            )
          else
            ...packages.map(
              (pkg) => Column(
                children: [
                  const Divider(height: 1),
                  SettingsRow(
                    title: pkg,
                    trailing: IconButton(
                      tooltip: 'Uninstall',
                      onPressed: busy ? null : () => onRemove(pkg),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: BazziteColors.red,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  const _MiniStatCard({
    required this.title,
    required this.count,
    required this.color,
    required this.empty,
    required this.items,
  });

  final String title;
  final int count;
  final Color color;
  final String empty;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppType.bodyStrong())),
              StatusPill(label: '$count', color: color, compact: true),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (items.isEmpty)
            Text(empty, style: AppType.caption())
          else
            Text(items.join(', '), style: AppType.caption()),
        ],
      ),
    );
  }
}
