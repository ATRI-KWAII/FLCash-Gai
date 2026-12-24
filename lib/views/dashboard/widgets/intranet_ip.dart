import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

import 'card.dart';
import 'overview_item.dart';

Future<void> copyToClipboard(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    dialogs.showBanner(
      context.appLocalizations.copySuccess,
      level: BannerLevel.success,
    );
  }
}

typedef _LanRowMetrics = ({
  EdgeInsets padding,
  double titleStart,
  double radius,
  double icon,
});

class IntranetIpCard extends ConsumerWidget {
  const IntranetIpCard({super.key, this.overview = false});

  final bool overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    final scale = DashboardDensityScope.scaleOf(context);
    final mobile = !density.isDesktop;
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final localIp = ref.watch(localIpProvider);
    final allowLan = ref.watch(
      patchClashConfigProvider.select((state) => state.allowLan),
    );
    final port = ref.watch(
      patchClashConfigProvider.select((state) => state.mixedPort),
    );
    final hideIp = ref.watch(
      appSettingProvider.select((state) => state.hideIp),
    );
    final address = localIp == null || localIp.isEmpty
        ? null
        : allowLan
        ? '$localIp:$port'
        : localIp;
    final copy = DashboardIconButton(
      glyph: AppGlyphs.copy,
      tooltip: appLocalizations.copy,
      onPressed: address == null
          ? null
          : () => copyToClipboard(context, address),
    );
    void change(bool value) => ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(allowLan: value));
    Widget value(TextStyle style) => switch (localIp) {
      null => SkeletonText(width: 120, style: style),
      '' => Text(
        appLocalizations.noNetwork,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(color: colorScheme.onSurfaceVariant),
      ),
      final ip => DashboardFitText(hideIp ? '*****' : ip, style: style),
    };
    final lanStatus = allowLan
        ? appLocalizations.portValue(port)
        : appLocalizations.disabled;
    if (overview) {
      return OverviewItem(
        glyph: AppGlyphs.devices,
        title: appLocalizations.intranetIP,
        actions: [
          copy,
          const SizedBox(width: 8),
          Tooltip(
            message: '${appLocalizations.allowLan} · $lanStatus',
            child: Row(
              spacing: 6,
              children: [
                GlyphIcon(
                  allowLan ? AppGlyphs.wifi : AppGlyphs.wifiOff,
                  color: colorScheme.onSurfaceVariant,
                  size: 16,
                ),
                SizedBox(
                  height: 24,
                  child: FittedBox(
                    child: DashboardSwitch(
                      value: allowLan,
                      onChanged: change,
                      semanticLabel: appLocalizations.allowLan,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        child: value(OverviewItem.valueStyle(context)),
      );
    }
    final figure = mobile
        ? (style: AppTextStyle.title1, top: 12.0)
        : density.isCompact
        ? (style: AppTextStyle.title2, top: 8.0)
        : (style: AppTextStyle.title2, top: 10.0);
    final _LanRowMetrics row = density.isCompact
        ? (
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            titleStart: 12,
            radius: 16,
            icon: 32,
          )
        : (
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            titleStart: 14,
            radius: 20,
            icon: 38,
          );
    final style = DashboardText.figure(
      context,
      figure.style,
    ).copyWith(letterSpacing: 0);
    return DashboardCard(
      semanticLabel: appLocalizations.intranetIP,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: mobile ? MainAxisSize.min : MainAxisSize.max,
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.devices,
            title: appLocalizations.intranetIP,
            trailing: [
              Transform.translate(offset: const Offset(8, 0), child: copy),
            ],
          ),
          SizedBox(height: figure.top),
          SizedBox(
            height: figure.style.leading * scale,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: value(style),
            ),
          ),
          if (mobile) const SizedBox(height: 14) else const Spacer(),
          LayoutBuilder(
            builder: (context, constraints) {
              final title = appLocalizations.allowLan;
              final showIcon = DashboardSwitchRow.iconFits(
                context,
                width: constraints.maxWidth,
                iconSize: row.icon,
                padding: row.padding,
                titles: [title],
              );
              return DashboardSwitchRow(
                glyph: AppGlyphs.wifi,
                title: title,
                subtitle: lanStatus,
                value: allowLan,
                iconSize: row.icon,
                padding: showIcon
                    ? row.padding
                    : row.padding.copyWith(left: row.titleStart),
                radius: row.radius,
                showIcon: showIcon,
                onTap: () => change(!allowLan),
                onChanged: change,
              );
            },
          ),
        ],
      ),
    );
  }
}
