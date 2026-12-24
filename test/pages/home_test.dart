import 'dart:async';

import 'package:fl_clash/common/common.dart' show system;
import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/manager/app_manager.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/manager/window_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/config/general.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dashboard/widgets/outbound_mode.dart';
import 'package:fl_clash/views/dashboard/widgets/traffic.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/host_scaffold.dart';

Finder _glyph(Glyph glyph) => find.byGlyph(glyph);

Finder _destination(String label) => find.descendant(
  of: find.byType(DesktopNavigationBar),
  matching: find.text(label),
);

void _expectSelected(WidgetTester tester, String label) {
  expect(
    tester.getSemantics(_destination(label)),
    isSemantics(isButton: true, isSelected: true),
  );
}

bool _focusInTopBar() {
  final context = FocusManager.instance.primaryFocus?.context;
  return context?.findAncestorWidgetOfExactType<DesktopNavigationBar>() != null;
}

Route<void> _homeRoute(RouteSettings settings) => PageRouteBuilder<void>(
  settings: settings,
  pageBuilder: (_, _, _) => const HomePage(),
);

void main() {
  final windowEvents = <String>[];
  setUp(() {
    windowEvents.clear();
    const channel = MethodChannel('window');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      windowEvents.add(call.method);
      return switch (call.method) {
        'isMaximized' || 'isAlwaysOnTop' || 'isFullScreen' => false,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
  });

  Future<ProviderContainer> pumpHome(
    WidgetTester tester, {
    PageLabel page = PageLabel.dashboard,
    Size size = const Size(1240, 800),
    double scale = 1,
    Brightness brightness = Brightness.light,
    Locale? locale,
    List<Profile> profiles = const [],
    SetupAction Function() setup = _DashboardActions.new,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => _HomeTestProfiles(profiles)),
        setupActionProvider.overrideWith(setup),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    container.read(currentPageLabelProvider.notifier).toPage(page);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          includeNavigatorKey: false,
          locale: locale,
          theme: ThemeData(brightness: brightness),
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: const HomePage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return container;
  }

  Finder control(String label) => find.descendant(
    of: find.byType(DesktopControls),
    matching: find.text(label),
  );

  Finder reading(String text) => find.descendant(
    of: find.byType(DesktopTraffic),
    matching: find.text(text),
  );

  testWidgets('desktop mode and takeover controls apply each action once', (
    tester,
  ) async {
    final container = await pumpHome(tester);
    final recorder =
        container.read(setupActionProvider.notifier) as _DashboardActions;
    final proxyChanges = <bool>[];
    final tunChanges = <bool>[];
    container.listen(
      networkSettingProvider.select((s) => s.systemProxy),
      (_, value) => proxyChanges.add(value),
    );
    container.listen(
      patchClashConfigProvider.select((s) => s.tun.enable),
      (_, value) => tunChanges.add(value),
    );

    Focus.of(tester.element(control('Direct'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(container.read(patchClashConfigProvider).mode, Mode.direct);
    await tester.tap(control('Direct'));
    await tester.pump();
    expect(recorder.requests, [Mode.direct]);

    await tester.tap(control('System proxy'));
    await tester.pump();
    await tester.tap(control('TUN'));
    await tester.pump();
    expect(proxyChanges, [false]);
    expect(tunChanges, [true]);
    final switches = find.descendant(
      of: find.byType(DesktopControls),
      matching: find.byType(Switch),
    );
    await tester.tap(switches.first);
    await tester.pump();
    Focus.of(tester.element(control('TUN'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(proxyChanges, [false, true]);
    expect(tunChanges, [true, false]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('desktop controls follow a rollback of their settings', (
    tester,
  ) async {
    final container = await pumpHome(tester);
    final network = container.read(networkSettingProvider);
    final patch = container.read(patchClashConfigProvider);
    final switches = find.descendant(
      of: find.byType(DesktopControls),
      matching: find.byType(Switch),
    );
    Iterable<bool> values() =>
        tester.widgetList<Switch>(switches).map((widget) => widget.value);

    await tester.tap(control('Direct'));
    await tester.tap(control('System proxy'));
    await tester.tap(control('TUN'));
    await tester.pump();
    expect(values(), [false, true]);
    expect(
      tester.getSemantics(control('Direct')),
      isSemantics(isSelected: true),
    );

    container.read(networkSettingProvider.notifier).value = network;
    container.read(patchClashConfigProvider.notifier).value = patch;
    await tester.pump();
    expect(values(), [true, false]);
    expect(tester.getSemantics(control('Rule')), isSemantics(isSelected: true));
    expect(
      tester.getSemantics(control('Direct')),
      isSemantics(isSelected: false),
    );
    final recorder =
        container.read(setupActionProvider.notifier) as _DashboardActions;
    expect(recorder.requests, [Mode.direct]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final running in [false, true]) {
    testWidgets(
      'desktop restores its status when ${running ? "stop" : "start"} fails',
      (tester) async {
        final listener = _RejectedListener();
        await pumpHome(
          tester,
          setup: () => listener,
          profiles: const [Profile(id: 1, autoUpdateDuration: Duration.zero)],
          overrides: [
            initProvider.overrideWithBuild((_, _) => true),
            appVisibleProvider.overrideWithBuild((_, _) => false),
            runTimeProvider.overrideWithBuild((_, _) => running ? 1 : null),
            suspendProvider.overrideWithValue(false),
            outboundIpProbeProvider.overrideWith(_ExitProbe.new),
            vpnRouteAddressProvider.overrideWith((_) async => []),
          ],
        );
        final action = find.byTooltip(running ? 'Stop' : 'Start');
        await tester.tap(action);
        await tester.pump();
        expect(listener.requests, [!running]);
        expect(find.text(running ? 'Not running' : 'Running'), findsOneWidget);
        listener.response.completeError(
          StateError('Listener rejected update'),
          StackTrace.empty,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(running ? 'Running' : 'Not running'), findsOneWidget);
        expect(action.hitTestable(), findsOneWidget);
        expect(listener.requests, [!running]);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets('desktop rates and independent trends keep controls in place', (
    tester,
  ) async {
    final container = await pumpHome(tester);
    final samples = container.read(trafficsProvider.notifier);
    final bounds = tester.getRect(find.byType(DesktopControls));
    expect(reading('No data'), findsNWidgets(2));
    samples.addTraffic(const Traffic());
    await tester.pump();
    expect(reading('${dashboardTraffic(0)}/s'), findsNWidgets(2));

    samples.addTraffic(const Traffic(down: 4096, up: 1024));
    await tester.pump();
    final down = reading('${dashboardTraffic(4096)}/s');
    final up = reading('${dashboardTraffic(1024)}/s');
    expect(tester.getCenter(down).dx, lessThan(tester.getCenter(up).dx));
    expect(
      tester.getCenter(reading('Download')).dx,
      lessThan(tester.getCenter(reading('Upload')).dx),
    );
    final charts = tester.widgetList<LineChart>(
      find.descendant(
        of: find.byType(DesktopTraffic),
        matching: find.byType(LineChart),
      ),
    );
    expect(charts.map((chart) => chart.values), [
      [0, 4096],
      [0, 1024],
    ]);
    expect(tester.getRect(find.byType(DesktopControls)), bounds);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('narrow dark desktop fits large text and extreme rates', (
    tester,
  ) async {
    final container = await pumpHome(
      tester,
      size: const Size(1000, 1000),
      scale: 1.5,
      brightness: Brightness.dark,
    );
    const peak = 1 << 55;
    container
        .read(trafficsProvider.notifier)
        .addTraffic(const Traffic(down: peak, up: 1));
    await tester.pump();
    expect(control('System proxy'), findsOneWidget);
    expect(control('TUN'), findsOneWidget);
    expect(reading('${dashboardTraffic(peak)}/s'), findsOneWidget);
    expect(reading('${dashboardTraffic(1)}/s'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('initial desktop layout does not animate mobile navigation out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const SizedBox.shrink(),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    expect(container.read(viewSizeProvider), Size.zero);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _ThemeManagedTestApp(),
      ),
    );

    expect(globalState.navigatorKey.currentContext, isNotNull);
    expect(container.read(viewSizeProvider), const Size(1200, 800));
    expect(find.byType(FloatingNavigationBar), findsNothing);

    await tester.pump();

    expect(find.byType(DesktopNavigationBar), findsOneWidget);
    expect(find.byType(FloatingNavigationBar), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byType(FloatingNavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the frame before the view size is known paints the page', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    globalState.container = container;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _ThemeManagedTestApp(),
      ),
    );

    final home = find.byType(HomePage);
    final fill = tester.widget<ColoredBox>(
      find.descendant(of: home, matching: find.byType(ColoredBox)).first,
    );
    expect(
      fill.color,
      SurfaceLevel.page.colorOf(tester.element(home).colorScheme),
    );
  });

  testWidgets(
    'screen-size transition preserves current content and animates navigation',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => const _StatefulContent(),
                ),
                NavigationItem(
                  glyph: AppGlyphs.tools,
                  label: PageLabel.tools,
                  builder: (_) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();

      expect(find.byType(NavigationSidebar), findsNothing);
      expect(
        tester.getBottomLeft(_destination('Dashboard')).dy,
        lessThan(tester.getTopLeft(find.text('count: 0')).dy),
      );

      await tester.tap(find.text('count: 0'));
      await tester.pump();
      expect(find.text('count: 1'), findsOneWidget);
      expect(find.byType(DesktopNavigationBar), findsOneWidget);
      expect(find.byType(FloatingNavigationBar), findsNothing);

      for (var width = 1180.0; width >= 500; width -= 20) {
        tester.view.physicalSize = Size(width, 800);
        container.read(viewSizeProvider.notifier).value = Size(width, 800);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'width: $width');
      }

      expect(find.text('count: 1'), findsOneWidget);
      expect(find.byType(DesktopNavigationBar), findsNothing);
      expect(find.byType(FloatingNavigationBar), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);

      await tester.pump(const Duration(milliseconds: 301));
      expect(find.byType(DesktopNavigationBar), findsNothing);
      expect(find.byType(FloatingNavigationBar), findsOneWidget);

      tester.view.physicalSize = const Size(1200, 800);
      container.read(viewSizeProvider.notifier).value = const Size(1200, 800);
      await tester.pump();

      expect(find.text('count: 1'), findsOneWidget);
      expect(find.byType(DesktopNavigationBar), findsOneWidget);
      expect(find.byType(FloatingNavigationBar), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 301));
      expect(find.byType(DesktopNavigationBar), findsOneWidget);
      expect(find.byType(FloatingNavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('desktop title and destinations have separate hit targets', (
    tester,
  ) async {
    const size = Size(1240, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              for (final item in navigation.getItems())
                item.copyWith(builder: (_) => const SizedBox.shrink()),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          includeNavigatorKey: false,
          child: WindowHeaderContainer(
            child: Navigator(onGenerateRoute: _homeRoute),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = tester.getCenter(find.text('FlClash'));
    final navigator = Navigator.of(tester.element(_destination('Tools')));
    navigator.push(
      RawDialogRoute<void>(
        barrierDismissible: false,
        pageBuilder: (_, _, _) => const Center(child: Text('Dialog')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
    await tester.dragFrom(title, const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(windowEvents.where((e) => e == 'startDragging'), hasLength(1));
    await tester.tapAt(title);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(title);
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    await tester.tap(_destination('Tools'));
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Tools');
    expect(windowEvents.where((e) => e == 'maximize'), hasLength(1));
  });

  testWidgets('desktop destinations follow the visible page as logs change', (
    tester,
  ) async {
    const size = Size(1240, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    NavigationItem item(Glyph glyph, PageLabel label) => NavigationItem(
      glyph: glyph,
      label: label,
      builder: (_) => Center(child: Text('page:${label.name}')),
    );
    final dashboard = item(AppGlyphs.dashboard, PageLabel.dashboard);
    final logs = item(AppGlyphs.logs, PageLabel.logs);
    final tools = item(AppGlyphs.tools, PageLabel.tools);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWith(
          (ref) =>
              NavigationItemsState(value: ref.watch(_navigationItemsProvider)),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    final items = container.read(_navigationItemsProvider.notifier)
      ..set([dashboard, tools]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Dashboard');
    final first = tester.getCenter(_destination('Dashboard'));
    final last = tester.getCenter(_destination('Tools'));
    expect(first.dx, lessThan(last.dx));
    expect(first.dy, moreOrLessEquals(last.dy));

    await tester.tap(_destination('Tools'));
    await tester.pumpAndSettle();
    items.set([dashboard, logs, tools]);
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Tools');
    expect(find.text('page:tools').hitTestable(), findsOneWidget);

    await tester.tap(_destination('Logs'));
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Logs');
    expect(find.text('page:logs').hitTestable(), findsOneWidget);

    items.set([dashboard, tools]);
    await tester.pumpAndSettle();
    expect(_destination('Logs'), findsNothing);
    _expectSelected(tester, 'Dashboard');
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);

    items.set([dashboard, logs, tools]);
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Logs');
    expect(find.text('page:logs').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'large text keeps the last destination reachable beside window controls',
    (tester) async {
      const size = Size(650, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final items = navigation.getItems(openLogs: true, hasProxies: true);
      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                for (final item in items)
                  item.copyWith(
                    builder: (_) =>
                        Center(child: Text('page:${item.label.name}')),
                  ),
              ],
            ),
          ),
          versionProvider.overrideWithBuild((_, _) => 15),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = size;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            includeNavigatorKey: false,
            child: WindowHeaderContainer(child: HomePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DesktopNavigationBar), findsOneWidget);
      final tools = _destination('Tools');
      bool toolsFocused() =>
          _focusInTopBar() &&
          FocusManager.instance.primaryFocus!.rect.contains(
            tester.getCenter(tools),
          );
      for (var i = 0; i < 20 && !toolsFocused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(toolsFocused(), isTrue);
      expect(tools.hitTestable(), findsOneWidget);
      final controls = find.byType(WindowHeaderActions);
      expect(controls, system.isMacOS ? findsNothing : findsOneWidget);
      if (!system.isMacOS) {
        expect(
          tester.getRect(tools).overlaps(tester.getRect(controls)),
          isFalse,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      _expectSelected(tester, 'Tools');
      expect(find.text('page:tools').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'list content stays valid while resizing through the breakpoint',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => const ToolsView(),
                ),
                NavigationItem(
                  glyph: AppGlyphs.tools,
                  label: PageLabel.tools,
                  builder: (_) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();

      for (var width = 1180.0; width >= 380; width -= 20) {
        tester.view.physicalSize = Size(width, 800);
        container.read(viewSizeProvider.notifier).value = Size(width, 800);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'width: $width');
      }
    },
  );

  testWidgets(
    'tools page survives widening past the breakpoint with more items',
    (tester) async {
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => const SizedBox.shrink(),
                ),
                NavigationItem(
                  glyph: AppGlyphs.proxies,
                  label: PageLabel.logs,
                  modes: const [
                    NavigationItemMode.desktop,
                    NavigationItemMode.more,
                  ],
                  builder: (_) => const SizedBox.shrink(),
                ),
                NavigationItem(
                  glyph: AppGlyphs.connections,
                  label: PageLabel.requests,
                  modes: const [
                    NavigationItemMode.desktop,
                    NavigationItemMode.more,
                  ],
                  builder: (_) => const SizedBox.shrink(),
                ),
                NavigationItem(
                  glyph: AppGlyphs.tools,
                  label: PageLabel.tools,
                  builder: (_) => const ToolsView(),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(500, 800);
      container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();
      expect(find.byType(ToolsView), findsOneWidget);
      expect(find.byType(FloatingNavigationBar), findsOneWidget);

      for (var width = 520.0; width <= 1200; width += 20) {
        tester.view.physicalSize = Size(width, 800);
        container.read(viewSizeProvider.notifier).value = Size(width, 800);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'width: $width');
      }
      await tester.pump(const Duration(milliseconds: 301));
      expect(tester.takeException(), isNull);
      expect(find.byType(ToolsView), findsOneWidget);
      expect(find.byType(DesktopNavigationBar), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.tools);

      for (var width = 1180.0; width >= 500; width -= 20) {
        tester.view.physicalSize = Size(width, 800);
        container.read(viewSizeProvider.notifier).value = Size(width, 800);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'width: $width');
      }
      await tester.pump(const Duration(milliseconds: 301));
      expect(tester.takeException(), isNull);
      expect(find.byType(ToolsView), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.tools);
    },
  );

  group('desktop exit', () {
    late _ExitProbe probe;
    late _DashboardActions actions;

    Future<ProviderContainer> pumpExit(
      WidgetTester tester, {
      bool suspended = false,
      bool configured = true,
      Locale locale = const Locale('zh', 'CN'),
      double scale = 1,
    }) async {
      const profile = Profile(id: 1, autoUpdateDuration: Duration.zero);
      final container = await pumpHome(
        tester,
        locale: locale,
        scale: scale,
        profiles: [if (configured) profile],
        overrides: [
          currentProfileIdProvider.overrideWithBuild(
            (_, _) => configured ? profile.id : null,
          ),
          runTimeProvider.overrideWithBuild((_, _) => configured ? 1 : null),
          suspendProvider.overrideWithValue(suspended),
          outboundIpProbeProvider.overrideWith(_ExitProbe.new),
          ipQualityProvider.overrideWith(
            (_, ip) async => IpQuality(
              ip: ip,
              type: IpType.hosting,
              isAbuser: true,
              source: IpQualitySource.ipLocate,
              organization: 'Example Hosting',
            ),
          ),
        ],
      );
      probe = container.read(outboundIpProbeProvider.notifier) as _ExitProbe;
      actions =
          container.read(setupActionProvider.notifier) as _DashboardActions;
      return container;
    }

    Finder printOf(String scene) => find.byWidgetPredicate((widget) {
      if (widget is! Image) return false;
      final source = widget.image;
      final asset = source is ResizeImage ? source.imageProvider : source;
      return asset == AssetImage('assets/images/shanlan/$scene.webp');
    }, description: 'Shanlan print $scene');

    Future<void> expectExit(
      WidgetTester tester,
      String title,
      String scene,
    ) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(title), findsOneWidget);
      expect(printOf(scene), findsOneWidget);
    }

    testWidgets(
      'pairs each region with its print, independent of the node name',
      (tester) async {
        await pumpExit(tester);
        for (final (code, title, scene) in const [
          ('SG', '新加坡', 'sg'),
          ('US', '美国', 'us'),
          ('GB', '英国', 'gb'),
          ('FR', '法国', 'fr'),
          ('DE', '德国', 'de'),
          ('KR', '韩国', 'kr'),
          ('AU', '澳大利亚', 'au'),
          ('CA', '加拿大', 'default'),
          ('JP', '日本', 'jp'),
          ('HK', '中国香港', 'hk'),
          ('ZZ', '当前出口', 'default'),
        ]) {
          probe.show(code);
          await expectExit(tester, title, scene);
          expect(
            find.textContaining('Tokyo 01', findRichText: true),
            findsOneWidget,
          );
        }
        expect(probe.refreshes, isEmpty);
        await tester.tap(find.byTooltip('暂停'));
        await expectExit(tester, '未连接', 'offline');
        probe.show('JP');
        await expectExit(tester, '未连接', 'offline');
        expect(printOf('jp'), findsNothing);
        expect(
          find.textContaining('Tokyo 01', findRichText: true),
          findsNothing,
        );
        await tester.tap(find.byTooltip('启动'));
        await tester.pump();
        expect(actions.toggles, [false, true]);
      },
    );

    testWidgets('keeps the same print through traffic and address changes, '
        'then shows only the latest answer', (tester) async {
      final container = await pumpExit(tester);
      probe.show('JP');
      await expectExit(tester, '日本', 'jp');
      final first = tester.element(printOf('jp'));
      container
          .read(trafficsProvider.notifier)
          .addTraffic(const Traffic(up: 123));
      await tester.pump();
      expect(tester.element(printOf('jp')), same(first));
      probe.show('JP', ip: '203.0.113.42');
      await tester.pump();
      expect(find.text('203.0.113.42'), findsOneWidget);
      expect(tester.element(printOf('jp')), same(first));

      for (final code in ['HK', 'US', 'JP', 'SG']) {
        probe.show(code);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await expectExit(tester, '新加坡', 'sg');
      expect(printOf('jp'), findsNothing);
      expect(find.text('日本'), findsNothing);
      probe.show(null, phase: ProbePhase.probing);
      await expectExit(tester, '当前出口', 'default');
      expect(printOf('sg'), findsNothing);
      probe.show('SG', phase: ProbePhase.failed);
      await expectExit(tester, '当前出口', 'default');
      expect(find.text('检测失败'), findsOneWidget);
      expect(printOf('sg'), findsNothing);
      expect(probe.watches, [routedOutbound]);
      expect(probe.refreshes, isEmpty);
    });

    testWidgets(
      'long translations and an IPv6 address fit beside the print at 125%',
      (tester) async {
        final container = await pumpExit(
          tester,
          locale: const Locale('fr'),
          scale: 1.25,
        );
        const size = Size(900, 800);
        tester.view.physicalSize = size;
        container.read(viewSizeProvider.notifier).value = size;
        probe.show(
          'GS',
          ip: '2001:db8:1234:5678:abcd:5678:1234:abcd',
          node: 'Tokyo 01 · secondary route with a long manually assigned name',
        );
        await expectExit(
          tester,
          'Géorgie du Sud-et-les Îles Sandwich du Sud',
          'default',
        );
        final art = tester.getRect(printOf('default'));
        for (final label in [
          'Détails de IP sortante',
          'Arrêter',
          'Réessayer',
        ]) {
          final control = find.byTooltip(label);
          expect(control.hitTestable(), findsOneWidget);
          expect(tester.getRect(control).right, lessThanOrEqualTo(art.left));
        }
        Focus.of(tester.element(find.text('Arrêter'))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await expectExit(tester, 'Non connecté', 'offline');
        expect(actions.toggles, [false]);
      },
    );

    testWidgets('refreshes once and masks the address in details and speech', (
      tester,
    ) async {
      await pumpExit(tester);
      probe.show('JP');
      await expectExit(tester, '日本', 'jp');
      expect(find.textContaining('风险'), findsOneWidget);
      expect(find.text('Example Hosting'), findsOneWidget);
      await tester.tap(find.byTooltip('重试'));
      expect(probe.refreshes, [routedOutbound]);
      probe.show('JP', phase: ProbePhase.probing);
      await tester.pump();
      expect(find.text('日本'), findsOneWidget);
      await tester.tap(find.byTooltip('重试'));
      expect(probe.refreshes, [routedOutbound]);
      probe.show('JP', node: 'Tokyo 01 · $_exitIp');
      await expectExit(tester, '日本', 'jp');
      await tester.tap(find.text(_exitIp));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('隐藏 IP'));
      await tester.pump();
      expect(find.textContaining(_exitIp, findRichText: true), findsNothing);
      final spokenIp = find.bySemanticsLabel(RegExp(RegExp.escape(_exitIp)));
      expect(spokenIp, findsNothing);
      expect(find.text('*****'), findsNWidgets(2));
      Navigator.of(tester.element(find.text('隐藏 IP'))).pop();
      await expectExit(tester, '日本', 'jp');
      expect(spokenIp, findsNothing);
      expect(find.text('Tokyo 01 · *****'), findsOneWidget);
      expect(find.text('*****'), findsOneWidget);
    });

    testWidgets('shows a suspended tunnel', (tester) async {
      await pumpExit(tester, suspended: true);
      probe.show('JP');
      await tester.pump();
      expect(find.text('挂起中…'), findsOneWidget);
      expect(find.byTooltip('挂起中…'), findsOneWidget);
    });

    testWidgets('without a profile, start is disabled', (tester) async {
      await pumpExit(tester, configured: false);
      await expectExit(tester, '未连接', 'offline');
      await tester.tap(find.byTooltip('启动'));
      await tester.pump();
      expect(actions.toggles, isEmpty);
    });
  });

  testWidgets(
    'profile trailing controls stay valid while a maximized window restores',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final profile = Profile.normal();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => _HomeTestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          versionProvider.overrideWithBuild((_, _) => 15),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(currentPageLabelProvider.notifier)
          .toPage(PageLabel.profiles);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            includeNavigatorKey: false,
            child: ThemeManager(
              child: WindowHeaderContainer(child: HomePage()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(380, 900);
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow desktop keeps profile and request menus usable in large text',
    (tester) async {
      const scale = 1.4;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final profile = Profile(
        id: 1,
        type: ProfileType.url,
        label: 'Резервная конфигурация с очень длинным названием',
        url: 'https://profile.test/',
        subscriptionInfo: const SubscriptionInfo(
          download: 42 << 30,
          total: 100 << 30,
        ),
        lastUpdateDate: DateTime.utc(2025),
        autoUpdateDuration: Duration.zero,
      );
      final container = await pumpHome(
        tester,
        page: PageLabel.profiles,
        size: const Size(760, 800),
        scale: scale,
        locale: const Locale('ru'),
        brightness: Brightness.dark,
        profiles: [profile],
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        ],
      );
      final labels = AppLocalizations.of(tester.element(find.byType(HomePage)));
      _expectSelected(tester, labels.profiles);
      expect(find.text(profile.label).hitTestable(), findsOneWidget);
      expect(find.textContaining('/ 100GB').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip(labels.addProfile));
      await tester.pumpAndSettle();
      expect(find.text(labels.customProfile).hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(labels.customProfile), findsNothing);

      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(requestFeed: RequestFeed.recent));
      container
          .read(requestsProvider.notifier)
          .addRequest(
            TrackerInfo(
              id: '1',
              start: DateTime.utc(2026),
              metadata: const Metadata(host: 'request.test', network: 'tcp'),
              chains: const ['DIRECT'],
              rule: 'MATCH',
              rulePayload: '',
            ),
          );
      await tester.ensureVisible(_destination(labels.requests));
      await tester.pumpAndSettle();
      await tester.tap(_destination(labels.requests));
      await tester.pumpAndSettle();
      _expectSelected(tester, labels.requests);
      expect(find.textContaining('request.test').hitTestable(), findsWidgets);
      await tester.tap(find.text(labels.recentRequests));
      await tester.pumpAndSettle();
      expect(find.text(labels.running).hitTestable(), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('desktop keeps the DNS page and its return path as logs change', (
    tester,
  ) async {
    final container = await pumpHome(tester, page: PageLabel.tools);
    container
        .read(dnsQueriesProvider.notifier)
        .addQuery(
          DnsQuery(domain: 'lookup.test', type: 'A', time: DateTime.utc(2026)),
        );
    container
        .read(logsProvider.notifier)
        .add(
          const Log(
            logLevel: LogLevel.warning,
            payload: 'Sample warning',
            dateTime: '2026-01-01 12:00:00',
          ),
        );
    final settings = container.read(appSettingProvider.notifier);
    expect(_destination('Logs'), findsNothing);
    await tester.tap(find.text('DNS queries'));
    await tester.pumpAndSettle();
    settings.update((s) => s.copyWith(openLogs: true));
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Tools');
    expect(find.text('lookup.test').hitTestable(), findsOneWidget);

    await tester.tap(_destination('Logs'));
    await tester.pumpAndSettle();
    _expectSelected(tester, 'Logs');
    expect(
      find.widgetWithText(RecordLabel, 'warning').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Sample warning', findRichText: true), findsOneWidget);

    await tester.tap(_destination('Tools'));
    await tester.pumpAndSettle();
    settings.update((s) => s.copyWith(openLogs: false));
    await tester.pumpAndSettle();
    expect(_destination('Logs'), findsNothing);
    _expectSelected(tester, 'Tools');
    expect(find.text('lookup.test').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Resources').hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'desktop navigation keeps the tools route when logs are enabled',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1400, 1000);
      container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();

      final generalItem = find.text('General');
      await tester.scrollUntilVisible(
        generalItem,
        500,
        scrollable: find
            .descendant(
              of: find.byType(ToolsView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(generalItem);
      await tester.pumpAndSettle();
      expect(find.byType(GeneralView), findsOneWidget);

      final logItem = find.text('Logcat');
      await tester.scrollUntilVisible(
        logItem,
        500,
        scrollable: find
            .descendant(
              of: find.byType(GeneralView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      await tester.tap(logItem);
      await tester.pumpAndSettle();

      expect(container.read(appSettingProvider).openLogs, isTrue);
      expect(_destination('Logs'), findsOneWidget);
      _expectSelected(tester, 'Tools');
      expect(find.byType(GeneralView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop navigation keeps arrow traversal after keyboard page changes',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => Align(
                    alignment: Alignment.topLeft,
                    child: IconButton(
                      onPressed: () {},
                      icon: const SizedBox.square(dimension: 24),
                    ),
                  ),
                ),
                NavigationItem(
                  glyph: AppGlyphs.proxies,
                  label: PageLabel.proxies,
                  builder: (_) => Align(
                    alignment: Alignment.topLeft,
                    child: IconButton(
                      onPressed: () {},
                      icon: const SizedBox.square(dimension: 24),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();
      expect(find.byType(DesktopNavigationBar), findsOneWidget);

      String? focusedDestination() {
        final focusNode = FocusManager.instance.primaryFocus;
        if (!_focusInTopBar() || focusNode == null) {
          return null;
        }
        for (final label in ['Dashboard', 'Proxies']) {
          if (focusNode.rect.contains(tester.getCenter(_destination(label)))) {
            return label;
          }
        }
        return null;
      }

      for (var i = 0; i < 30 && focusedDestination() == null; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focusedDestination(), 'Dashboard');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(focusedDestination(), 'Proxies');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(focusedDestination(), 'Dashboard');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(focusedDestination(), 'Proxies');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(container.read(currentPageLabelProvider), PageLabel.proxies);
      _expectSelected(tester, 'Proxies');
      expect(focusedDestination(), 'Proxies');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focusedDestination(), 'Dashboard');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(focusedDestination(), 'Dashboard');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(focusedDestination(), 'Proxies');
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    },
  );

  testWidgets('mobile bottom navigation keeps page and highlight consistent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget page(String label) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Text('page:$label'),
          Positioned(
            left: 200,
            bottom: 0,
            child: Builder(
              builder: (context) => Padding(
                padding: EdgeInsets.only(bottom: BottomInsetScope.of(context)),
                child: IconButton(
                  key: const ValueKey('content-action'),
                  onPressed: () {},
                  icon: const SizedBox.square(dimension: 24),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => page('dashboard'),
              ),
              NavigationItem(
                glyph: AppGlyphs.profiles,
                label: PageLabel.profiles,
                builder: (_) => page('profiles'),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => page('tools'),
              ),
              NavigationItem(
                glyph: AppGlyphs.proxies,
                label: PageLabel.logs,
                builder: (_) => page('logs'),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    expect(find.byType(FloatingNavigationBar), findsOneWidget);

    FloatingNavigationBar navBar() => tester.widget<FloatingNavigationBar>(
      find.byType(FloatingNavigationBar),
    );

    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    expect(navBar().selectedIndex, 2);
    expect(find.text('page:tools'), findsOneWidget);

    bool focusInNav() {
      final context = FocusManager.instance.primaryFocus?.context;
      return context?.findAncestorWidgetOfExactType<FloatingNavigationBar>() !=
          null;
    }

    for (var i = 0; i < 20 && !focusInNav(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusInNav(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.profiles);
    expect(navBar().selectedIndex, 1);
    expect(find.text('page:profiles'), findsOneWidget);

    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(_glyph(AppGlyphs.proxies));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(_glyph(AppGlyphs.profiles));
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.profiles);
    expect(navBar().selectedIndex, 1);
    expect(find.text('page:profiles'), findsOneWidget);
    expect(focusInNav(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final focusedIconButton = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<IconButton>();
    expect(
      focusedIconButton?.key,
      const ValueKey('content-action'),
      reason: 'up from the bottom bar must enter the current page',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page that leaves the navigation hands the screen to the '
      'first one until it returns', (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    NavigationItem item(Glyph glyph, PageLabel label) => NavigationItem(
      glyph: glyph,
      label: label,
      builder: (_) => Builder(
        builder: (context) => Text(
          'page:${label.name} active:${PageActivityScope.isActiveOf(context)}',
        ),
      ),
    );
    final dashboard = item(AppGlyphs.dashboard, PageLabel.dashboard);
    final proxies = item(AppGlyphs.proxies, PageLabel.proxies);
    final profiles = item(AppGlyphs.profiles, PageLabel.profiles);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWith(
          (ref) =>
              NavigationItemsState(value: ref.watch(_navigationItemsProvider)),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);
    final items = container.read(_navigationItemsProvider.notifier)
      ..set([dashboard, proxies, profiles]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    await tester.tap(_glyph(AppGlyphs.proxies));
    await tester.pumpAndSettle();

    int selectedIndex() => tester
        .widget<FloatingNavigationBar>(find.byType(FloatingNavigationBar))
        .selectedIndex;

    expect(selectedIndex(), 1);
    expect(find.text('page:proxies active:true'), findsOneWidget);

    items.set([dashboard, profiles]);
    await tester.pumpAndSettle();
    expect(selectedIndex(), 0);
    expect(find.text('page:dashboard active:true'), findsOneWidget);
    expect(find.textContaining('page:profiles'), findsNothing);
    expect(container.read(currentPageLabelProvider), PageLabel.proxies);

    items.set([dashboard, proxies, profiles]);
    await tester.pumpAndSettle();
    expect(selectedIndex(), 1);
    expect(find.text('page:proxies active:true'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page inserted before the current one leaves it on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    NavigationItem item(Glyph glyph, PageLabel label) => NavigationItem(
      glyph: glyph,
      label: label,
      builder: (_) => Center(child: Text('page:${label.name}')),
    );
    final dashboard = item(AppGlyphs.dashboard, PageLabel.dashboard);
    final proxies = item(AppGlyphs.proxies, PageLabel.proxies);
    final profiles = item(AppGlyphs.profiles, PageLabel.profiles);
    final tools = item(AppGlyphs.tools, PageLabel.tools);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWith(
          (ref) =>
              NavigationItemsState(value: ref.watch(_navigationItemsProvider)),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(tabAnimation: TabAnimation.fade));
    final items = container.read(_navigationItemsProvider.notifier)
      ..set([dashboard, profiles, tools]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pumpAndSettle();

    items.set([dashboard, proxies, profiles, tools]);
    await tester.pumpAndSettle();

    final page = find.text('page:tools');
    expect(page.hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: page, matching: find.byType(Opacity)).first,
          )
          .opacity,
      1,
    );
    expect(tester.getCenter(page).dx, 250);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a non-floating bottom bar leaves the page no bottom inset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget page(String label) {
      return Builder(
        builder: (context) =>
            Text('page:$label inset:${BottomInsetScope.of(context)}'),
      );
    }

    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => page('dashboard'),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => page('tools'),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(floatingNavigationBar: false));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    expect(find.byType(FloatingNavigationBar), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('page:dashboard inset:0.0'), findsOneWidget);

    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );

    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(floatingNavigationBar: true));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(FloatingNavigationBar), findsOneWidget);
    expect(find.textContaining('page:tools inset:'), findsOneWidget);
    expect(find.text('page:tools inset:0.0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dock over the system bar leaves the content one clearance', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(500, 800)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);

    double? inset;
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              for (final (glyph, label) in [
                (AppGlyphs.dashboard, PageLabel.dashboard),
                (AppGlyphs.tools, PageLabel.tools),
              ])
                NavigationItem(
                  glyph: glyph,
                  label: label,
                  builder: (_) => Scaffold(
                    title: label.name,
                    body: Builder(
                      builder: (context) {
                        inset = context.bottomInset;
                        return const SizedBox.expand(key: ValueKey('body'));
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();

    final dockInset = NavigationDock.insetOf(
      tester.element(find.byType(NavigationDock)),
    );
    final bodyBottom = tester
        .getRect(find.byKey(const ValueKey('body')))
        .bottom;
    expect(bodyBottom, 800);
    expect(bodyBottom - inset!, 800 - dockInset);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the fade tab switch cross-fades the pages in place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const Text('page:dashboard'),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const Text('page:tools'),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(tabAnimation: TabAnimation.fade));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    final start = tester.getTopLeft(find.text('page:dashboard')).dx;

    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    double opacityOf(String text) => tester
        .widget<Opacity>(
          find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
        )
        .opacity;
    expect(tester.getTopLeft(find.text('page:dashboard')).dx, start);
    expect(tester.getTopLeft(find.text('page:tools')).dx, start);
    expect(opacityOf('page:dashboard'), inExclusiveRange(0, 1));
    expect(
      opacityOf('page:dashboard') + opacityOf('page:tools'),
      moreOrLessEquals(1),
    );

    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    expect(tester.getTopLeft(find.text('page:tools')).dx, start);
    expect(tester.takeException(), isNull);
  });

  for (final animation in TabAnimation.values) {
    testWidgets('a ${animation.name} tab switch draws moving pages from '
        'snapshots and resting ones live', (tester) async {
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => const Text('page:dashboard'),
                ),
                NavigationItem(
                  glyph: AppGlyphs.tools,
                  label: PageLabel.tools,
                  builder: (_) => const Text('page:tools'),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(500, 800);
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(tabAnimation: animation));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();

      bool snapshots(String text) => tester
          .widget<SnapshotWidget>(
            find
                .ancestor(
                  of: find.text(text),
                  matching: find.byType(SnapshotWidget),
                )
                .first,
          )
          .controller
          .allowSnapshotting;

      expect(snapshots('page:dashboard'), isFalse);

      container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(snapshots('page:dashboard'), isTrue);
      expect(snapshots('page:tools'), isTrue);

      await tester.pumpAndSettle();
      expect(snapshots('page:tools'), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a far mobile page switch builds no page in between', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final inits = <PageLabel>[];
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              for (final (glyph, label) in [
                (AppGlyphs.dashboard, PageLabel.dashboard),
                (AppGlyphs.proxies, PageLabel.proxies),
                (AppGlyphs.profiles, PageLabel.profiles),
                (AppGlyphs.tools, PageLabel.tools),
              ])
                NavigationItem(
                  glyph: glyph,
                  label: label,
                  builder: (_) => _InitRecorder(label: label, inits: inits),
                ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('page:dashboard'), findsOneWidget);
    expect(find.text('page:tools'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('page:dashboard'), findsNothing);
    expect(find.text('page:tools'), findsOneWidget);

    await tester.tap(_glyph(AppGlyphs.dashboard));
    await tester.pumpAndSettle();
    expect(find.text('page:dashboard'), findsOneWidget);
    expect(inits.toSet(), {PageLabel.dashboard, PageLabel.tools});
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching home pages exits a generic search layer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var query = '';
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => Scaffold(
                  title: 'Search page',
                  searchState: AppBarSearchState(
                    onSearch: (value) {
                      query = value;
                    },
                  ),
                  body: const SizedBox(),
                ),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byGlyph(AppGlyphs.search));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'needle');
    expect(query, 'needle');

    await tester.tap(_glyph(AppGlyphs.tools));
    await tester.pumpAndSettle();
    expect(query, isEmpty);
    await tester.tap(_glyph(AppGlyphs.dashboard));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a page kept alive off screen stops asking for frames', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const SizedBox.shrink(),
              ),
              NavigationItem(
                glyph: AppGlyphs.profiles,
                label: PageLabel.profiles,
                builder: (_) => const Center(child: ActivityIndicator()),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();

    await tester.tap(_destination('Profiles'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.tap(_destination('Dashboard'));
    await tester.pumpAndSettle();

    expect(find.byType(ActivityIndicator, skipOffstage: false), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('desktop nested route inherits home page activity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var query = '';
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => _NestedSearchLauncher(
                  onSearch: (value) {
                    query = value;
                  },
                ),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open nested search'));
    await tester.pumpAndSettle();
    await tester.tap(find.byGlyph(AppGlyphs.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'needle');
    expect(query, 'needle');

    await tester.tap(_destination('Tools'));
    await tester.pumpAndSettle();
    expect(query, isEmpty);

    await tester.tap(_destination('Dashboard'));
    await tester.pumpAndSettle();

    expect(find.text('Nested search'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a desktop page left open reopens in the mobile layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final results = <String?>[];
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => _PageOpener(onClosed: results.add),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open page'));
    await tester.pumpAndSettle();
    expect(
      ModalRoute.of(tester.element(find.text('Sub page'))),
      isA<FadePageRoute<String>>(),
    );

    tester.view.physicalSize = const Size(500, 800);
    container.read(viewSizeProvider.notifier).value = const Size(500, 800);
    await tester.pumpAndSettle();

    expect(find.text('Sub page'), findsOneWidget);
    final reopened = tester.element(find.text('Sub page'));
    expect(ModalRoute.of(reopened), isA<CardPageRoute<String>>());
    expect(results, isEmpty);

    Navigator.of(reopened).pop('done');
    await tester.pumpAndSettle();

    expect(find.text('Sub page'), findsNothing);
    expect(results, ['done']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop tabbing past page content does not scroll the PageView',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Widget pageContent(String label) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('page:$label'),
              const SizedBox(height: 16),
              TextButton(onPressed: () {}, child: const Text('button')),
            ],
          ),
        );
      }

      final container = ProviderContainer(
        overrides: [
          navigationItemsStateProvider.overrideWithValue(
            NavigationItemsState(
              value: [
                NavigationItem(
                  glyph: AppGlyphs.dashboard,
                  label: PageLabel.dashboard,
                  builder: (_) => pageContent('dashboard'),
                ),
                NavigationItem(
                  glyph: AppGlyphs.profiles,
                  label: PageLabel.profiles,
                  builder: (_) => pageContent('profiles'),
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1200, 800);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(includeNavigatorKey: false, child: HomePage()),
        ),
      );
      await tester.pump();
      expect(find.byType(DesktopNavigationBar), findsOneWidget);

      // Visit another page so its content stays alive in the PageView cache.
      await tester.tap(_destination('Profiles'));
      await tester.pumpAndSettle();
      expect(container.read(currentPageLabelProvider), PageLabel.profiles);
      await tester.tap(_destination('Dashboard'));
      await tester.pumpAndSettle();
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);

      for (var i = 0; i < 40 && !_focusInTopBar(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          container.read(currentPageLabelProvider),
          PageLabel.dashboard,
          reason: 'tab $i flipped the page',
        );
      }
      expect(_focusInTopBar(), isTrue);
      expect(
        find.text('page:profiles').hitTestable(),
        findsNothing,
        reason: 'focus traversal scrolled the PageView to another page',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _ThemeManagedTestApp extends StatelessWidget {
  const _ThemeManagedTestApp();

  @override
  Widget build(BuildContext context) {
    return PrismApp(
      navigatorKey: globalState.navigatorKey,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        AppUiLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.delegate.supportedLocales,
      builder: (_, child) => ThemeManager(child: child!),
      home: const HomePage(),
    );
  }
}

class _StatefulContent extends StatefulWidget {
  const _StatefulContent();

  @override
  State<_StatefulContent> createState() => _StatefulContentState();
}

class _StatefulContentState extends State<_StatefulContent> {
  var _count = 0;

  @override
  Widget build(BuildContext context) {
    return TestRow(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: const SizedBox(width: 80),
      title: TextButton(
        onPressed: () {
          setState(() {
            _count++;
          });
        },
        child: Text('count: $_count'),
      ),
    );
  }
}

class _NestedSearchLauncher extends StatelessWidget {
  final ValueChanged<String> onSearch;

  const _NestedSearchLauncher({required this.onSearch});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        onPressed: () {
          Navigator.of(context).push(
            HostPageRoute(
              builder: (_) => Scaffold(
                title: 'Nested search',
                searchState: AppBarSearchState(onSearch: onSearch),
                body: const SizedBox(),
              ),
            ),
          );
        },
        child: const Text('Open nested search'),
      ),
    );
  }
}

class _PageOpener extends StatelessWidget {
  final ValueChanged<String?> onClosed;

  const _PageOpener({required this.onClosed});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        onPressed: () async {
          onClosed(
            await BaseNavigator.push<String>(
              context,
              const HostScaffold(body: Center(child: Text('Sub page'))),
            ),
          );
        },
        child: const Text('Open page'),
      ),
    );
  }
}

final _navigationItemsProvider =
    NotifierProvider<_NavigationItems, List<NavigationItem>>(
      _NavigationItems.new,
    );

class _NavigationItems extends Notifier<List<NavigationItem>> {
  @override
  List<NavigationItem> build() => const [];

  void set(List<NavigationItem> items) => state = items;
}

class _RejectedListener extends SetupAction {
  final requests = <bool>[];
  final response = Completer<void>();

  @override
  Future<void> setCoreRunning(bool running) {
    requests.add(running);
    return response.future;
  }
}

class _DashboardActions extends SetupAction {
  final requests = <Mode>[];
  final toggles = <bool>[];

  @override
  void changeMode(Mode mode) {
    requests.add(mode);
    super.changeMode(mode);
  }

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    toggles.add(running);
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return true;
  }
}

const _exitIp = '203.0.113.9';

class _ExitProbe extends OutboundIpProbe {
  final watches = <String>[];
  final refreshes = <String>[];

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState();

  @override
  void watch(String target) => watches.add(target);

  @override
  void unwatch(String target) {}

  @override
  void refresh(Iterable<String> targets) => refreshes.addAll(targets);

  void show(
    String? code, {
    String ip = _exitIp,
    String node = 'Tokyo 01',
    ProbePhase phase = ProbePhase.fresh,
  }) {
    final info = code == null ? null : IpInfo(ip: ip, countryCode: code);
    state = RoutedProbeState({
      routedOutbound: ProbeEntry(phase: phase, value: info),
      if (info != null) ...{
        'Another exit with the same address': ProbeEntry(
          phase: ProbePhase.fresh,
          value: info.copyWith(),
        ),
        node: ProbeEntry(phase: ProbePhase.fresh, value: info),
      },
    });
  }
}

class _HomeTestProfiles extends Profiles {
  final List<Profile> initial;

  _HomeTestProfiles(this.initial);

  @override
  List<Profile> build() => initial;
}

class _InitRecorder extends StatefulWidget {
  const _InitRecorder({required this.label, required this.inits});

  final PageLabel label;
  final List<PageLabel> inits;

  @override
  State<_InitRecorder> createState() => _InitRecorderState();
}

class _InitRecorderState extends State<_InitRecorder> {
  @override
  void initState() {
    super.initState();
    widget.inits.add(widget.label);
  }

  @override
  Widget build(BuildContext context) => Text('page:${widget.label.name}');
}
