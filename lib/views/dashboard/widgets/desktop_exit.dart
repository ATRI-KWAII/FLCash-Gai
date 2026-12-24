part of 'current_outbound.dart';

class _DesktopExit extends ConsumerWidget {
  const _DesktopExit({
    required this.actions,
    required this.status,
    required this.rootAccess,
    required this.running,
    required this.suspended,
    required this.info,
    required this.quality,
    required this.loading,
    required this.failed,
    required this.onToggle,
    required this.onRefresh,
  });

  final Widget actions;
  final String status;
  final bool rootAccess;
  final bool running;
  final bool suspended;
  final IpInfo? info;
  final IpQuality? quality;
  final bool loading;
  final bool failed;
  final VoidCallback? onToggle;
  final VoidCallback? onRefresh;

  // The routed answer and its actual last hop share one result. Two probes
  // returning equal addresses do not establish that they used the same node.
  String? _nodeOf(RoutedProbeState<String, IpInfo> state) {
    for (final MapEntry(key: node, value: entry) in state.entries.entries) {
      if (node != routedOutbound &&
          entry.phase == ProbePhase.fresh &&
          identical(info, entry.value)) {
        return node;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = context.appLocalizations;
    final scale = DashboardDensityScope.scaleOf(context);
    final code = running ? info?.countryCode.trim().toUpperCase() : null;
    final title = running
        ? labels.exitRegion(code ?? '')
        : labels.exitDisconnected;
    final node = running && info != null
        ? ref.watch(outboundIpProbeProvider.select(_nodeOf))
        : null;
    final hideIp =
        node != null &&
        ref.watch(appSettingProvider.select((state) => state.hideIp));
    final nodeLabel = hideIp ? node.replaceAll(info!.ip, _ipMask) : node;
    return LayoutBuilder(
      builder: (context, constraints) {
        final artWidth = math.min(
          constraints.maxHeight * 3,
          math.min(
            constraints.maxWidth * 0.57,
            constraints.maxWidth - 388 * scale,
          ),
        );
        return Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SizedBox(
                    height: 44 * scale,
                    child: DashboardCappedRow(
                      start: _status(context),
                      end: actions,
                    ),
                  ),
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: DashboardFitText(
                        title,
                        style: AppTextStyle.custom(
                          context,
                          size: 52,
                          leading: 58,
                        ).asPageTitle(context),
                      ),
                    ),
                  ),
                  _controls(context, nodeLabel, scale),
                  SizedBox(height: 24 * scale, child: _qualityLine(context)),
                ],
              ),
            ),
            SizedBox(
              width: artWidth,
              child: ExitLandscape(countryCode: code, running: running),
            ),
          ],
        );
      },
    );
  }

  Widget _qualityLine(BuildContext context) {
    final labels = context.appLocalizations;
    final style = DashboardText.label(context);
    if (failed) return Text(labels.tapIconToRetry, style: style);
    final quality = this.quality;
    if (quality == null) {
      return loading
          ? SkeletonText(width: 140, style: style)
          : Text(labels.ipTypeUnknown, style: style);
    }
    final level = quality.level;
    return Row(
      spacing: 12,
      children: [
        Flexible(
          flex: 2,
          child: DashboardFitText(
            '${labels.ipQualityShort} ${level.label(context)}',
            style: DashboardText.label(context, color: level.color(context)),
          ),
        ),
        for (final text in [
          quality.type.label(context),
          ?_organizationOf(quality),
        ])
          Flexible(
            child: TooltipText(
              text: Text(
                text,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  Widget _status(BuildContext context) {
    final colors = context.colorScheme;
    final tone = suspended
        ? colors.warning
        : running
        ? colors.success
        : colors.onSurfaceVariant;
    return Row(
      spacing: 10,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(shape: AppShape.circle, color: tone),
          child: const SizedBox.square(dimension: 8),
        ),
        Flexible(
          child: Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DashboardText.rowTitle(context),
          ),
        ),
        if (running && !suspended) const _RunTimeValue(),
        if (rootAccess)
          Tooltip(
            message: context.appLocalizations.root,
            child: GlyphIcon(
              AppGlyphs.verified,
              size: 18,
              color: colors.primary,
            ),
          ),
      ],
    );
  }

  Widget _controls(BuildContext context, String? node, double scale) {
    final labels = context.appLocalizations;
    final colors = context.colorScheme;
    final action = running ? labels.stop : labels.start;
    final style = AppTextStyle.footnote.of(context).toTabular;
    return SizedBox(
      height: 48 * scale,
      child: Row(
        spacing: 12,
        children: [
          Tooltip(
            message: suspended ? labels.suspended : action,
            child: FilledButton.icon(
              onPressed: onToggle,
              style: ButtonStyle.from(
                backgroundColor: colors.onSurface,
                foregroundColor: colors.surface,
                shape: AppShape.sm,
                minimumSize: Size(126, 48 * scale),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: GlyphIcon(
                suspended
                    ? AppGlyphs.wifiOff
                    : AppGlyphs.playPause(running ? 1 : 0),
                fill: 1,
              ),
              label: Text(action),
            ),
          ),
          Flexible(
            child: _ExitAddress(info: info, failed: failed, style: style),
          ),
          if (node != null) ...[
            Text('/', style: DashboardText.label(context)),
            Flexible(
              child: TooltipText(
                text: Text(
                  node,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          IconButton(
            tooltip: labels.retry,
            onPressed: onRefresh,
            iconSize: 17,
            icon: onRefresh == null
                ? const ActivityIndicator()
                : const GlyphIcon(AppGlyphs.refresh),
          ),
        ],
      ),
    );
  }
}
