import 'package:material_ui/material_ui.dart';

import '../../backend/commands.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final booted = c.status?.bootedDeployment;

        return PageScaffold(
          title: 'Settings',
          subtitle: 'Automatic updates and system information.',
          actions: [
            SoftIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh timers',
              onPressed:
                  c.loadingTimers ? null : () => c.refreshTimers(),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.timersError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: AppCard(
                    borderColor: BazziteColors.red.withValues(alpha: 0.5),
                    child: Text(
                      c.timersError!,
                      style: AppType.body(color: BazziteColors.red),
                    ),
                  ),
                ),
              SettingsGroup(
                title: 'Automatic updates',
                children: [
                  if (c.loadingTimers)
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (c.timers.isEmpty)
                    const SettingsRow(
                      title: 'No timers found',
                      subtitle:
                          'uupd.timer / rpm-ostreed-automatic.timer were not detected.',
                    )
                  else
                    ...c.timers.map((t) {
                      final statusBits = <String>[
                        if (t.enabled) 'Enabled' else 'Disabled',
                        if (t.active) 'Active',
                      ];
                      return SettingsRow(
                        title: t.displayName,
                        subtitle: [
                          t.unitName,
                          ...statusBits,
                          if (t.nextRun != null && t.nextRun!.isNotEmpty)
                            'Next: ${t.nextRun}',
                        ].join(' · '),
                        trailing: Switch(
                          value: t.enabled,
                          onChanged: c.isRunningOperation
                              ? null
                              : (v) => runConfirmedOperation(
                                    context,
                                    c,
                                    title: v
                                        ? 'Enable ${t.displayName}'
                                        : 'Disable ${t.displayName}',
                                    message: v
                                        ? 'Enable and start ${t.unitName}.'
                                        : 'Disable and stop ${t.unitName}.',
                                    spec: OstreeCommands.setTimerEnabled(
                                      t.unitName,
                                      v,
                                    ),
                                    confirmLabel: v ? 'Enable' : 'Disable',
                                    onOpenLog: onOpenLog,
                                  ),
                        ),
                      );
                    }),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              SettingsGroup(
                title: 'System information',
                children: [
                  SettingsRow(
                    title: 'Backend',
                    trailing: Text(
                      c.activeBackendLabel,
                      style: AppType.mono(
                        size: 12,
                        color: BazziteColors.textSecondary,
                      ),
                    ),
                  ),
                  SettingsRow(
                    title: 'Mode',
                    trailing: Text(
                      c.isDemoMode ? 'Demo (fixture data)' : 'Live system',
                      style: AppType.caption(),
                    ),
                  ),
                  SettingsRow(
                    title: 'rpm-ostree daemon',
                    trailing: Text(
                      c.status?.daemonState ?? '—',
                      style: AppType.caption(),
                    ),
                  ),
                  SettingsRow(
                    title: 'Booted version',
                    trailing: Text(
                      booted?.version ?? '—',
                      style: AppType.mono(size: 12, color: BazziteColors.textSecondary),
                    ),
                  ),
                  SettingsRow(
                    title: 'Booted image',
                    subtitle: booted?.containerImageReference,
                  ),
                  SettingsRow(
                    title: 'Deployments',
                    trailing: Text(
                      '${c.status?.deployments.length ?? 0}',
                      style: AppType.caption(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              SettingsGroup(
                title: 'Power',
                children: [
                  SettingsRow(
                    title: 'Reboot system',
                    subtitle:
                        'Restart into a staged deployment when you are ready.',
                    trailing: FilledButton.icon(
                      onPressed: c.isRunningOperation
                          ? null
                          : () => showRebootPromptDialog(context, c),
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('Reboot'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
