import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/shapes/shapes.dart';

import 'card.dart';
import 'current_outbound.dart';
import 'detail_header.dart';

const _stackedIcons = 4;

/// The proxies page stays mounted under the dashboard and filters by the same
/// query, so the sheet searches on its own and hands the page's query back.
Future<void> showProxiesSheet(BuildContext context, {String? groupName}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (groupName != null) {
    container
        .read(proxiesActionProvider.notifier)
        .updateCurrentGroupName(groupName);
  }
  final query = queryProvider(QueryTag.proxies);
  final pageQuery = container.read(query);
  container.read(query.notifier).value = '';
  await showSheet<void>(
    context: context,
    builder: (_) => const ProxiesView(picker: true),
  );
  container.read(query.notifier).value = pageQuery;
}

/// Drawn in the proportions of the proxies page's group header, always
/// filled: the icon style chosen there is that page's own, and the dashboard
/// would look bare without icons.
class _GroupIcon extends StatelessWidget {
  const _GroupIcon({
    required this.group,
    required this.size,
    required this.ring,
  });

  final Group group;
  final double size;
  final Color ring;

  static const _inset = 0.15;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final inset = size * _inset;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: DashboardColors.of(context).tone2,
        shape: AppShape.all(DashboardCorner.badge).copyWith(
          side: BorderSide(
            color: ring,
            width: 3,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
      ),
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(
            size: size - inset * 2,
            color: colorScheme.onSurfaceVariant,
          ),
          child: CommonTargetIcon(
            src: group.icon,
            fallback: GroupMonogram(group.name),
          ),
        ),
      ),
    );
  }
}

class _TimeoutChip extends ConsumerWidget {
  const _TimeoutChip({required this.groups});

  final List<Group> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var timedOut = 0;
    for (final group in groups) {
      final delay = ref.watch(
        delayProvider(proxyName: group.name, testUrl: group.testUrl),
      );
      if (delay != null && delay < 0) {
        timedOut++;
      }
    }
    if (timedOut == 0) {
      return const SizedBox.shrink();
    }
    return DashboardChip(
      label: context.appLocalizations.groupTimeoutCount(timedOut),
      tone: DashboardChipTone.warn,
    );
  }
}

(String, String?) _emptyTextsOf(
  BuildContext context, {
  required bool connected,
}) {
  final appLocalizations = context.appLocalizations;
  return connected
      ? (appLocalizations.nullTip(appLocalizations.proxyGroup), null)
      : (
          appLocalizations.memoryCoreNotRunning,
          appLocalizations.proxyGroupsAfterStart,
        );
}

class _GroupsEmpty extends ConsumerWidget {
  const _GroupsEmpty();

  static const _maxWidth = 260.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = context.colorScheme;
    final (title, subtitle) = _emptyTextsOf(
      context,
      connected: ref.watch(coreStatusProvider) == CoreStatus.connected,
    );
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ShapeBadge(
            shape: MaterialShapes.cookie9Sided,
            color: DashboardColors.of(context).tone,
            size: 64,
            child: GlyphIcon(
              AppGlyphs.layers,
              size: 26,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: content,
      ),
    );
  }
}

class ProxyGroupsCard extends ConsumerWidget {
  const ProxyGroupsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    if (!density.isDesktop) {
      return const ProxyGroupsSummaryCard();
    }
    final scale = DashboardDensityScope.scaleOf(context);
    final groups = ref.watch(visibleGroupsStateProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashboardDetailHeader(
          title: context.appLocalizations.proxyGroup,
          count: groups.length,
          countLabel: context.appLocalizations.groupCount(groups.length),
          onPressed: groups.isEmpty ? null : () => showProxiesSheet(context),
        ),
        Expanded(
          child: groups.isEmpty
              ? const Center(child: _GroupsEmptySummary())
              : LayoutBuilder(
                  builder: (_, constraints) => PrismListView(
                    primary: false,
                    padding: EdgeInsets.zero,
                    itemExtent: DashboardDetailHeader.rowHeight(
                      constraints.maxHeight,
                      scale,
                    ),
                    itemCount: groups.length,
                    itemBuilder: (context, index) => _GroupRow(groups[index]),
                  ),
                ),
        ),
      ],
    );
  }
}

typedef _FigureMetrics = ({AppTextStyle style, double icon});

_FigureMetrics _figureMetricsOf(DashboardDensity density) => density.isCompact
    ? (style: AppTextStyle.largeTitle, icon: 34)
    : (style: AppTextStyle.display, icon: 40);

class _GroupsHeader extends StatelessWidget {
  const _GroupsHeader({required this.groups});

  final List<Group> groups;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final mobile = !DashboardDensityScope.of(context).isDesktop;
    return DashboardCardHeader(
      glyph: AppGlyphs.layers,
      title: appLocalizations.proxyGroup,
      chevron: mobile && groups.isNotEmpty,
      leading: [_TimeoutChip(groups: groups)],
      trailing: [
        if (!mobile)
          Transform.translate(
            offset: const Offset(8, 0),
            child: DashboardIconButton(
              glyph: AppGlyphs.chevronForward,
              tooltip: appLocalizations.proxyGroup,
              onPressed: groups.isEmpty
                  ? null
                  : () => showProxiesSheet(context),
            ),
          ),
      ],
    );
  }
}

class _GroupsFigure extends StatelessWidget {
  const _GroupsFigure({required this.groups, required this.metrics});

  final List<Group> groups;
  final _FigureMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final count = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${groups.length}',
            style: DashboardText.figure(context, metrics.style),
          ),
          TextSpan(
            text: ' ${context.appLocalizations.groupCountUnit}',
            style: DashboardText.unit(context),
          ),
        ],
      ),
      maxLines: 1,
    );
    return DashboardCappedRow(
      start: count,
      end: _IconStack(
        groups: groups,
        size: metrics.icon,
        ring: DashboardColors.of(context).card,
      ),
    );
  }
}

class _IconStack extends StatelessWidget {
  const _IconStack({
    required this.groups,
    required this.size,
    required this.ring,
  });

  final List<Group> groups;
  final double size;
  final Color ring;

  static const _overlap = 8.0;

  @override
  Widget build(BuildContext context) {
    final shown = groups.take(_stackedIcons).toList();
    final rest = groups.length - shown.length;
    final count = shown.length + (rest > 0 ? 1 : 0);
    return SizedBox(
      width: count * size - (count - 1) * _overlap,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (index, group) in shown.indexed)
            PositionedDirectional(
              start: index * (size - _overlap),
              child: _GroupIcon(group: group, size: size, ring: ring),
            ),
          if (rest > 0)
            PositionedDirectional(
              start: shown.length * (size - _overlap),
              child: Container(
                width: size,
                height: size,
                decoration: ShapeDecoration(
                  color: DashboardColors.of(context).tone,
                  shape: AppShape.all(DashboardCorner.badge).copyWith(
                    side: BorderSide(
                      color: ring,
                      width: 3,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    '+$rest',
                    style: AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupRow extends ConsumerWidget {
  const _GroupRow(this.group);

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedProxyNameProvider(group.name)) ?? '';
    final scale = DashboardDensityScope.scaleOf(context);
    final style = AppTextStyle.footnote.of(context);
    final secondary = context.colorScheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: Divider.createBorderSide(context)),
      ),
      child: PressSurface(
        fill: Colors.transparent,
        shape: AppShape.sm,
        onPressed: () => showProxiesSheet(context, groupName: group.name),
        child: Row(
          spacing: 10,
          children: [
            RotatedBox(
              quarterTurns: 2,
              child: GlyphIcon(AppGlyphs.connections, size: 16 * scale),
            ),
            Expanded(child: _name(dashboardNodeLabel(ref, group.name), style)),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _name(
                  selected.isEmpty ? '—' : dashboardNodeLabel(ref, selected),
                  style.copyWith(color: secondary),
                ),
              ),
            ),
            SizedBox(width: 56 * scale, child: _GroupDelay(group)),
          ],
        ),
      ),
    );
  }

  Widget _name(String value, TextStyle style) => HoverTooltip(
    message: value,
    child: EmojiText(
      value,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

class _GroupDelay extends ConsumerWidget {
  const _GroupDelay(this.group);

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(
      delayTestPhaseProvider(proxyName: group.name, testUrl: group.testUrl),
    );
    final delay = ref.watch(
      delayProvider(proxyName: group.name, testUrl: group.testUrl),
    );
    final localizations = context.appLocalizations;
    final (label, color) = switch (delay) {
      _ when phase != null => (localizations.loading, null),
      null || 0 => ('—', null),
      > 0 => ('$delay ms', context.colorScheme.delayColor(delay)),
      final int value => (
        delayFailureText(value, localizations),
        context.colorScheme.error,
      ),
    };
    return TooltipText(
      text: Text(
        label,
        textAlign: TextAlign.end,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DashboardText.label(context, color: color),
      ),
    );
  }
}

/// The group count, for the phone and a desktop page too short for a list.
class ProxyGroupsSummaryCard extends ConsumerWidget {
  const ProxyGroupsSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final groups = ref.watch(visibleGroupsStateProvider).value;
    final density = DashboardDensityScope.of(context);
    final figure = _GroupsFigure(
      groups: groups,
      metrics: _figureMetricsOf(density),
    );
    if (density.isDesktop) {
      return DashboardCard(
        semanticLabel: appLocalizations.proxyGroup,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _GroupsHeader(groups: groups),
            const Spacer(),
            if (groups.isEmpty) const _GroupsEmptySummary() else figure,
            const Spacer(),
          ],
        ),
      );
    }
    return DashboardCard(
      semanticLabel: appLocalizations.proxyGroup,
      onTap: groups.isEmpty ? null : () => showProxiesSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupsHeader(groups: groups),
          const SizedBox(height: 12),
          if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: _GroupsEmpty(),
            )
          else
            figure,
        ],
      ),
    );
  }
}

class _GroupsEmptySummary extends ConsumerWidget {
  const _GroupsEmptySummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (title, subtitle) = _emptyTextsOf(
      context,
      connected: ref.watch(coreStatusProvider) == CoreStatus.connected,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.rowTitle(context),
        ),
        if (subtitle != null)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DashboardText.label(context),
          ),
      ],
    );
  }
}
