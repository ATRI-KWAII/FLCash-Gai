import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const proxyGridSpacing = 8.0;

const desktopProxyColumnGap = 48.0;

double _rowScale(BuildContext context) =>
    max(1.0, MediaQuery.textScalerOf(context).scale(20) / 20);

int desktopProxyColumns(
  BuildContext context,
  double width,
  ProxiesLayout layout,
) {
  final minWidth = switch (layout) {
    ProxiesLayout.tight => 340,
    ProxiesLayout.standard => 400,
    ProxiesLayout.loose => 480,
  };
  return width >= 2 * minWidth * _rowScale(context) + desktopProxyColumnGap
      ? 2
      : 1;
}

class DesktopGroupSummary extends ConsumerWidget {
  const DesktopGroupSummary({super.key, required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedProxyNameProvider(group.name));
    final secondary = AppTextStyle.subheadline
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    return Row(
      spacing: 16,
      children: [
        Expanded(
          child: Row(
            spacing: 12,
            children: [
              Flexible(
                child: HoverTooltip(
                  message: group.name,
                  child: EmojiText(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.title3
                        .of(context, emphasized: true)
                        .asPageTitle(context),
                  ),
                ),
              ),
              Text('${group.all.length}', style: secondary.toTabular),
            ],
          ),
        ),
        if (selected != null && selected.isNotEmpty)
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: HoverTooltip(
                message: selected,
                child: EmojiText(
                  '${context.appLocalizations.currentProxy}  $selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: secondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

double get listHeaderHeight {
  final measure = globalState.measure;
  return 20 +
      measure.textHeight(AppTextStyle.callout) +
      2 +
      measure.textHeight(AppTextStyle.caption1) +
      2;
}

double getItemHeight(ProxyCardType proxyCardType) {
  final measure = globalState.measure;
  final baseHeight =
      16 +
      measure.textHeight(AppTextStyle.subheadline) * 2 +
      measure.textHeight(AppTextStyle.footnote) +
      8 +
      4;
  return switch (proxyCardType) {
    ProxyCardType.loose =>
      baseHeight + measure.textHeight(AppTextStyle.caption2) + 6,
    ProxyCardType.standard => baseHeight,
    ProxyCardType.compact =>
      baseHeight - measure.textHeight(AppTextStyle.subheadline),
  };
}

double getProxyItemHeight(
  BuildContext context,
  ProxyCardType proxyCardType, {
  required bool desktop,
}) {
  if (!desktop) return getItemHeight(proxyCardType);
  final height = switch (proxyCardType) {
    ProxyCardType.compact => 52,
    ProxyCardType.standard => 64,
    ProxyCardType.loose => 76,
  };
  return height * _rowScale(context);
}

double getRowExtent(ProxyCardType proxyCardType) =>
    getItemHeight(proxyCardType) + proxyGridSpacing;

double getProxyRowExtent(
  BuildContext context,
  ProxyCardType proxyCardType, {
  required bool desktop,
}) => desktop
    ? getProxyItemHeight(context, proxyCardType, desktop: true)
    : getRowExtent(proxyCardType);

class GroupOffsets {
  const GroupOffsets(this.groups, this.offsets);

  static const empty = GroupOffsets(<Group>[], <double>[]);

  final List<Group> groups;
  final List<double> offsets;

  bool get isEmpty => offsets.isEmpty;

  double offsetOf(String groupName) {
    final index = groups.indexWhere((group) => group.name == groupName);
    if (index < 0 || index >= offsets.length) {
      return 0;
    }
    return offsets[index];
  }
}

double? selectedRowOffset({
  required List<Proxy> proxies,
  required String? selectedProxyName,
  required int columns,
  required double rowExtent,
}) {
  final index = proxies.indexWhere((proxy) => proxy.name == selectedProxyName);
  if (index < 0) {
    return null;
  }
  return (index ~/ columns) * rowExtent;
}

void animateScrollTo(
  ScrollController controller,
  double offset, {
  bool animate = true,
}) {
  if (!controller.hasClients) {
    return;
  }
  final position = controller.position;
  final target = offset.clamp(
    position.minScrollExtent,
    position.maxScrollExtent,
  );
  if (!animate) {
    controller.jumpTo(target);
    return;
  }
  controller.animateTo(
    target,
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
  );
}
