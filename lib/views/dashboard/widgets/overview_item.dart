import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:flutter/widgets.dart';

class OverviewItem extends StatelessWidget {
  const OverviewItem({
    super.key,
    required this.glyph,
    required this.title,
    this.onPressed,
    this.actions = const [],
    required this.child,
  });

  final Glyph glyph;
  final String title;
  final VoidCallback? onPressed;
  final List<Widget> actions;
  final Widget child;

  static TextStyle valueStyle(BuildContext context) =>
      AppTextStyle.headline.of(context).toTabular;

  @override
  Widget build(BuildContext context) {
    final scale = DashboardDensityScope.scaleOf(context);
    final label = DashboardText.label(context);
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 32 * scale,
          child: Row(
            children: [
              GlyphIcon(glyph, size: 16, color: label.color),
              const SizedBox(width: 6),
              Expanded(
                child: TooltipText(
                  text: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: label,
                  ),
                ),
              ),
              ...actions,
            ],
          ),
        ),
        SizedBox(
          height: 26 * scale,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: child,
          ),
        ),
      ],
    );
    if (onPressed == null) return content;
    return PressSurface(
      fill: Colors.transparent,
      shape: AppShape.md,
      onPressed: onPressed,
      childFills: true,
      child: content,
    );
  }
}
