import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/providers/service_status.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _Core extends Mock implements CoreHandlerInterface {}

class _Services extends ServiceStatus {
  _Services(this.failed, this.empty);

  final bool failed;
  final bool empty;

  @override
  RoutedProbeState<ServiceTarget, ServiceCheck> build() => empty
      ? const RoutedProbeState()
      : RoutedProbeState({
          for (final target in ServiceTarget.values)
            target: failed && target == ServiceTarget.google
                ? const ProbeEntry(phase: ProbePhase.failed)
                : const ProbeEntry(
                    phase: ProbePhase.fresh,
                    value: ServiceCheck(
                      ServiceProbeStatus.available,
                      delay: 30,
                    ),
                  ),
        });

  @override
  void watch(ServiceTarget target) {}

  @override
  void unwatch(ServiceTarget target) {}
}

class _Exit extends OutboundIpProbe {
  _Exit(this.empty);

  final bool empty;

  @override
  RoutedProbeState<String, IpInfo> build() => empty
      ? const RoutedProbeState()
      : const RoutedProbeState({
          routedOutbound: ProbeEntry(
            phase: ProbePhase.fresh,
            value: IpInfo(ip: '203.0.113.42', countryCode: 'JP'),
          ),
        });

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

const _url = 'https://probe.example/';
const _groups = ['节点选择', '自动选择', '流媒体', '海外服务'];
const _nodes = ['Tokyo 01', 'Osaka 02', 'Singapore 01', 'London 03'];
const _lan = '192.0.2.12';

void main() {
  setUp(() {
    const channel = MethodChannel('window');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    navigationPort = navigation;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      navigationPort = null;
    });
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(1240, 800),
    double scale = 1,
    bool dark = false,
    bool empty = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final core = _Core();
    final connections = [
      if (!empty)
        for (var i = 0; i < 128; i++)
          TrackerInfo(
            id: '$i',
            start: DateTime.utc(2026).subtract(Duration(seconds: i)),
            metadata: Metadata(
              network: i % 3 == 2 ? 'udp' : 'tcp',
              host: 'server-$i.example',
            ),
            chains: [_nodes[i % _nodes.length]],
            rule: 'MATCH',
            rulePayload: '',
            download: 1300000 ~/ (i + 1),
          ),
    ];
    when(core.getConnections).thenAnswer((_) async => connections);
    when(core.getConnectionCount).thenAnswer((_) async => connections.length);
    when(core.getMemoryStats).thenAnswer((_) async => const CoreMemoryStats());
    final profile = Profile(
      id: 1,
      label: dark ? '很长的配置名称' * 10 : '日常网络',
      autoUpdateDuration: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(
          () => TestProfiles([if (!empty) profile]),
        ),
        themeSettingProvider.overrideWithBuild((_, _) => defaultThemeProps),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        coreStatusProvider.overrideWithBuild((_, _) => CoreStatus.connected),
        runTimeProvider.overrideWithBuild((_, _) => empty ? null : 1),
        suspendProvider.overrideWithValue(false),
        rootAccessProvider.overrideWith((_) async => false),
        serviceStatusProvider.overrideWith(() => _Services(dark, empty)),
        outboundIpProbeProvider.overrideWith(() => _Exit(empty)),
        ipQualityProvider.overrideWith(
          (_, ip) async => IpQuality(
            ip: ip,
            source: IpQualitySource.ipLocate,
            type: IpType.residential,
            organization: 'Example Network',
            asn: 64500,
          ),
        ),
        localIpProvider.overrideWithBuild((_, _) => empty ? '' : _lan),
        appSettingProvider.overrideWithBuild(
          (_, _) =>
              AppSettingProps(locale: 'zh_CN', hideIp: dark, openLogs: true),
        ),
      ],
    );
    globalState.container = container;
    addTearDown(container.dispose);
    container.read(viewSizeProvider.notifier).value = size;
    if (!empty) {
      container.read(currentProfileIdProvider.notifier).value = profile.id;
      container.read(groupsProvider.notifier).value = [
        for (var i = 0; i < _groups.length; i++)
          Group(
            name: _groups[i],
            type: i == 1 ? GroupType.URLTest : GroupType.Selector,
            hidden: false,
            now: _nodes[i],
            testUrl: _url,
            all: [Proxy(name: _nodes[i], type: 'ss')],
          ),
      ];
      container.read(delayDataSourceProvider.notifier).value = {
        _url: {for (var i = 0; i < _nodes.length; i++) _nodes[i]: 32 + i * 6},
      };
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) => TestApp(
            locale: const Locale('zh', 'CN'),
            theme: watchAppTheme(
              ref,
              dark ? Brightness.dark : Brightness.light,
            ),
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: scale,
              maxScaleFactor: scale,
              child: const HomePage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  for (final dark in [false, true]) {
    testWidgets(
      'the ${dark ? "dark" : "light"} home dashboard shows live summaries and opens memory',
      (tester) async {
        await pumpHome(tester, dark: dark);
        expect(find.text('当前配置'), findsOneWidget);
        expect(find.text(dark ? '1 项异常' : '全部可用'), findsOneWidget);
        expect(find.text(_lan), dark ? findsNothing : findsOneWidget);
        expect(find.text('128'), findsOneWidget);
        expect(find.text('server-0.example').hitTestable(), findsOneWidget);
        expect(find.text('server-99.example'), findsNothing);
        expect(
          find.text('节点选择', findRichText: true).hitTestable(),
          findsOneWidget,
        );
        expect(find.text('32 ms'), findsOneWidget);
        expect(
          find.text('海外服务', findRichText: true).hitTestable(),
          findsOneWidget,
        );
        if (dark) {
          expect(find.text('*****'), findsWidgets);
          expect(
            find.bySemanticsLabel(RegExp(RegExp.escape(_lan))),
            findsNothing,
          );
        } else {
          expect(find.text('日常网络', findRichText: true), findsOneWidget);
        }
        await tester.tap(find.text('内存使用'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(MemoryDetailSheet), findsOneWidget);
        await teardown(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets('empty data retains the profile action and both columns', (
    tester,
  ) async {
    await pumpHome(tester, empty: true);
    expect(find.text('添加配置', findRichText: true).hitTestable(), findsWidgets);
    expect(find.text('无网络'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ConnectionsTableCard),
        matching: find.text('暂无数据'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ProxyGroupsCard), findsOneWidget);
    expect(find.text('节点选择', findRichText: true), findsNothing);
    await teardown(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'large type on a short page keeps the full group list reachable',
    (tester) async {
      await pumpHome(
        tester,
        size: const Size(980, 660),
        scale: 1.4,
        dark: true,
      );
      final summary = find.byType(ProxyGroupsSummaryCard);
      await tester.scrollUntilVisible(
        summary,
        240,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      expect(find.byType(ConnectionStatsCard).hitTestable(), findsOneWidget);
      await tester.tap(
        find.descendant(of: summary, matching: find.byTooltip('策略组')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ProxiesView), findsOneWidget);
      await teardown(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
