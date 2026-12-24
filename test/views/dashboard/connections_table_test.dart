import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/connection/requests.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:fl_clash/views/dns_queries.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_list.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import '../../helpers/host_scaffold.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

TrackerInfo _connection(
  int index, {
  required String network,
  int download = 0,
}) {
  return TrackerInfo(
    id: '$index',
    download: download,
    start: DateTime.utc(2026).add(Duration(seconds: index)),
    metadata: Metadata(network: network, host: 'host-$index.test'),
    chains: const ['Proxy'],
    rule: 'MATCH',
    rulePayload: '',
  );
}

TrackerInfo _request(String host, int download) {
  return TrackerInfo(
    id: host,
    download: download,
    start: DateTime.utc(2026),
    metadata: Metadata(network: 'tcp', host: host, destinationPort: '443'),
    chains: const ['DIRECT'],
    rule: 'MATCH',
    rulePayload: '',
  );
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(TestProfiles.new)],
    );
    globalState.container = container;
    container.listen(appSettingProvider, (_, _) {});
    final requests = container.read(requestsProvider.notifier);
    requests.value = FixedList<TrackerInfo>(500);
    requests.addRequest(_request('gamma.test', 10));
    requests.addRequest(_request('alpha.test', 30));
    requests.addRequest(_request('beta.test', 20));
  });

  tearDown(() => container.dispose());

  Future<void> pumpRequestsTable(WidgetTester tester) async {
    const size = Size(1220, 1024);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          child: DashboardView(platform: SupportPlatform.MacOS),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(ConnectionsTableCard),
        matching: find.text('Recent requests'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  double topOf(WidgetTester tester, String host) =>
      tester.getTopLeft(find.textContaining(host)).dy;

  testWidgets('tapping a column head sorts the card table', (tester) async {
    await pumpRequestsTable(tester);

    expect(topOf(tester, 'beta.test'), lessThan(topOf(tester, 'alpha.test')));

    await tester.tap(find.text('Traffic'));
    await tester.pump();
    expect(topOf(tester, 'alpha.test'), lessThan(topOf(tester, 'beta.test')));
    expect(topOf(tester, 'beta.test'), lessThan(topOf(tester, 'gamma.test')));

    await teardown(tester);
  });

  testWidgets('a column dragged wider in the card keeps its width', (
    tester,
  ) async {
    await pumpRequestsTable(tester);

    final ruleHead = find.descendant(
      of: find.byType(ConnectionsTableCard),
      matching: find.text('Rule'),
    );
    final rule = tester.getTopLeft(ruleHead).dx;
    final handles = find.byWidgetPredicate(
      (widget) =>
          widget is MouseRegion &&
          widget.cursor == SystemMouseCursors.resizeColumn,
    );
    await tester.drag(
      handles.at(2),
      const Offset(60, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();

    expect(tester.getTopLeft(ruleHead).dx, greaterThan(rule + 30));
    expect(
      container
          .read(appSettingProvider)
          .tableColumnWidths['dashboard.requests'],
      contains('target'),
    );

    await teardown(tester);
  });

  Future<void> pumpConnections(WidgetTester tester, Size table) async {
    final core = _MockCore();
    when(() => core.getConnections()).thenAnswer(
      (_) async => [
        for (var index = 0; index < 150; index++)
          _connection(
            index,
            network: index < 130 ? 'tcp' : 'udp',
            download: index == 0 ? 1 << 30 : index,
          ),
      ],
    );
    final connections = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
      ],
    );
    addTearDown(connections.dispose);
    globalState.container = connections;
    const size = Size(1000, 700);
    connections.read(viewSizeProvider.notifier).value = size;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: connections,
        child: TestApp(
          child: HostScaffold(
            body: SizedBox.fromSize(
              size: table,
              child: const DashboardDensityScope(
                density: DashboardDensity.standard,
                scale: 1,
                child: ConnectionsTableCard(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the preview scrolls and opens a single connection detail', (
    tester,
  ) async {
    await pumpConnections(tester, const Size(620, 192));
    expect(find.text('150'), findsOneWidget);
    expect(find.text('host-149.test'), findsOneWidget);
    expect(find.text('UDP'), findsWidgets);
    expect(find.text('Download'), findsNothing);
    expect(find.text('host-100.test'), findsNothing);

    await tester.drag(find.byType(PrismListView), const Offset(0, -380));
    await tester.pumpAndSettle();
    final target = find.text('host-139.test');
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.byType(TrackerInfoDetailView), findsOneWidget);
    expect(find.text('Connection details'), findsOneWidget);
    expect(find.byType(RequestsView), findsNothing);
    await teardown(tester);
  });

  testWidgets('the preview expands for sorting and opens the full feed', (
    tester,
  ) async {
    await pumpConnections(tester, const Size(620, 192));
    await tester.tap(find.byGlyph(AppGlyphs.sort));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(find.text('host-0.test'), findsOneWidget);

    await tester.tap(find.text('Live connections'));
    await tester.pumpAndSettle();
    expect(find.byType(RequestsView), findsOneWidget);
    await teardown(tester);
  });

  testWidgets(
    'switching feeds exposes empty and failed DNS queries and details',
    (tester) async {
      await pumpRequestsTable(tester);
      await tester.tap(find.text('DNS queries'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(ConnectionsTableCard),
          matching: find.text('No data'),
        ),
        findsOneWidget,
      );
      container
          .read(dnsQueriesProvider.notifier)
          .addQuery(
            DnsQuery(
              domain: 'failed.example',
              type: 'A',
              answers: const [],
              rcode: 'SERVFAIL',
              delay: 27,
              time: DateTime.utc(2026),
            ),
          );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('SERVFAIL'), findsOneWidget);
      await tester.tap(find.text('failed.example'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DnsQueryDetailView), findsOneWidget);
      await teardown(tester);
    },
  );

  testWidgets('the table keeps the newest rows, sorts every connection and '
      'counts them all', (tester) async {
    await pumpConnections(tester, const Size(960, 600));
    expect(find.text('TCP 130'), findsOneWidget);
    expect(find.text('UDP 20'), findsOneWidget);
    expect(find.text('host-149.test'), findsOneWidget);
    final list = tester.widget<PrismListView>(find.byType(PrismListView));
    expect(list.itemCount, 100);
    expect(find.text('host-0.test'), findsNothing);

    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(find.text('host-0.test'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
