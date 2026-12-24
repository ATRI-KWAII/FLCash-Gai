part of 'card.dart';

class _DesktopProxyRow extends StatelessWidget {
  const _DesktopProxyRow({
    required this.proxy,
    required this.testUrl,
    required this.inUse,
    required this.pinned,
    required this.onPressed,
  });

  final Proxy proxy;
  final String? testUrl;
  final bool inUse;
  final bool pinned;
  final VoidCallback onPressed;

  // Only retypeset an explicit flag. Names, hosts and provider names carry no
  // region guarantee, and the complete original name remains the selection key.
  static final _flag = RegExp(r'^\s*([\u{1F1E6}-\u{1F1FF}]{2})', unicode: true);

  static KeyEventResult _focusDelay(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowRight ||
        !node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final delay = node.descendants
        .whereType<SkipTraversalFocusNode>()
        .firstOrNull;
    if (delay == null) return KeyEventResult.ignored;
    delay.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final labels = context.appLocalizations;
    final scale = MediaQuery.textScalerOf(context).scale(20) / 20;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: PressSurface(
        selected: inUse,
        fill: inUse ? colors.surfaceContainerHigh : Colors.transparent,
        shape: AppShape.none,
        onPressed: onPressed,
        onKeyEvent: _focusDelay,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
          child: WidthBuilder(
            builder: (context, width) => Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Row(
                    spacing: 10,
                    children: [
                      Flexible(child: _label(context, scale)),
                      if (inUse)
                        _mark(context, AppGlyphs.check, labels.currentProxy),
                      if (pinned)
                        _mark(context, AppGlyphs.pin, labels.preferred),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width * 0.32),
                  child: _DelayText(
                    proxy: proxy,
                    testUrl: testUrl,
                    desktop: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mark(BuildContext context, Glyph glyph, String label) => HoverTooltip(
    message: label,
    child: Semantics(
      label: label,
      child: GlyphIcon(glyph, size: 17, color: context.colorScheme.primary),
    ),
  );

  Widget _label(BuildContext context, double scale) {
    final flag = _flag.firstMatch(proxy.name);
    final region = flag == null
        ? null
        : String.fromCharCodes(
            flag.group(1)!.runes.map((rune) => rune - 0x1F1E6 + 0x41),
          );
    final name = flag == null
        ? proxy.name
        : proxy.name.substring(flag.end).trimLeft();
    final colors = context.colorScheme;
    final style = AppTextStyle.title3.of(context).asPageTitle(context);
    final title = EmojiText(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(color: colors.onSurface),
    );
    final type = _ProxyDesc(
      proxy: proxy,
      style: AppTextStyle.footnote
          .of(context)
          .copyWith(color: colors.onSurfaceVariant),
    );
    return HoverTooltip(
      message: proxy.name,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          if (region != null)
            SizedBox(
              width: scale * 36,
              child: Text(
                region,
                maxLines: 1,
                style: style.copyWith(
                  fontStyle: FontStyle.italic,
                  color: inUse ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
          Flexible(
            child: WidthBuilder(
              builder: (_, width) {
                if (width < 208 * scale) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, type],
                  );
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 18,
                  children: [
                    Flexible(child: title),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width * 0.4),
                      child: type,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
