import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _url = 'https://probe.example/';
const _first = '🇸🇬 Tokyo 01';
const _second = 'Paris 02';
const _nodes = [
  Proxy(name: _first, type: 'Trojan'),
  Proxy(name: _second, type: 'Shadowsocks'),
];

class _Actions extends ProxiesAction {
  final selections = <(String, String)>[];
  final probes = <(String, String?)>[];

  @override
  void changeProxyDebounce(String groupName, String proxyName) {
    selections.add((groupName, proxyName));
  }

  @override
  Future<void> proxyDelayTest(Proxy proxy, [String? testUrl]) async {
    probes.add((proxy.name, testUrl));
  }
}

void main() {
  late ProviderContainer container;

  Future<_Actions> pumpRows(
    WidgetTester tester, {
    GroupType type = GroupType.Selector,
    String preferred = _second,
    List<Proxy> nodes = _nodes,
    Map<String, int> delays = const {_first: 34},
    double scale = 1,
    double width = 548,
  }) async {
    final profile = Profile.normal().copyWith(
      selectedMap: {'group': preferred},
    );
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        proxiesActionProvider.overrideWith(_Actions.new),
        delayDataSourceProvider.overrideWithBuild((_, _) => {_url: delays}),
      ],
    );
    globalState.container = container;
    addTearDown(container.dispose);
    container.read(groupsProvider.notifier).value = [
      Group(name: 'group', type: type, now: _first, all: nodes),
    ];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Column(
              children: [
                for (final proxy in nodes)
                  SizedBox(
                    width: width,
                    height: 52 * scale,
                    child: ProxyCard(
                      key: ValueKey(proxy.name),
                      desktop: true,
                      groupName: 'group',
                      groupType: type,
                      testUrl: _url,
                      proxy: proxy,
                      type: ProxyCardType.compact,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container.read(proxiesActionProvider.notifier) as _Actions;
  }

  Finder inRow(String name, Finder child) =>
      find.descendant(of: find.byKey(ValueKey(name)), matching: child);

  testWidgets('only the explicit flag is separated from the selectable name', (
    tester,
  ) async {
    final actions = await pumpRows(tester);
    expect(find.text('SG'), findsOneWidget);
    expect(find.text('JP'), findsNothing);
    expect(find.text('FR'), findsNothing);
    expect(find.text('Trojan', findRichText: true), findsOneWidget);
    expect(inRow(_second, find.byGlyph(AppGlyphs.check)), findsOneWidget);
    expect(find.byGlyph(AppGlyphs.pin), findsNothing);
    await tester.tap(find.text('Tokyo 01', findRichText: true));
    expect(actions.selections, [('group', _first)]);
    expect(actions.probes, isEmpty);
  });

  for (final type in [GroupType.URLTest, GroupType.Fallback]) {
    testWidgets('${type.name} marks the actual route and toggles preference', (
      tester,
    ) async {
      final actions = await pumpRows(tester, type: type);
      expect(inRow(_first, find.byGlyph(AppGlyphs.check)), findsOneWidget);
      expect(inRow(_second, find.byGlyph(AppGlyphs.pin)), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Preferred')), findsWidgets);
      await tester.tap(find.text(_second, findRichText: true));
      expect(actions.selections, [('group', '')]);
      await tester.tap(find.text('Tokyo 01', findRichText: true));
      expect(actions.selections, [('group', ''), ('group', _first)]);
      expect(actions.probes, isEmpty);
    });
  }

  testWidgets('long names keep a full tooltip, both marks and a delay', (
    tester,
  ) async {
    final name = '🇯🇵 ${'long ' * 25}node';
    await pumpRows(
      tester,
      type: GroupType.URLTest,
      nodes: [Proxy(name: name, type: 'Shadowsocks')],
      preferred: name,
      delays: {name: 183},
      width: 320,
      scale: 1.6,
    );
    final group = container.read(groupsProvider).single;
    container.read(groupsProvider.notifier).value = [group.copyWith(now: name)];
    await tester.pumpAndSettle();
    expect(find.byGlyph(AppGlyphs.check), findsOneWidget);
    expect(find.byGlyph(AppGlyphs.pin), findsOneWidget);
    expect(find.text('183 ms'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('JP')));
    await tester.pump();
    expect(find.byTooltip(name), findsOneWidget);
  });

  testWidgets('queued and running probes cannot select the row or fire twice', (
    tester,
  ) async {
    final actions = await pumpRows(tester);
    final pending = container.read(pendingDelayTestsProvider.notifier);
    final key = delayTestKey(_url, _first);
    expect(inRow(_second, find.byGlyph(AppGlyphs.bolt)), findsOneWidget);
    await tester.tap(find.text('34 ms'));
    pending.apply(acquired: [key]);
    await tester.pump();
    expect(find.text('34 ms'), findsNothing);
    await tester.tap(find.byGlyph(AppGlyphs.clock));
    pending.apply(started: [key]);
    await tester.pump();
    await tester.tap(find.byType(ActivityIndicator));
    pending.apply(finished: [key]);
    await tester.pumpAndSettle();
    expect(find.text('34 ms'), findsOneWidget);
    expect(actions.probes, [(_first, _url)]);
    expect(actions.selections, isEmpty);
  });

  testWidgets('timeout and failure are readable and can be tested by key', (
    tester,
  ) async {
    final actions = await pumpRows(
      tester,
      delays: const {_first: delayTimedOutValue, _second: -2},
    );
    expect(find.text('Timeout'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isA<SkipTraversalFocusNode>());
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions.probes, [(_first, _url)]);
    expect(actions.selections, isEmpty);
  });
}
