import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key, this.picker = false});

  /// Leaves the bar only its search and delay test, for picking a proxy from a
  /// sheet.
  final bool picker;

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();

  // The same instance on every build, so the bar changing with the current
  // group or its delay test leaves the page alone.
  late final _tabView = ProxiesTabView(key: _proxiesTabKey);
  late final _desktopTabView = ProxiesTabView(
    key: _proxiesTabKey,
    desktop: true,
  );

  void _updateStyle(
    ProxiesStyleProps Function(ProxiesStyleProps state) update,
  ) {
    ref.read(proxiesStyleSettingProvider.notifier).update(update);
  }

  List<PopupMenuItem> _buildMenuItems(
    BuildContext context,
    ProxiesStyleProps style,
  ) {
    final appLocalizations = context.appLocalizations;
    return [
      _optionsMenuItem(
        glyph: AppGlyphs.appsList,
        label: appLocalizations.style,
        section: const PopupMenuSection(),
        options: ProxiesType.values,
        value: style.type,
        textOf: (type) => type.label,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(type: type)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.sort,
        label: appLocalizations.sort,
        options: ProxiesSortType.values,
        value: style.sortType,
        textOf: (type) => switch (type) {
          ProxiesSortType.none => appLocalizations.defaultText,
          ProxiesSortType.delay => appLocalizations.delay,
          ProxiesSortType.name => appLocalizations.name,
        },
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(sortType: type)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.dashboard,
        label: appLocalizations.layout,
        options: ProxiesLayout.values,
        value: style.layout,
        textOf: (layout) => switch (layout) {
          ProxiesLayout.tight => appLocalizations.tight,
          ProxiesLayout.standard => appLocalizations.standard,
          ProxiesLayout.loose => appLocalizations.loose,
        },
        onSelected: (layout) =>
            _updateStyle((state) => state.copyWith(layout: layout)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.textSize,
        label: appLocalizations.size,
        options: ProxyCardType.values,
        value: style.cardType,
        textOf: (type) => type.label,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(cardType: type)),
      ),
      if (style.type == ProxiesType.list)
        _optionsMenuItem(
          glyph: AppGlyphs.iconTile,
          label: appLocalizations.iconStyle,
          options: ProxiesIconStyle.values,
          value: style.iconStyle,
          textOf: (iconStyle) => switch (iconStyle) {
            ProxiesIconStyle.filled => appLocalizations.iconStyleFilled,
            ProxiesIconStyle.plain => appLocalizations.iconStylePlain,
            ProxiesIconStyle.hidden => appLocalizations.iconStyleHidden,
          },
          onSelected: (iconStyle) =>
              _updateStyle((state) => state.copyWith(iconStyle: iconStyle)),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.eyeOff,
        label: appLocalizations.hideTimeoutProxies,
        checked: style.hideTimeoutProxies,
        section: const PopupMenuSection(),
        onPressed: () => _updateStyle(
          (state) =>
              state.copyWith(hideTimeoutProxies: !state.hideTimeoutProxies),
        ),
      ),
    ];
  }

  IconButtonData? _buildPrimaryAction(bool isTab, bool enabled) {
    if (!isTab) {
      return null;
    }
    final isDelayTesting = ref.watch(currentGroupDelayTestingProvider);
    return IconButtonData(
      glyph: AppGlyphs.bolt,
      onPressed: enabled
          ? () => _proxiesTabKey.currentState?.delayTestCurrentGroup()
          : null,
      tooltip: context.appLocalizations.delayTest,
      isLoading: isDelayTesting,
    );
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.proxies).notifier).value = value;
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(proxiesStyleSettingProvider);
    final isTab = style.type == ProxiesType.tab;
    final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
    final picker = widget.picker;
    final desktop =
        !picker && isDesktopPlatform && !ViewScope.isMobileOf(context);
    final hasNodes =
        !desktop ||
        !isTab ||
        ref.watch(
          proxiesTabStateProvider.select((state) {
            final current = state.currentGroupName;
            final group = current == null
                ? null
                : state.groups.getGroup(current);
            return (group ?? state.groups.firstOrNull)?.all.isNotEmpty ?? false;
          }),
        );
    final primaryAction = _buildPrimaryAction(isTab, hasNodes);
    final size = MediaQuery.sizeOf(context);
    final wide = desktop && size.width >= 1120;
    final showActions =
        wide && MediaQuery.textScalerOf(context).scale(16) <= 24;
    final labels = context.appLocalizations;
    final locate = isTab && !picker
        ? IconButtonData(
            glyph: AppGlyphs.locate,
            onPressed: hasNodes
                ? () => _proxiesTabKey.currentState?.scrollToGroupSelected()
                : null,
            tooltip: labels.scrollToSelected,
          )
        : null;
    final nextType = isTab ? ProxiesType.list : ProxiesType.tab;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 32 : 0,
        desktop && size.height >= 640 ? 16 : 0,
        wide ? 32 : 0,
        0,
      ),
      child: Scaffold(
        isLoading: isLoading,
        resizeToAvoidBottomInset: false,
        primaryAction: showActions ? null : primaryAction,
        searchActions: [?primaryAction],
        iconActions: [if (!showActions && locate != null) locate],
        actions: [
          if (showActions) ...[
            IconButton(
              icon: GlyphIcon(isTab ? AppGlyphs.appsList : AppGlyphs.dashboard),
              tooltip: nextType.label,
              onPressed: () =>
                  _updateStyle((state) => state.copyWith(type: nextType)),
            ),
            if (locate != null) AppBarActionButton(data: locate),
            if (primaryAction != null)
              Tooltip(
                message: labels.delayTest,
                child: TextButton.icon(
                  onPressed: primaryAction.isLoading
                      ? null
                      : primaryAction.onPressed,
                  icon: primaryAction.isLoading
                      ? const ActivityIndicator(size: 16)
                      : GlyphIcon(primaryAction.glyph),
                  label: Text(labels.delayTest),
                ),
              ),
          ],
        ],
        menuItems: picker ? const [] : _buildMenuItems(context, style),
        title: labels.proxies,
        titleWidget: desktop
            ? Text(
                labels.proxies,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.display.of(context).asPageTitle(context),
              )
            : null,
        searchState: AppBarSearchState(onSearch: _onSearch),
        body: switch (style.type) {
          ProxiesType.tab => desktop ? _desktopTabView : _tabView,
          ProxiesType.list => ProxiesListView(desktop: desktop),
        },
      ),
    );
  }
}

PopupMenuItem _optionsMenuItem<T>({
  required Glyph glyph,
  required String label,
  required List<T> options,
  required T value,
  required String Function(T option) textOf,
  required ValueSetter<T> onSelected,
  PopupMenuSection? section,
}) {
  return PopupMenuItem(
    glyph: glyph,
    label: label,
    section: section,
    subItems: [
      for (final option in options)
        PopupMenuItem(
          label: textOf(option),
          checked: option == value,
          onPressed: () => onSelected(option),
        ),
    ],
  );
}
