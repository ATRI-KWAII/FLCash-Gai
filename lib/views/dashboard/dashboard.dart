import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

import 'edit.dart';
import 'layout.dart';
import 'style.dart';
import 'widget_registry.dart';
import 'widgets/core_status_button.dart';
import 'widgets/overview.dart';
import 'widgets/widgets.dart';

// Narrower columns leave a pair of service cells too tight for a status, so
// the grid stacks them in one.
const _servicePairColumnMin = 290.0;

const _maxColumnWidth = 440.0;

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key, this.platform});

  /// The host's platform when null.
  final SupportPlatform? platform;

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  var _editing = false;
  final _cardKeys = <DashboardWidget, GlobalKey>{};

  void _setEditing(bool editing) {
    setState(() => _editing = editing);
  }

  GlobalKey _cardKeyOf(DashboardWidget widget) =>
      _cardKeys.putIfAbsent(widget, GlobalKey.new);

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform ?? SupportPlatform.currentPlatform;
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final gap = cardSpacingOf(context, ref.watch(viewModeProvider));
    final appLocalizations = context.appLocalizations;
    final background = DashboardColors.of(context).page;
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.biggest / scale;
        final layout = DashboardDensity.of(room);
        final editable = !layout.isDesktop;
        if (!editable) _editing = false;
        final editing = _editing;
        final body = DashboardDensityScope(
          density: layout,
          scale: scale,
          child: layout.isDesktop
              ? _DesktopDashboard(
                  platform: platform,
                  columns: dashboardColumnsOf(room.width),
                  gap: gap,
                )
              : _MobileDashboard(
                  platform: platform,
                  gap: gap,
                  editing: editing,
                  cardKeyOf: _cardKeyOf,
                  onDone: () => _setEditing(false),
                ),
        );
        if (layout.isDesktop &&
            DashboardWidget.networkTakeover.platforms.contains(platform)) {
          return ColoredBox(color: background, child: body);
        }
        return Scaffold(
          backgroundColor: background,
          title: editing
              ? appLocalizations.editDashboard
              : appLocalizations.dashboard,
          actions: [
            if (!editable) const UpdateStatusButton(),
            if (!editing && coreLib == null) const CoreStatusButton(),
          ],
          confirmationAction: editing
              ? IconButtonData(
                  glyph: AppGlyphs.check,
                  tooltip: appLocalizations.done,
                  onPressed: () => _setEditing(false),
                )
              : null,
          iconActions: [
            if (editable && !editing)
              IconButtonData(
                glyph: AppGlyphs.edit,
                tooltip: appLocalizations.editDashboard,
                onPressed: () => _setEditing(true),
              ),
          ],
          body: body,
        );
      },
    );
  }
}

class _DesktopDashboard extends StatelessWidget {
  const _DesktopDashboard({
    required this.platform,
    required this.columns,
    required this.gap,
  });

  final SupportPlatform platform;
  final int columns;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final scale = DashboardDensityScope.scaleOf(context);
    final desktop = DashboardWidget.networkTakeover.platforms.contains(
      platform,
    );
    final wide = desktop && MediaQuery.sizeOf(context).width >= 1120 * scale;
    final base = EdgeInsetsDirectional.fromSTEB(
      wide ? 48 : 16,
      desktop ? 6 : context.contentTopPadding,
      wide ? 48 : 24,
      (compact && desktop ? 12 : 24) + MediaQuery.paddingOf(context).bottom,
    );
    final topHeight = (compact && !wide ? 176 : 208) * scale;
    final controlHeight = (compact ? 56 : 64) * scale;
    final middleHeight = (compact ? 152 : 176) * scale;
    final tablesHeight = connectionsTableMinHeight(scale);
    final summaryHeight = (compact ? 112 : 120) * scale;
    return LayoutBuilder(
      builder: (context, constraints) {
        final room =
            constraints.maxWidth - base.horizontal - gap * (columns - 1);
        final column = math.min(room / columns, _maxColumnWidth * scale);
        final inset = (room - column * columns) / 2;
        final padding = base.copyWith(
          start: base.start + inset,
          end: base.end + inset,
        );
        double span(int columns) => column * columns + gap * (columns - 1);
        Widget row(List<(int, Widget)> cards) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            for (final (columns, card) in cards)
              SizedBox(
                width: span(columns),
                child: RepaintBoundary(child: card),
              ),
          ],
        );
        Widget sized(double height, Widget child) =>
            SizedBox(height: height, child: child);
        final half = columns ~/ 2;
        final summaries = row([
          (half, const ConnectionStatsCard()),
          (half, const ProxyGroupsSummaryCard()),
        ]);
        final serviceColumns =
            columns == 2 || column >= _servicePairColumnMin * scale ? 2 : 1;
        final rows = [
          if (desktop) ...[
            sized(
              topHeight,
              RepaintBoundary(
                child: CurrentOutboundCard(
                  desktopActions: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const UpdateStatusButton(),
                      if (coreLib == null) const CoreStatusButton(inline: true),
                    ],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                const RepaintBoundary(child: DesktopControls()),
                const Divider(height: 1),
                const RepaintBoundary(child: DesktopTraffic()),
                DashboardOverview(serviceColumns: serviceColumns),
              ],
            ),
          ] else if (columns == 2) ...[
            sized(
              topHeight,
              const RepaintBoundary(child: CurrentOutboundCard()),
            ),
            sized(
              topHeight,
              row(const [
                (1, SpeedCard(direction: TrafficDirection.upload)),
                (1, SpeedCard(direction: TrafficDirection.download)),
              ]),
            ),
            sized(
              controlHeight,
              const RepaintBoundary(child: OutboundModeBar()),
            ),
            sized(controlHeight, row(const [(2, VpnTile())])),
          ] else ...[
            sized(
              topHeight,
              row(const [
                (2, CurrentOutboundCard()),
                (1, SpeedCard(direction: TrafficDirection.upload)),
                (1, SpeedCard(direction: TrafficDirection.download)),
              ]),
            ),
            sized(
              controlHeight,
              row(const [(2, OutboundModeBar()), (2, VpnTile())]),
            ),
          ],
          if (!desktop && columns == 2) ...[
            sized(
              middleHeight,
              row(const [(1, IntranetIpCard()), (1, ProfilesCard())]),
            ),
            sized(
              middleHeight,
              row(const [(1, ServiceStatusCard()), (1, MemoryInfo())]),
            ),
          ] else if (!desktop)
            sized(
              middleHeight,
              row([
                (1, const IntranetIpCard()),
                (1, const ProfilesCard()),
                (1, ServiceStatusCard(columns: serviceColumns)),
                (1, const MemoryInfo()),
              ]),
            ),
        ];
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: padding.copyWith(bottom: compact && desktop ? 8 : gap),
                child: Column(spacing: gap, children: rows),
              ),
            ),
            SliverLayoutBuilder(
              builder: (context, viewport) {
                final remaining =
                    viewport.viewportMainAxisExtent -
                    viewport.precedingScrollExtent -
                    padding.bottom;
                final tablesFit = columns == 4 && remaining >= tablesHeight;
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: padding.copyWith(top: 0),
                    child: sized(
                      columns == 2
                          ? summaryHeight
                          : math.max(summaryHeight, remaining),
                      tablesFit ? _DashboardDetails(wide: wide) : summaries,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _DashboardDetails extends StatelessWidget {
  const _DashboardDetails({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: wide ? 38 : 20,
      children: const [
        Expanded(
          flex: 58,
          child: RepaintBoundary(child: ConnectionsTableCard()),
        ),
        RotatedBox(quarterTurns: 1, child: Divider(height: 0)),
        Expanded(flex: 42, child: RepaintBoundary(child: ProxyGroupsCard())),
      ],
    );
  }
}

class _MobileDashboard extends ConsumerWidget {
  const _MobileDashboard({
    required this.platform,
    required this.gap,
    required this.editing,
    required this.cardKeyOf,
    required this.onDone,
  });

  final SupportPlatform platform;
  final double gap;
  final bool editing;
  final GlobalKey Function(DashboardWidget widget) cardKeyOf;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(
      dashboardStateProvider.select((state) => state.dashboardWidgets),
    );
    final top = context.contentTopPadding;
    final bottom = 16 + context.bottomInset;
    return CustomScrollView(
      // A viewport per card lays them all out and holds the scroll end still.
      scrollCacheExtent: editing
          ? ScrollCacheExtent.viewport(DashboardWidget.values.length.toDouble())
          : null,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final side = dashboardMobileSideOf(constraints.crossAxisExtent);
            final widgets = [
              for (final widget in saved)
                if (widget.platforms.contains(platform)) widget,
            ];
            if (editing) {
              return DashboardEditor(
                platform: platform,
                widgets: widgets,
                cardKeyOf: cardKeyOf,
                padding: EdgeInsets.fromLTRB(side, top, side, bottom),
                gap: gap,
                onDone: onDone,
              );
            }
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(side, top, side, bottom),
              // A lazy list estimates the cards it has not laid out from the
              // ones it has; cards this uneven move the scroll end as it goes.
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    UpdateStatusSlot(gap: gap),
                    Column(
                      spacing: gap,
                      children: [
                        for (final widget in widgets)
                          RepaintBoundary(
                            key: cardKeyOf(widget),
                            child: widget.card,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
