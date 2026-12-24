import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:flutter/widgets.dart';

import 'intranet_ip.dart';
import 'memory_info.dart';
import 'profiles.dart';
import 'service_status.dart';

class DashboardOverview extends StatelessWidget {
  const DashboardOverview({super.key, this.serviceColumns = 2});

  final int serviceColumns;

  static const _rowHeight = 80.0;

  @override
  Widget build(BuildContext context) {
    final scale = DashboardDensityScope.scaleOf(context);
    final items = [
      const IntranetIpCard(overview: true),
      const ProfilesCard(overview: true),
      ServiceStatusCard(overview: true, columns: serviceColumns),
      const MemoryInfo(overview: true),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / scale;
        final columns = dashboardColumnsOf(width);
        final inset = width / columns >= 260 ? 24.0 : 12.0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(height: 0),
            for (var row = 0; row < items.length; row += columns) ...[
              SizedBox(
                height: _rowHeight * scale,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 16 * scale),
                          child: const RotatedBox(
                            quarterTurns: 1,
                            child: Divider(height: 0),
                          ),
                        ),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: col == 0 ? 0 : inset,
                            end: col == columns - 1 ? 0 : inset,
                          ),
                          child: RepaintBoundary(child: items[row + col]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 0),
            ],
          ],
        );
      },
    );
  }
}
