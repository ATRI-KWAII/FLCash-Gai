import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/views/proxies/group_tabs.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/popup.dart' show PopupMenu;

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _ProxyActions extends ProxiesAction {
  final selections = <(String, String)>[];
  final tests = <String>[];

  @override
  void changeProxyDebounce(String groupName, String proxyName) {
    selections.add((groupName, proxyName));
  }

  @override
  Future<void> delayTestPageGroup(
    String groupName, {
    bool matchSearch = true,
  }) async {
    tests.add(groupName);
  }
}

const _nodes = [
  ('🇯🇵 Tokyo 01', 'Shadowsocks', 32),
  ('🇯🇵 Osaka 02', 'Trojan', 38),
  ('🇭🇰 Hong Kong 01', 'VLESS', 43),
  ('🇸🇬 Singapore 01', 'Shadowsocks', 68),
  ('🇰🇷 Seoul 01', 'Trojan', 55),
  ('🇹🇼 Taipei 01', 'VLESS', 52),
  ('🇺🇸 Los Angeles 01', 'Shadowsocks', 143),
  ('🇺🇸 San Jose 02', 'Trojan', 146),
  ('🇺🇸 Seattle 01', 'VLESS', 162),
  ('🇬🇧 London 01', 'Shadowsocks', 208),
  ('🇩🇪 Frankfurt 01', 'Trojan', 189),
  ('🇫🇷 Paris 01', 'VLESS', 202),
  ('🇦🇺 Sydney 01', 'Shadowsocks', 167),
  ('🇨🇦 Toronto 01', 'Trojan', 193),
  ('🇺🇸 New York 02', 'VLESS', 192),
];
const _url = 'https://probe.example/';

Future<ProviderContainer> pumpProxiesHome(
  WidgetTester tester, {
  Size size = const Size(1240, 800),
  double scale = 1,
  bool dark = false,
  Locale locale = const Locale('zh', 'CN'),
  ProxiesStyleProps style = const ProxiesStyleProps(type: ProxiesType.tab),
  List<Group>? groups,
  Map<String, String> selected = const {},
  Map<String, int>? delays,
  String? current,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  const channel = MethodChannel('window');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async => false);
  final previousPort = navigationPort;
  navigationPort = navigation;
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    navigationPort = previousPort;
  });
  groups ??= [
    for (final (name, type) in const [
      ('节点选择', GroupType.Selector),
      ('自动选择', GroupType.URLTest),
      ('流媒体', GroupType.Selector),
      ('海外服务', GroupType.Fallback),
    ])
      Group(
        name: name,
        type: type,
        hidden: false,
        now: _nodes.first.$1,
        testUrl: _url,
        all: [
          for (final (name, type, _) in _nodes) Proxy(name: name, type: type),
        ],
      ),
  ];
  final groupName = current ?? groups.firstOrNull?.name;
  final profile = Profile(
    id: 1,
    autoUpdateDuration: Duration.zero,
    currentGroupName: groupName,
    unfoldSet: {?groupName},
    selectedMap: selected,
  );
  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      themeSettingProvider.overrideWithBuild((_, _) => defaultThemeProps),
      appSettingProvider.overrideWithBuild(
        (_, _) => AppSettingProps(locale: locale.toString(), openLogs: true),
      ),
      proxiesStyleSettingProvider.overrideWithBuild((_, _) => style),
      proxiesActionProvider.overrideWith(_ProxyActions.new),
    ],
  );
  globalState.container = container;
  addTearDown(container.dispose);
  container.read(viewSizeProvider.notifier).value = size;
  container.read(currentPageLabelProvider.notifier).toPage(PageLabel.proxies);
  container.read(groupsProvider.notifier).value = groups;
  container.read(delayDataSourceProvider.notifier).value = {
    _url: delays ?? {for (final (name, _, ms) in _nodes) name: ms},
  };
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) => TestApp(
          locale: locale,
          theme: watchAppTheme(ref, dark ? Brightness.dark : Brightness.light),
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: const HomePage(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder _node(String name) => find.descendant(
  of: find.byType(ProxyCard),
  matching: find.text(name, findRichText: true),
);

Finder _tab(String name) => find.descendant(
  of: find.byType(GroupTabs),
  matching: find.text(name, findRichText: true),
);

Future<void> _tapProxyAction(WidgetTester tester, String label) async {
  final direct = find.byTooltip(label).hitTestable();
  if (direct.evaluate().isNotEmpty) {
    await tester.tap(direct);
    return;
  }
  await tester.tap(find.byTooltip('更多').hitTestable());
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).hitTestable());
}

Group _group(String name, int count) => Group(
  name: name,
  type: GroupType.Selector,
  hidden: false,
  testUrl: _url,
  all: [for (var i = 0; i < count; i++) Proxy(name: '$name-$i', type: 'ss')],
);

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  testWidgets('two aligned columns route selection and group tests once', (
    tester,
  ) async {
    final container = await pumpProxiesHome(tester);
    final actions =
        container.read(proxiesActionProvider.notifier) as _ProxyActions;
    final first = tester.getRect(find.text('32 ms'));
    final second = tester.getRect(find.text('38 ms'));
    final third = tester.getRect(find.text('43 ms'));
    final firstRow = tester.getRect(find.byType(ProxyCard).first);
    final secondRow = tester.getRect(find.byType(ProxyCard).at(1));
    final strip = tester.getRect(find.byType(GroupTabs));
    expect(firstRow.left, closeTo(strip.left, 1));
    expect(secondRow.right, closeTo(strip.right, 1));
    expect(firstRow.width, closeTo(secondRow.width, 1));
    expect(firstRow.right, lessThan(secondRow.left));
    expect(find.text('15'), findsOneWidget);
    expect(first.center.dy, second.center.dy);
    expect(first.right, lessThan(second.left));
    expect(third.top, greaterThan(first.bottom));
    expect(third.right, closeTo(first.right, 1));
    await tester.tap(_node('Osaka 02'));
    await tester.pumpAndSettle();
    expect(actions.selections, [('节点选择', '🇯🇵 Osaka 02')]);
    await tester.tap(_tab('自动选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('延迟测试').hitTestable());
    await tester.pumpAndSettle();
    expect(actions.tests, ['自动选择']);
    expect(actions.selections, hasLength(1));
  }, variant: windows);

  testWidgets('narrow dark large type reflows without changing view settings', (
    tester,
  ) async {
    const style = ProxiesStyleProps(
      type: ProxiesType.tab,
      cardType: ProxyCardType.compact,
      sortType: ProxiesSortType.name,
    );
    final container = await pumpProxiesHome(
      tester,
      style: style,
      size: const Size(740, 740),
      scale: 1.4,
      dark: true,
    );
    final first = tester.getRect(find.text('32 ms'));
    final second = tester.getRect(find.text('38 ms'));
    expect(second.top, greaterThan(first.bottom));
    expect(second.right, closeTo(first.right, 1));
    const wide = Size(1800, 900);
    tester.view.physicalSize = wide;
    container.read(viewSizeProvider.notifier).value = wide;
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('32 ms')).dy,
      tester.getCenter(find.text('38 ms')).dy,
    );
    expect(container.read(shownPageLabelProvider), PageLabel.proxies);
    expect(container.read(proxiesStyleSettingProvider), style);
  }, variant: windows);

  for (final type in ProxiesType.values) {
    testWidgets('empty ${type.name} view recovers as groups arrive', (
      tester,
    ) async {
      final container = await pumpProxiesHome(
        tester,
        style: ProxiesStyleProps(type: type),
        groups: const [],
        current: 'A',
      );
      expect(find.text('暂无代理'), findsOneWidget);
      expect(find.byType(ProxyCard), findsNothing);
      container.read(groupsProvider.notifier).value = [_group('A', 4)];
      await tester.pumpAndSettle();
      expect(find.text('暂无代理'), findsNothing);
      expect(_node('A-0').hitTestable(), findsOneWidget);
    }, variant: windows);

    testWidgets('${type.name} loads nearby rows and locates a distant choice', (
      tester,
    ) async {
      await pumpProxiesHome(
        tester,
        groups: [_group('A', 2000), _group('B', 40), _group('C', 20)],
        style: ProxiesStyleProps(type: type),
        selected: const {'A': 'A-811'},
      );
      final rows = find.byType(ProxyCard, skipOffstage: false);
      expect(rows.evaluate().length, lessThan(100));
      expect(_node('A-811'), findsNothing);
      final start = tester.getCenter(_node('A-0'));
      expect(tester.getCenter(_node('A-1')).dy, start.dy);
      expect(tester.getCenter(_node('A-2')).dy, greaterThan(start.dy));
      await _tapProxyAction(tester, '滚动到已选');
      await tester.pumpAndSettle();
      expect(_node('A-811').hitTestable(), findsOneWidget);
      expect(_node('A-0'), findsNothing);
      expect(rows.evaluate().length, lessThan(100));
      if (type == ProxiesType.tab) {
        final before = tester.getCenter(_node('A-811')).dy;
        await tester.tap(_tab('C'));
        await tester.pumpAndSettle();
        expect(_node('C-0').hitTestable(), findsOneWidget);
        await tester.tap(_tab('A'));
        await tester.pumpAndSettle();
        expect(tester.getCenter(_node('A-811')).dy, closeTo(before, 1));
      }
    }, variant: windows);
  }

  testWidgets('the menu changes sort and view while keeping expanded groups', (
    tester,
  ) async {
    final container = await pumpProxiesHome(
      tester,
      groups: [_group('A', 40), _group('B', 12)],
    );
    Future<void> choose(String setting, String option) async {
      await tester.tap(
        find.descendant(
          of: find.byType(ProxiesView),
          matching: find.byTooltip('更多'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(setting));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
    }

    await choose('排序', '名称');
    await choose('风格', '列表');
    expect(container.read(proxiesStyleSettingProvider).type, ProxiesType.list);
    expect(
      container.read(proxiesStyleSettingProvider).sortType,
      ProxiesSortType.name,
    );
    expect(_node('A-0').hitTestable(), findsOneWidget);
    await tester.tap(_tab('B'));
    await tester.pumpAndSettle();
    expect(_node('B-0').hitTestable(), findsOneWidget);
    expect(container.read(unfoldSetProvider), {'A', 'B'});
    await choose('风格', '标签页');
    expect(container.read(proxiesStyleSettingProvider).type, ProxiesType.tab);
    expect(container.read(unfoldSetProvider), {'A', 'B'});
  }, variant: windows);

  testWidgets('density and column preferences work in both desktop views', (
    tester,
  ) async {
    final container = await pumpProxiesHome(
      tester,
      size: const Size(940, 760),
      groups: [_group('A', 42)],
    );
    final style = container.read(proxiesStyleSettingProvider.notifier);
    for (final type in ProxiesType.values) {
      style.update(
        (state) => state.copyWith(
          type: type,
          layout: ProxiesLayout.tight,
          cardType: ProxyCardType.compact,
        ),
      );
      await tester.pumpAndSettle();
      final compact = tester.getSize(find.byType(ProxyCard).first);
      expect(
        tester.getCenter(_node('A-0')).dy,
        tester.getCenter(_node('A-1')).dy,
      );
      style.update(
        (state) => state.copyWith(
          layout: ProxiesLayout.loose,
          cardType: ProxyCardType.loose,
        ),
      );
      await tester.pumpAndSettle();
      final loose = tester.getSize(find.byType(ProxyCard).first);
      expect(loose.height, greaterThan(compact.height));
      expect(loose.width, greaterThan(compact.width));
      expect(
        tester.getCenter(_node('A-0')).dy,
        lessThan(tester.getCenter(_node('A-1')).dy),
      );
    }
  }, variant: windows);

  testWidgets('empty groups do not dispatch delay tests in either view', (
    tester,
  ) async {
    final container = await pumpProxiesHome(tester, groups: [_group('A', 0)]);
    final actions =
        container.read(proxiesActionProvider.notifier) as _ProxyActions;
    expect(find.text('策略组为空'), findsOneWidget);
    await tester.tap(find.byTooltip('延迟测试'), warnIfMissed: false);
    await tester.tap(find.byTooltip('列表').hitTestable());
    await tester.pumpAndSettle();
    expect(container.read(proxiesStyleSettingProvider).type, ProxiesType.list);
    await tester.tap(find.byTooltip('延迟测试'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(actions.tests, isEmpty);
    expect(actions.selections, isEmpty);
  }, variant: windows);

  testWidgets('large translated labels keep the current group accessible', (
    tester,
  ) async {
    final name = 'Réseau international ' * 12;
    final selected = '$name-2';
    final container = await pumpProxiesHome(
      tester,
      locale: const Locale('fr'),
      size: const Size(760, 780),
      scale: 1.5,
      style: const ProxiesStyleProps(type: ProxiesType.list),
      groups: [_group(name, 20), _group('B', 2)],
      selected: {name: selected},
    );
    expect(_node(selected).hitTestable(), findsOneWidget);
    await tester.tap(_node(selected));
    await tester.pumpAndSettle();
    final actions =
        container.read(proxiesActionProvider.notifier) as _ProxyActions;
    expect(actions.selections, [(name, selected)]);
  }, variant: windows);

  testWidgets('reduced motion switches distant groups without a slide', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await pumpProxiesHome(
      tester,
      groups: [_group('A', 4), _group('B', 4), _group('C', 4)],
    );
    await tester.tap(_tab('C'));
    await tester.pump();
    expect(_node('C-0').hitTestable(), findsOneWidget);
  }, variant: windows);

  testWidgets(
    'overflow follows the group name when the underlying list changes',
    (tester) async {
      const last = 'Policy group 39';
      final container = await pumpProxiesHome(
        tester,
        groups: [for (var i = 0; i < 40; i++) _group('Policy group $i', 5)],
      );
      expect(_tab(last).hitTestable(), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(GroupTabs),
          matching: find.byTooltip('策略组'),
        ),
      );
      await tester.pumpAndSettle();
      final menu = find.byType(PopupMenu);
      final item = find.descendant(of: menu, matching: find.text(last));
      final scrollable = find.descendant(
        of: menu,
        matching: find.byType(Scrollable),
      );
      tester
          .state<ScrollableState>(scrollable)
          .position
          .jumpTo(
            tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
          );
      await tester.pumpAndSettle();
      container.read(groupsProvider.notifier).value = [
        for (var i = 0; i < 40; i++)
          if (i != 2) _group('Policy group $i', 5),
      ];
      await tester.pump();
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(_tab(last).hitTestable(), findsOneWidget);
      expect(_node('$last-0').hitTestable(), findsOneWidget);
      expect(container.read(currentProfileProvider)?.currentGroupName, last);
    },
    variant: windows,
  );
}
