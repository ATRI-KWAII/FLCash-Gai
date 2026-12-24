import 'dart:math' show max;

import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

class DashboardDetailHeader extends StatelessWidget {
  const DashboardDetailHeader({
    super.key,
    required this.title,
    required this.count,
    this.countLabel,
    required this.onPressed,
    this.actions,
  });

  static const height = 40.0;
  static const preferredRowHeight = 38.0;

  static double rowHeight(double available, double scale) {
    final rows = max(1, (available / (preferredRowHeight * scale)).round());
    return max(30 * scale, available / rows);
  }

  final String title;
  final int count;
  final String? countLabel;
  final VoidCallback? onPressed;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final scale = DashboardDensityScope.scaleOf(context);
    final total = dashboardCount(count);
    return Container(
      height: height * scale,
      decoration: BoxDecoration(
        border: Border(bottom: Divider.createBorderSide(context)),
      ),
      child: PressSurface(
        fill: Colors.transparent,
        shape: AppShape.sm,
        onPressed: onPressed,
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Row(
                spacing: 10,
                children: [
                  Flexible(
                    child: TooltipText(
                      text: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.title3
                            .of(context, emphasized: true)
                            .asPageTitle(context),
                      ),
                    ),
                  ),
                  HoverTooltip(
                    message: countLabel ?? '$count',
                    child: Text(
                      total,
                      semanticsLabel: countLabel ?? '$count',
                      style: DashboardText.label(context),
                    ),
                  ),
                ],
              ),
            ),
            ?actions,
            if (onPressed != null)
              GlyphIcon(
                AppGlyphs.chevronForward,
                size: 16 * scale,
                color: context.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
