import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

const _tabPadding = 16.0;
const _desktopTabLimit = 256.0;

/// A tab's width comes from its label, so the strip can scroll to a group
/// it has not built.
class GroupTabs extends StatefulWidget {
  const GroupTabs({
    super.key,
    required this.controller,
    required this.groups,
    this.desktop = false,
    this.onSelected,
  });

  final TabController controller;
  final List<Group> groups;
  final bool desktop;
  final ValueChanged<int>? onSelected;

  @override
  State<GroupTabs> createState() => _GroupTabsState();
}

class _GroupTabsState extends State<GroupTabs> {
  static const _fadeExtent = 24.0;

  // A sheet's controller would hand the strip's drags to the sheet.
  final _scrollController = ScrollController();
  final _hasMore = ValueNotifier(false);
  final _fade = ValueNotifier(0.0);
  late final _selected = ValueNotifier(widget.controller.index);
  _TabExtents? _extents;

  double get _stripInset => widget.desktop ? 0 : 16;

  @override
  void initState() {
    super.initState();
    _follow(widget.controller);
  }

  @override
  void didUpdateWidget(GroupTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.animation?.removeListener(_handleAnimation);
      _follow(widget.controller);
    }
  }

  @override
  void dispose() {
    widget.controller.animation?.removeListener(_handleAnimation);
    _scrollController.dispose();
    _hasMore.dispose();
    _fade.dispose();
    _selected.dispose();
    super.dispose();
  }

  void _follow(TabController controller) {
    _selected.value = controller.index;
    controller.animation!.addListener(_handleAnimation);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: true));
  }

  // A tap animates across every tab between; only a swipe's passes count.
  void _handleAnimation() {
    final controller = widget.controller;
    final index = controller.indexIsChanging
        ? controller.index
        : controller.animation!.value.round();
    if (index == _selected.value) {
      return;
    }
    _selected.value = index;
    _reveal();
  }

  void _reveal({bool jump = false}) {
    final extents = _extents;
    if (!mounted || extents == null || !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    final index = _selected.value;
    if (!position.hasContentDimensions ||
        index < 0 ||
        index >= extents.widths.length) {
      return;
    }
    final center =
        _stripInset + extents.starts[index] + extents.widths[index] / 2;
    final target = (center - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (jump || (widget.desktop && context.disableAnimations)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: commonDuration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _select(int index) {
    if (widget.onSelected case final onSelected?) {
      onSelected(index);
      return;
    }
    final controller = widget.controller;
    controller.animateTo(
      index,
      duration: widget.desktop
          ? context.motionDuration(controller.animationDuration)
          : null,
    );
  }

  bool _handleMetrics(ScrollMetrics metrics, {bool resized = false}) {
    _fade.value = (metrics.extentAfter / _fadeExtent).clamp(0.0, 1.0);
    final hasMore = metrics.maxScrollExtent > 0;
    if (hasMore != _hasMore.value || (widget.desktop && resized)) {
      _hasMore.value = hasMore;
      // The more button narrows the tabs it overflows.
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: true));
    }
    return false;
  }

  Shader _buildEdgeFade(Rect bounds, double fade) {
    return LinearGradient(
      begin: AlignmentDirectional.centerStart,
      end: AlignmentDirectional.centerEnd,
      colors: [
        Colors.black,
        Colors.black.withValues(alpha: 1 - fade),
      ],
      stops: [max(0.0, 1 - _fadeExtent / bounds.width), 1],
    ).createShader(bounds, textDirection: Directionality.of(context));
  }

  Widget _buildMoreButton() {
    return TonalButtonTheme(
      size: TonalButtonSize.section,
      child: ElasticPress(
        child: PopupAnchor(
          targetBuilder: (open) => IconButton(
            tooltip: context.appLocalizations.proxyGroup,
            onPressed: open,
            icon: const GlyphIcon(AppGlyphs.chevronDown),
          ),
          popupBuilder: (_) => PopupMenu(
            maxVisibleItems: 7,
            items: [
              for (final (index, group) in widget.groups.indexed)
                PopupMenuItem(
                  label: group.name,
                  checked: index == widget.controller.index,
                  onPressed: () {
                    if (!mounted) return;
                    final current = widget.groups.indexWhere(
                      (item) => item.name == group.name,
                    );
                    if (current >= 0) _select(current);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabs(_TabExtents extents, bool hasMore) {
    final groups = widget.groups;
    final last = groups.length - 1;
    return ListView.custom(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsetsDirectional.only(
        start: _stripInset,
        end: hasMore ? 0 : _stripInset,
      ),
      itemExtentBuilder: (index, _) => index < extents.widths.length
          ? extents.widths[index] + (index < last ? extents.spacing : 0)
          : null,
      childrenDelegate: _TabsDelegate(
        (_, index) => Padding(
          padding: EdgeInsetsDirectional.only(
            end: index < last ? extents.spacing : 0,
          ),
          child: _GroupTab(
            name: groups[index].name,
            index: index,
            desktop: widget.desktop,
            showTooltip: extents.widths[index] == _desktopTabLimit,
            selected: _selected,
            onPressed: () => _select(index),
          ),
        ),
        childCount: groups.length,
        extent: extents.total,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final extents = _extents = _TabExtents.of(context, widget, _extents);
    return Container(
      height: widget.desktop ? 50.ap(context) : TonalButtonSize.section.button,
      decoration: widget.desktop
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: context.colorScheme.outlineVariant),
              ),
            )
          : null,
      child: ValueListenableBuilder(
        valueListenable: _hasMore,
        builder: (_, hasMore, moreButton) {
          return Row(
            children: [
              Expanded(
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (notification) =>
                      _handleMetrics(notification.metrics, resized: true),
                  child: NotificationListener<ScrollUpdateNotification>(
                    onNotification: (notification) =>
                        _handleMetrics(notification.metrics),
                    child: ValueListenableBuilder(
                      valueListenable: _fade,
                      builder: (_, fade, child) => ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) =>
                            _buildEdgeFade(bounds, fade),
                        child: child,
                      ),
                      child: _buildTabs(extents, hasMore),
                    ),
                  ),
                ),
              ),
              if (hasMore)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: 8,
                    end: _stripInset,
                  ),
                  child: moreButton,
                ),
            ],
          );
        },
        child: _buildMoreButton(),
      ),
    );
  }
}

class _TabExtents {
  _TabExtents._(this._key, this.widths, this.spacing)
    : starts = _startsOf(widths, spacing);

  final Object _key;
  final List<double> widths;
  final double spacing;
  final List<double> starts;

  double get total => widths.isEmpty ? 0 : starts.last + widths.last;

  static List<double> _startsOf(List<double> widths, double spacing) {
    final starts = <double>[];
    var start = 0.0;
    for (final width in widths) {
      starts.add(start);
      start += width + spacing;
    }
    return starts;
  }

  static _TabExtents of(
    BuildContext context,
    GroupTabs tabs,
    _TabExtents? previous,
  ) {
    final style = AppTextStyle.subheadline.of(context, emphasized: true);
    final minWidth = tabs.desktop ? 40.0 : Card.minimumOf(context).minWidth;
    final maxWidth = tabs.desktop ? _desktopTabLimit : double.infinity;
    final padding = tabs.desktop
        ? 0.0
        : Card.paddingOf(
            context,
            const EdgeInsets.symmetric(horizontal: _tabPadding),
          ).horizontal;
    final names = [for (final group in tabs.groups) group.name];
    final key = (
      _NamesKey(names),
      style,
      MediaQuery.boldTextOf(context),
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
      Localizations.maybeLocaleOf(context),
      minWidth,
      padding,
    );
    if (previous != null && previous._key == key) {
      return previous;
    }
    return _TabExtents._(key, [
      for (final name in names)
        (EmojiText.widthOf(context, name, style).ceilToDouble() + padding)
            .clamp(minWidth, maxWidth),
    ], tabs.desktop ? 32 : 8);
  }
}

/// Reports the strip's whole extent, which a list of varied extents would
/// otherwise extrapolate from the chips it has built.
class _TabsDelegate extends SliverChildBuilderDelegate {
  _TabsDelegate(
    super.builder, {
    required super.childCount,
    required this.extent,
  }) : super(addAutomaticKeepAlives: false);

  final double extent;

  @override
  double? estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => extent;
}

class _NamesKey {
  const _NamesKey(this.names);

  final List<String> names;

  @override
  bool operator ==(Object other) =>
      other is _NamesKey && stringListEquality.equals(names, other.names);

  @override
  int get hashCode => stringListEquality.hash(names);
}

/// Rebuilds only when it gains or loses the selection, so a swipe across
/// hundreds of groups rebuilds two tabs per step instead of the strip.
class _GroupTab extends StatefulWidget {
  const _GroupTab({
    required this.name,
    required this.index,
    required this.desktop,
    required this.showTooltip,
    required this.selected,
    required this.onPressed,
  });

  final String name;
  final int index;
  final bool desktop;
  final bool showTooltip;
  final ValueListenable<int> selected;
  final VoidCallback onPressed;

  @override
  State<_GroupTab> createState() => _GroupTabState();
}

class _GroupTabState extends State<_GroupTab> {
  late bool _isSelected;

  @override
  void initState() {
    super.initState();
    _isSelected = widget.selected.value == widget.index;
    widget.selected.addListener(_handleSelected);
  }

  @override
  void didUpdateWidget(_GroupTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      oldWidget.selected.removeListener(_handleSelected);
      widget.selected.addListener(_handleSelected);
    }
    _isSelected = widget.selected.value == widget.index;
  }

  @override
  void dispose() {
    widget.selected.removeListener(_handleSelected);
    super.dispose();
  }

  void _handleSelected() {
    final isSelected = widget.selected.value == widget.index;
    if (isSelected != _isSelected) {
      setState(() => _isSelected = isSelected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _isSelected;
    final colorScheme = context.colorScheme;
    if (widget.desktop) {
      final label = EmojiText(
        widget.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.subheadline
            .of(context, emphasized: selected)
            .copyWith(
              color: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          border: selected
              ? Border(bottom: BorderSide(color: colorScheme.primary, width: 2))
              : null,
        ),
        child: PressSurface(
          fill: Colors.transparent,
          shape: AppShape.sm,
          minimum: const BoxConstraints(minHeight: 40),
          selected: selected,
          onPressed: widget.onPressed,
          child: widget.showTooltip
              ? Tooltip(
                  message: widget.name,
                  excludeFromSemantics: true,
                  child: label,
                )
              : label,
        ),
      );
    }
    return Card(
      isSelected: selected,
      fillsSelection: true,
      shape: AppShape.full,
      padding: const EdgeInsets.symmetric(horizontal: _tabPadding),
      onPressed: widget.onPressed,
      child: AnimatedDefaultTextStyle(
        duration: midDuration,
        style: AppTextStyle.subheadline
            .of(context, emphasized: true)
            .copyWith(
              color: selected
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
            ),
        child: EmojiText(widget.name, maxLines: 1),
      ),
    );
  }
}
