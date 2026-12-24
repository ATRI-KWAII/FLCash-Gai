import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'desktop_proxy_row.dart';

void selectGroupProxy(
  WidgetRef ref, {
  required String groupName,
  required GroupType groupType,
  required String proxyName,
}) {
  final isComputedSelected = groupType.isComputedSelected;
  if (isComputedSelected || groupType == GroupType.Selector) {
    final currentProxyName = ref.read(proxyNameProvider(groupName));
    final nextProxyName = switch (isComputedSelected) {
      true => currentProxyName == proxyName ? '' : proxyName,
      false => proxyName,
    };
    ref
        .read(proxiesActionProvider.notifier)
        .changeProxyDebounce(groupName, nextProxyName);
    return;
  }
  dialogs.showBanner(
    currentAppLocalizations.notSelectedTip,
    level: BannerLevel.warning,
  );
}

/// Built-ins and groups have no definition, and a custom profile's own proxies
/// are the local proxies already.
bool _isAddableToLocal(Proxy proxy, {required bool isCustomProfile}) {
  return (proxy.providerName != null || !isCustomProfile) &&
      !reservedCustomProxyNames.contains(proxy.name) &&
      GroupTypeExtension.getGroupType(proxy.type) == null;
}

class ProxyCard extends ConsumerWidget {
  final String groupName;
  final Proxy proxy;
  final GroupType groupType;
  final ProxyCardType type;
  final String? testUrl;
  final bool desktop;

  const ProxyCard({
    super.key,
    required this.groupName,
    required this.testUrl,
    required this.proxy,
    required this.groupType,
    required this.type,
    this.desktop = false,
  });

  Measure get measure => globalState.measure;

  Widget _buildProxyNameText(BuildContext context) {
    if (type == ProxyCardType.compact) {
      return SizedBox(
        height: measure.textHeight(AppTextStyle.subheadline) * 1,
        child: EmojiText(
          proxy.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
      );
    } else {
      return SizedBox(
        height: measure.textHeight(AppTextStyle.subheadline) * 2,
        child: EmojiText(
          proxy.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
      );
    }
  }

  void _handleSelect(WidgetRef ref) {
    selectGroupProxy(
      ref,
      groupName: groupName,
      groupType: groupType,
      proxyName: proxy.name,
    );
  }

  void _handleAddToLocalProxies(WidgetRef ref) {
    final proxiesAction = ref.read(proxiesActionProvider.notifier);
    globalState.safeRun(() => proxiesAction.addToLocalProxies(proxy.name));
  }

  List<PopupMenuItem> _menuItems(
    BuildContext context,
    WidgetRef ref, {
    required bool inUse,
    required bool pinned,
    required bool addable,
  }) {
    final appLocalizations = context.appLocalizations;
    return [
      if (groupType == GroupType.Selector)
        PopupMenuItem(
          glyph: AppGlyphs.checkCircle,
          label: appLocalizations.select,
          checked: inUse,
          onPressed: () => _handleSelect(ref),
        )
      else if (groupType.isComputedSelected)
        PopupMenuItem(
          glyph: AppGlyphs.pin,
          label: appLocalizations.preferred,
          checked: pinned,
          onPressed: () => _handleSelect(ref),
        ),
      if (addable)
        PopupMenuItem(
          glyph: AppGlyphs.listAdd,
          label: appLocalizations.addToLocalProxies,
          onPressed: () => _handleAddToLocalProxies(ref),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inUse = ref.watch(
      selectedProxyNameProvider(groupName).select((name) => name == proxy.name),
    );
    final pinned =
        groupType.isComputedSelected &&
        ref.watch(
          proxyNameProvider(groupName).select((name) => name == proxy.name),
        );
    final isCustomProfile = ref.watch(
      currentProfileProvider.select(
        (profile) => profile?.type == ProfileType.custom,
      ),
    );
    void select() => _handleSelect(ref);
    return ContextMenuRegion(
      menuItems: _menuItems(
        context,
        ref,
        inUse: inUse,
        pinned: pinned,
        addable: _isAddableToLocal(proxy, isCustomProfile: isCustomProfile),
      ),
      child: desktop
          ? _DesktopProxyRow(
              proxy: proxy,
              testUrl: testUrl,
              inUse: inUse,
              pinned: pinned,
              onPressed: select,
            )
          : _buildCard(context, inUse, pinned, select),
    );
  }

  Widget _buildCard(
    BuildContext context,
    bool inUse,
    bool pinned,
    VoidCallback onPressed,
  ) {
    final measure = globalState.measure;
    final isLoose = type == ProxyCardType.loose;
    final delayText = _DelayText(
      proxy: proxy,
      testUrl: testUrl,
      alignment: isLoose ? Alignment.centerLeft : Alignment.centerRight,
    );
    final proxyNameText = _buildProxyNameText(context);
    final typeStyle = AppTextStyle.footnote
        .of(context)
        .copyWith(
          overflow: TextOverflow.ellipsis,
          color: context.colorScheme.onSurface.opacity80,
        );
    final details = isLoose
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: measure.textHeight(AppTextStyle.footnote),
                child: _ProxyDesc(proxy: proxy, style: typeStyle),
              ),
              const SizedBox(height: 6),
              delayText,
            ],
          )
        : SizedBox(
            height: measure.textHeight(AppTextStyle.footnote),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  flex: 1,
                  child: TooltipText(
                    text: Text(proxy.type, maxLines: 1, style: typeStyle),
                  ),
                ),
                delayText,
              ],
            ),
          );
    return Card(
      radius: AppCorner.lg,
      enterActionsOnRight: true,
      key: key,
      onPressed: onPressed,
      isSelected: inUse,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Expanded(child: proxyNameText),
              if (pinned)
                SelectionBadge(glyph: Glyphs.pin, tonal: !inUse)
              else if (inUse)
                const SelectionBadge(),
            ],
          ),
          const SizedBox(height: 8),
          details,
        ],
      ),
    );
  }
}

class _ProxyDesc extends ConsumerWidget {
  const _ProxyDesc({required this.proxy, required this.style});

  final Proxy proxy;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGroup = GroupType.values.any((type) => type.name == proxy.type);
    final nodeName = isGroup
        ? ref.watch(
            realSelectedProxyStateProvider(
              proxy.name,
            ).select((state) => state.proxyName),
          )
        : proxy.name;
    return EmojiText(
      nodeName == proxy.name ? proxy.type : '${proxy.type}($nodeName)',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _DelayText extends ConsumerStatefulWidget {
  const _DelayText({
    required this.proxy,
    required this.testUrl,
    this.alignment = AlignmentDirectional.centerEnd,
    this.desktop = false,
  });

  final Proxy proxy;
  final String? testUrl;
  final AlignmentGeometry alignment;
  final bool desktop;

  @override
  ConsumerState<_DelayText> createState() => _DelayTextState();
}

class _DelayTextState extends ConsumerState<_DelayText> {
  final FocusNode _focusNode = SkipTraversalFocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final isFocused = _focusNode.hasPrimaryFocus;
    if (isFocused == _isFocused) {
      return;
    }
    setState(() {
      _isFocused = isFocused;
    });
  }

  void _handleTestCurrentDelay() {
    ref
        .read(proxiesActionProvider.notifier)
        .proxyDelayTest(widget.proxy, widget.testUrl);
  }

  Widget _withFocusRing(BuildContext context, Widget child) {
    if (!_isFocused) {
      return child;
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -2,
          right: -3,
          bottom: -2,
          left: -3,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: AppShape.xs.copyWith(
                  side: focusRingSide(context.colorScheme),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final measure = globalState.measure;
    final delay = ref.watch(
      delayProvider(proxyName: widget.proxy.name, testUrl: widget.testUrl),
    );
    final phase = ref.watch(
      delayTestPhaseProvider(
        proxyName: widget.proxy.name,
        testUrl: widget.testUrl,
      ),
    );
    final desktop = widget.desktop;
    final labels = context.appLocalizations;
    final style = desktop ? AppTextStyle.footnote : AppTextStyle.caption2;
    final size = measure.textHeight(style);
    final result = switch (delay) {
      _ when phase != null => null,
      null => null,
      > 0 => '$delay ms',
      final int value => delayFailureText(value, labels),
    };
    final colors = context.colorScheme;
    final delayColor = colors.delayColor(delay);
    final indicator = result == null
        ? switch (phase) {
            DelayTestPhase.running => ActivityIndicator(size: size),
            DelayTestPhase.queued => GlyphIcon(
              AppGlyphs.clock,
              size: size,
              color: desktop
                  ? context.colorScheme.onSurfaceVariant
                  : context.colorScheme.onSurfaceVariant.opacity38,
            ),
            null => GlyphIcon(AppGlyphs.bolt, size: size),
          }
        : Text(
            result,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style
                .of(context, emphasized: !desktop)
                .toTabular
                .copyWith(
                  color: desktop && delayColor == colors.success
                      ? colors.secondary
                      : delayColor,
                ),
          );
    void activate() {
      if (phase == null) _handleTestCurrentDelay();
    }

    final Widget content;
    if (desktop) {
      final status = switch (phase) {
        DelayTestPhase.running => labels.delayRunning,
        DelayTestPhase.queued => labels.delayQueued,
        null => result ?? labels.servicePending,
      };
      content = Semantics(
        container: true,
        button: true,
        enabled: phase == null,
        label: labels.delayTest,
        value: status,
        onTap: phase == null ? activate : null,
        excludeSemantics: true,
        child: HoverTooltip(
          message: phase == null ? labels.delayTest : status,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: activate,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 36),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                alignment: widget.alignment,
                child: _withFocusRing(context, indicator),
              ),
            ),
          ),
        ),
      );
    } else {
      final button = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: activate,
        child: indicator,
      );
      content = SizedBox(
        height: size,
        child: FadeBox(
          alignment: widget.alignment,
          child: result == null
              ? KeyedSubtree(
                  key: ValueKey('pending-${phase?.name ?? 'idle'}'),
                  child: SizedBox.square(
                    dimension: size,
                    child: _withFocusRing(
                      context,
                      phase == null
                          ? HoverTooltip(
                              message: labels.delayTest,
                              child: button,
                            )
                          : indicator,
                    ),
                  ),
                )
              : KeyedSubtree(
                  key: ValueKey('result-$result'),
                  child: _withFocusRing(context, button),
                ),
        ),
      );
    }
    return Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            activate();
            return null;
          },
        ),
        if (desktop)
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              activate();
              return null;
            },
          ),
      },
      child: Focus(focusNode: _focusNode, child: content),
    );
  }
}
