import 'package:material_ui/material_ui.dart';

import '../../backend/commands.dart';
import '../../backend/input_validator.dart';
import '../../models/ostree_models.dart';
import '../../state/app_controller.dart';
import '../../theme/bazzite_theme.dart';
import '../widgets/common_widgets.dart';

class RebasePage extends StatefulWidget {
  const RebasePage({
    super.key,
    required this.controller,
    required this.onOpenLog,
  });

  final AppController controller;
  final VoidCallback onOpenLog;

  @override
  State<RebasePage> createState() => _RebasePageState();
}

class _RebasePageState extends State<RebasePage> {
  final _customRefCtrl = TextEditingController();
  final _filterCtrl = TextEditingController();
  final _tagsScrollCtrl = ScrollController();
  bool _customInitialized = false;
  String _channelFilter = 'all';
  String _query = '';
  String? _customRefError;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      c.ensureRegistryTagsLoaded();
    });
  }

  @override
  void dispose() {
    _customRefCtrl.dispose();
    _filterCtrl.dispose();
    _tagsScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _rebaseTo(String imageRef, {String? label}) async {
    final String validated;
    try {
      validated = InputValidator.validateImageRef(imageRef);
    } on ArgumentError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message?.toString() ?? 'Invalid image reference'),
          ),
        );
      }
      return;
    }
    final signed = InputValidator.isSignedImageRef(validated);
    await runConfirmedOperation(
      context,
      c,
      title: signed ? 'Confirm Rebase' : 'Confirm Unsigned Rebase',
      message:
          'Rebase your system to:\n$validated\n\nThis stages a new deployment and requires a reboot. Pinned deployments remain safe.',
      spec: OstreeCommands.rebase(validated),
      confirmLabel: signed ? (label ?? 'Rebase') : 'Rebase (Unsigned)',
      destructive: true,
      warningBanner: signed
          ? null
          : 'This image reference does not use ostree-image-signed:. '
              'OCI cryptographic signature verification will be bypassed. '
              'Only proceed if you trust this registry and image.',
      onOpenLog: widget.onOpenLog,
    );
  }

  List<GhcrTag> get _filteredTags {
    var tags = c.ghcrTags.where((t) => !t.isChannelAlias).toList();
    if (_channelFilter != 'all') {
      tags = tags.where((t) => t.channel == _channelFilter).toList();
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      tags = tags.where((t) => t.tag.toLowerCase().contains(q)).toList();
    }
    return tags;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.operationNotifier]),
      builder: (context, _) {
        final booted = c.status?.bootedDeployment;
        final filteredTags = _filteredTags;
        if (!_customInitialized && booted != null) {
          _customRefCtrl.text = booted.containerImageReference;
          _customInitialized = true;
        }
        final currentChannel = booted?.tag ?? 'unstable';
        final transport = booted?.transport ?? 'ostree-image-signed:docker://';
        final registry = booted?.registry ?? 'ghcr.io';
        final repository = booted?.repository ?? 'ublue-os/bazzite-nvidia';

        return PageScaffold(
          title: 'Rebase / Versions',
          subtitle:
              'Switch release channel or pin to a dated build from $registry/$repository.',
          actions: [
            SoftIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh registry tags',
              onPressed: c.loadingTags
                  ? null
                  : () => c.refreshRegistryTags(force: true),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionLabel('Release channels'),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  for (final ch in ['stable', 'testing', 'unstable']) ...[
                    Expanded(
                      child: _ChannelTile(
                        channel: ch,
                        isCurrent: currentChannel == ch,
                        description: switch (ch) {
                          'stable' => 'Recommended for daily use.',
                          'testing' => 'Pre-release builds.',
                          _ => 'Bleeding-edge nightly.',
                        },
                        busy: c.isRunningOperation,
                        onSelect: () {
                          final ref = OstreeCommands.buildImageRef(
                            transport: transport,
                            registry: registry,
                            repository: repository,
                            tag: ch,
                          );
                          _rebaseTo(ref, label: 'Switch to :$ch');
                        },
                      ),
                    ),
                    if (ch != 'unstable') const SizedBox(width: AppSpacing.md),
                  ],
                ],
              ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionLabel('Dated builds'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _filterCtrl,
                            onChanged: (v) => setState(() => _query = v),
                            decoration: const InputDecoration(
                              hintText: 'Filter tags…',
                              prefixIcon:
                                  Icon(Icons.search_rounded, size: 18),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        SegmentedFilter(
                          selected: _channelFilter,
                          onChanged: (v) =>
                              setState(() => _channelFilter = v),
                          items: const [
                            (id: 'all', label: 'All'),
                            (id: 'stable', label: 'Stable'),
                            (id: 'testing', label: 'Testing'),
                            (id: 'unstable', label: 'Unstable'),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (c.loadingTags)
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (c.tagsError != null)
                      Text(c.tagsError!,
                          style: AppType.body(color: BazziteColors.red))
                    else if (filteredTags.isEmpty)
                      const EmptyState(
                        icon: Icons.tag_outlined,
                        title: 'No matching builds',
                        message: 'Try another channel filter or clear search.',
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 344),
                        child: RepaintBoundary(
                          child: Scrollbar(
                            controller: _tagsScrollCtrl,
                            thumbVisibility: true,
                            child: ListView.separated(
                              controller: _tagsScrollCtrl,
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(
                                right: AppSpacing.sm,
                                bottom: AppSpacing.xs,
                              ),
                          itemCount: filteredTags.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final tag = filteredTags[i];
                            return _TagRow(
                              tag: tag,
                              busy: c.isRunningOperation,
                              onRebase: () {
                                final ref = OstreeCommands.buildImageRef(
                                  transport: transport,
                                  registry: registry,
                                  repository: repository,
                                  tag: tag.tag,
                                );
                                _rebaseTo(ref);
                              },
                            );
                          },
                            ),
                          ),
                        ),
                      ),
                    if (!c.loadingTags && c.ghcrTags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Text(
                          '${c.ghcrTags.length} tags from $registry/$repository',
                          style: AppType.caption(),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionLabel('Custom image reference'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rebase to any signed or custom OCI image (another Bazzite variant or uBlue image).',
                      style: AppType.caption(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customRefCtrl,
                            style: AppType.mono(size: 12.5),
                            onChanged: (_) {
                              if (_customRefError != null) {
                                setState(() => _customRefError = null);
                              }
                            },
                            onSubmitted: (val) {
                              if (!c.isRunningOperation &&
                                  val.trim().isNotEmpty) {
                                try {
                                  InputValidator.validateImageRef(val);
                                  setState(() => _customRefError = null);
                                  _rebaseTo(val.trim());
                                } on ArgumentError catch (e) {
                                  setState(
                                    () => _customRefError =
                                        e.message?.toString() ??
                                            'Invalid image reference',
                                  );
                                }
                              }
                            },
                            decoration: InputDecoration(
                              hintText:
                                  'ostree-image-signed:docker://ghcr.io/…',
                              errorText: _customRefError,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton(
                          onPressed: c.isRunningOperation
                              ? null
                              : () {
                                  final ref = _customRefCtrl.text.trim();
                                  try {
                                    InputValidator.validateImageRef(ref);
                                    setState(() => _customRefError = null);
                                    _rebaseTo(ref);
                                  } on ArgumentError catch (e) {
                                    setState(
                                      () => _customRefError =
                                          e.message?.toString() ??
                                              'Invalid image reference',
                                    );
                                  }
                                },
                          child: const Text('Rebase'),
                        ),
                      ],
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

class _ChannelTile extends StatefulWidget {
  const _ChannelTile({
    required this.channel,
    required this.isCurrent,
    required this.description,
    required this.busy,
    required this.onSelect,
  });

  final String channel;
  final bool isCurrent;
  final String description;
  final bool busy;
  final VoidCallback onSelect;

  @override
  State<_ChannelTile> createState() => _ChannelTileState();
}

class _ChannelTileState extends State<_ChannelTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final color = channelColor(widget.channel);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: _hover || widget.isCurrent
              ? BazziteColors.surfaceElevated
              : BazziteColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: widget.isCurrent
                ? color.withValues(alpha: 0.55)
                : BazziteColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusPill(
                  label: widget.channel,
                  color: color,
                  compact: true,
                ),
                if (widget.isCurrent) ...[
                  const SizedBox(width: 6),
                  StatusPill(
                    label: 'Current',
                    color: BazziteColors.amber,
                    compact: true,
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(widget.description, style: AppType.caption()),
            const Spacer(),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: widget.isCurrent
                  ? OutlinedButton(
                      onPressed: widget.busy ? null : widget.onSelect,
                      child: Text(
                        'Re-apply :${widget.channel}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  : FilledButton(
                      onPressed: widget.busy ? null : widget.onSelect,
                      child: Text(
                        'Switch to :${widget.channel}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagRow extends StatefulWidget {
  const _TagRow({
    required this.tag,
    required this.busy,
    required this.onRebase,
  });

  final GhcrTag tag;
  final bool busy;
  final VoidCallback onRebase;

  @override
  State<_TagRow> createState() => _TagRowState();
}

class _TagRowState extends State<_TagRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tag = widget.tag;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tag.tag, style: AppType.bodyStrong()),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      StatusPill(
                        label: tag.channel,
                        color: channelColor(tag.channel),
                        compact: true,
                      ),
                      if (tag.fedoraVersion != null)
                        StatusPill(
                          label: 'Fedora ${tag.fedoraVersion}',
                          color: BazziteColors.textMuted,
                          compact: true,
                        ),
                      if (tag.formattedDate.isNotEmpty)
                        Text(tag.formattedDate, style: AppType.caption()),
                    ],
                  ),
                ],
              ),
            ),
            AnimatedOpacity(
              opacity: _hover ? 1 : 0.55,
              duration: const Duration(milliseconds: 120),
              child: OutlinedButton(
                onPressed: widget.busy ? null : widget.onRebase,
                child: const Text('Rebase'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
