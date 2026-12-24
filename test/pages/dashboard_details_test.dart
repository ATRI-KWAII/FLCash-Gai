import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/app_manager.dart';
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
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/group_tabs.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:prism_ui/prism_ui.dart' show HoverTooltip;

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _Core extends Mock implements CoreHandlerInterface {}

class _FixedGroups extends ProxiesAction {
  @override
  void updateGroupsDebounce([Duration? duration]) {}
}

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
            value: IpInfo(ip: _exitIp, countryCode: 'JP'),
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
const _alternate = 'Berlin 01';
const _exitIp = '203.0.113.42';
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

  Future<_Core> pumpHome(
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
    final nodes = [
      if (dark) 'Tokyo 01 · $_exitIp' else _nodes.first,
      ..._nodes.skip(1),
    ];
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
            chains: [nodes[i % nodes.length]],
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
        proxiesActionProvider.overrideWith(_FixedGroups.new),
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
            now: nodes[i],
            testUrl: _url,
            all: [
              Proxy(name: nodes[i], type: 'ss'),
              if (i == 0) const Proxy(name: _alternate, type: 'ss'),
            ],
          ),
      ];
      container.read(delayDataSourceProvider.notifier).value = {
        _url: {
          for (var i = 0; i < nodes.length; i++) nodes[i]: 32 + i * 6,
          _alternate: 80,
        },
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
    return core;
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  Finder destination(String label) => find.descendant(
    of: find.byType(DesktopNavigationBar),
    matching: find.text(label),
  );

  testWidgets('the proxies tab follows the group opened from the dashboard', (
    tester,
  ) async {
    await pumpHome(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
      listen: false,
    );
    container
        .read(proxiesStyleSettingProvider.notifier)
        .update((style) => style.copyWith(type: ProxiesType.tab));
    Future<void> open(String label) async {
      await tester.tap(destination(label));
      await tester.pumpAndSettle();
    }

    Finder node(String name) => find
        .descendant(
          of: find.byType(ProxyCard),
          matching: find.text(name, findRichText: true),
        )
        .hitTestable();

    await open('代理');
    expect(node(_nodes.first), findsOneWidget);
    await open('仪表盘');
    await tester.tap(
      find.descendant(
        of: find.byType(ProxyGroupsCard),
        matching: find.text(_groups[1], findRichText: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(node(_nodes[1]), findsOneWidget);
    Navigator.of(tester.element(node(_nodes[1]))).pop();
    await tester.pumpAndSettle();
    await open('代理');
    expect(
      container.read(currentProfileProvider)?.currentGroupName,
      _groups[1],
    );
    expect(node(_nodes[1]), findsOneWidget);
    expect(node(_nodes.first), findsNothing);
    await teardown(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final failed in [false, true]) {
    testWidgets(
      'dashboard reflects a ${failed ? "rejected" : "confirmed"} proxy choice after keyboard return',
      (tester) async {
        final core = await pumpHome(tester);
        final change = ChangeProxyParams(
          groupName: _groups.first,
          proxyName: _alternate,
        );
        final probe = TestDelayParams(
          proxyName: _alternate,
          testUrl: _url,
          timeout: const AppSettingProps().delayTestTimeout,
        );
        when(() => core.changeProxy(change)).thenAnswer(
          (_) async => failed
              ? const ChangeProxyResult(message: 'unavailable')
              : const ChangeProxyResult(changed: true),
        );
        when(core.closeConnections).thenAnswer((_) async => true);
        when(() => core.testDelay(probe)).thenAnswer(
          (_) async =>
              Delay(name: _alternate, url: _url, value: failed ? -2 : 59),
        );

        void expectSelected(String label) => expect(
          tester.getSemantics(destination(label)),
          isSemantics(isButton: true, isSelected: true),
        );
        Finder summary(String text) => find.descendant(
          of: find.byType(ProxyGroupsCard),
          matching: find.text(text, findRichText: true),
        );
        expectSelected('仪表盘');
        expect(summary(_nodes.first), findsOneWidget);
        await tester.tap(destination('代理'));
        await tester.pumpAndSettle();
        expectSelected('代理');
        await tester.tap(
          find.descendant(
            of: find.byType(GroupTabs),
            matching: find.text(_groups.first, findRichText: true),
          ),
        );
        await tester.pumpAndSettle();
        final alternate = find.descendant(
          of: find.byType(ProxyCard),
          matching: find.text(_alternate, findRichText: true),
        );
        await tester.tap(find.text('80 ms').hitTestable());
        await tester.pumpAndSettle();
        expect(
          find.text(failed ? '失败' : '59 ms').hitTestable(),
          findsOneWidget,
        );
        await tester.tap(alternate);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        final current = failed ? _nodes.first : _alternate;
        expect(
          find.textContaining('当前  $current', findRichText: true),
          findsOneWidget,
        );
        Focus.of(tester.element(destination('仪表盘'))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expectSelected('仪表盘');
        expect(summary(current), findsOneWidget);
        expect(summary(failed ? '32 ms' : '59 ms'), findsOneWidget);
        expect(find.text('日本'), findsOneWidget);
        verify(() => core.testDelay(probe)).called(1);
        verify(() => core.changeProxy(change)).called(1);
        if (failed) {
          verifyNever(core.closeConnections);
        } else {
          verify(core.closeConnections).called(1);
        }
        await teardown(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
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
        final bottom = tester
            .getBottomLeft(find.byType(ConnectionsTableCard))
            .dy;
        expect(
          tester.getBottomLeft(find.text('server-3.example')).dy,
          lessThanOrEqualTo(bottom),
        );
        final next = find.text('server-4.example');
        if (next.evaluate().isNotEmpty) {
          expect(tester.getTopLeft(next).dy, greaterThanOrEqualTo(bottom));
        }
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
            find.textContaining(_exitIp, findRichText: true),
            findsNothing,
          );
          expect(
            find.bySemanticsLabel(RegExp(RegExp.escape(_exitIp))),
            findsNothing,
          );
          for (final type in [ConnectionsTableCard, ProxyGroupsCard]) {
            expect(
              find.descendant(
                of: find.byType(type),
                matching: find.text('Tokyo 01 · *****', findRichText: true),
              ),
              findsWidgets,
            );
          }
          final tips = tester.widgetList<HoverTooltip>(
            find.byType(HoverTooltip),
          );
          expect(tips.map((tip) => tip.message), contains('Tokyo 01 · *****'));
          expect(tips.where((tip) => tip.message.contains(_exitIp)), isEmpty);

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
