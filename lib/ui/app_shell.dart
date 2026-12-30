import 'package:material_ui/material_ui.dart';

import '../backend/commands.dart';
import '../state/app_controller.dart';
import '../theme/bazzite_theme.dart';
import 'pages/kargs_page.dart';
import 'pages/log_page.dart';
import 'pages/overview_page.dart';
import 'pages/packages_page.dart';
import 'pages/rebase_page.dart';
import 'pages/settings_page.dart';
import 'pages/updates_page.dart';
import 'widgets/common_widgets.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.controller,
    this.initialPageIndex = 0,
    this.initialDialog,
  });

  final AppController controller;
  final int initialPageIndex;
  final String? initialDialog;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _pageIndex;

  static const _destinations = <({
    IconData icon,
    IconData selectedIcon,
    String label
  })>[
    (
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
      label: 'Overview'
    ),
    (
      icon: Icons.system_update_alt_outlined,
      selectedIcon: Icons.system_update_alt_rounded,
      label: 'Updates'
    ),
    (
      icon: Icons.alt_route_outlined,
      selectedIcon: Icons.alt_route_rounded,
      label: 'Rebase / Versions'
    ),
    (
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2_rounded,
      label: 'Packages'
    ),
    (
      icon: Icons.memory_outlined,
      selectedIcon: Icons.memory_rounded,
      label: 'Kernel Args'
    ),
    (
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
      label: 'Settings'
    ),
    (
      icon: Icons.terminal_outlined,
      selectedIcon: Icons.terminal_rounded,
      label: 'Log'
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageIndex = widget.initialPageIndex.clamp(0, _destinations.length - 1);
    widget.controller.addListener(_onController);
    if (widget.initialDialog != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialDialog());
    }
  }

  Future<void> _openInitialDialog() async {
    // Wait briefly for status/fixtures to load.
    for (var i = 0; i < 20; i++) {
      if (widget.controller.status != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted) return;
    final dialog = widget.initialDialog;
    if (dialog == 'rebase') {
      final booted = widget.controller.status?.bootedDeployment;
      final ref = OstreeCommands.buildImageRef(
        transport: booted?.transport ?? 'ostree-image-signed:docker://',
        registry: booted?.registry ?? 'ghcr.io',
        repository: booted?.repository ?? 'ublue-os/bazzite-nvidia',
        tag: 'stable',
      );
      await confirmCommandDialog(
        context,
        title: 'Confirm Rebase',
        message:
            'Rebase your system to:\n$ref\n\nThis stages a new deployment and requires a reboot. Pinned deployments remain safe.',
        spec: OstreeCommands.rebase(ref),
        confirmLabel: 'Rebase',
        destructive: true,
      );
    } else if (dialog == 'reboot') {
      await showRebootPromptDialog(context, widget.controller);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (mounted) setState(() {});
  }

  void _openLog() => setState(() => _pageIndex = 6);

  Widget _pageFor(int index) {
    final c = widget.controller;
    return switch (index) {
      0 => OverviewPage(controller: c, onOpenLog: _openLog),
      1 => UpdatesPage(controller: c, onOpenLog: _openLog),
      2 => RebasePage(controller: c, onOpenLog: _openLog),
      3 => PackagesPage(controller: c, onOpenLog: _openLog),
      4 => KargsPage(controller: c, onOpenLog: _openLog),
      5 => SettingsPage(controller: c, onOpenLog: _openLog),
      6 => LogPage(controller: c),
      _ => OverviewPage(controller: c, onOpenLog: _openLog),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final booted = c.status?.bootedDeployment;
    final hasStaged =
        c.status?.stagedDeployment != null || c.pendingRebootPrompt;

    return Scaffold(
      backgroundColor: BazziteColors.bg,
      body: Row(
        children: [
          _Sidebar(
            destinations: _destinations,
            selectedIndex: _pageIndex,
            onSelect: (i) => setState(() => _pageIndex = i),
            version: booted?.version,
            channel: booted?.tag,
            daemonState: c.status?.daemonState ?? '…',
            hasStaged: hasStaged,
            isDemo: c.isDemoMode,
          ),
          Expanded(
            child: Column(
              children: [
                if (c.isRunningOperation)
                  _RunningOperationBar(
                    label: c.activeOperationLabel ?? 'Running…',
                    onOpenLog: _openLog,
                  ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) {
                      return FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.012, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<int>(_pageIndex),
                      child: _pageFor(_pageIndex),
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

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.version,
    required this.channel,
    required this.daemonState,
    required this.hasStaged,
    required this.isDemo,
  });

  final List<({IconData icon, IconData selectedIcon, String label})>
      destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final String? version;
  final String? channel;
  final String daemonState;
  final bool hasStaged;
  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 236,
      decoration: const BoxDecoration(
        color: BazziteColors.surface,
        border: Border(right: BorderSide(color: BazziteColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Icon(
                    Icons.layers_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bazzite', style: AppType.headline()),
                      Text(
                        'Update Manager',
                        style: AppType.caption(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isDemo)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: BazziteColors.amberSoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.science_outlined,
                        size: 14, color: BazziteColors.amber),
                    const SizedBox(width: 6),
                    Text('Demo mode',
                        style: AppType.label(color: BazziteColors.amber)),
                  ],
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: destinations.length,
              itemBuilder: (context, i) {
                final d = destinations[i];
                final selected = i == selectedIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => onSelect(i),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? BazziteColors.purpleSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 3,
                              height: 18,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: selected
                                    ? BazziteColors.purpleLight
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            Icon(
                              selected ? d.selectedIcon : d.icon,
                              size: 18,
                              color: selected
                                  ? BazziteColors.purpleLight
                                  : BazziteColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                d.label,
                                style: AppType.bodyStrong(
                                  color: selected
                                      ? BazziteColors.textPrimary
                                      : BazziteColors.textSecondary,
                                ),
                              ),
                            ),
                            if (i == 0 && hasStaged)
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: BazziteColors.amber,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: BazziteColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: BazziteColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  version ?? 'Loading…',
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodyStrong(),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (channel != null) ...[
                      StatusPill(
                        label: channel!,
                        color: channelColor(channel!),
                        compact: true,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        daemonState,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RunningOperationBar extends StatelessWidget {
  const _RunningOperationBar({
    required this.label,
    required this.onOpenLog,
  });

  final String label;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: const BoxDecoration(
        color: BazziteColors.surfaceElevated,
        border: Border(bottom: BorderSide(color: BazziteColors.border)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodyStrong(),
            ),
          ),
          TextButton.icon(
            onPressed: onOpenLog,
            icon: const Icon(Icons.terminal_rounded, size: 16),
            label: const Text('View Live Log'),
          ),
        ],
      ),
    );
  }
}
