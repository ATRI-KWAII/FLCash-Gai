import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/group_tabs.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

void main() {
  testWidgets('a keyboard choice follows the list selection exactly once', (
    tester,
  ) async {
    final controller = TabController(length: 2, vsync: tester);
    addTearDown(controller.dispose);
    final choices = <int>[];
    await tester.pumpWidget(
      TestApp(
        child: HostScaffold(
          body: GroupTabs(
            desktop: true,
            controller: controller,
            groups: const [
              Group(type: GroupType.Selector, name: 'First'),
              Group(type: GroupType.Selector, name: 'Second'),
            ],
            onSelected: choices.add,
          ),
        ),
      ),
    );
    final second = find.text('Second');
    Focus.of(tester.element(second)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(choices, [1]);
    expect(controller.index, 0);

    controller.index = choices.single;
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(second),
      isSemantics(isSelected: true, isButton: true, isFocused: true),
    );
  });

  testWidgets('a long current group stays visible as the strip narrows', (
    tester,
  ) async {
    const name = 'A group with a name much longer than the whole window';
    final groups = [
      for (var i = 0; i < 200; i++)
        Group(type: GroupType.Selector, name: i == 160 ? name : 'Group $i'),
    ];
    final controller = TabController(
      length: groups.length,
      initialIndex: 160,
      vsync: tester,
    );
    addTearDown(controller.dispose);
    for (final width in [760.0, 340.0]) {
      await tester.pumpWidget(
        TestApp(
          child: HostScaffold(
            body: SizedBox(
              width: width,
              child: MediaQuery(
                data: const MediaQueryData(
                  textScaler: TextScaler.linear(1.5),
                  disableAnimations: true,
                ),
                child: GroupTabs(
                  desktop: true,
                  controller: controller,
                  groups: groups,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final current = tester.getRect(find.text(name));
      final more = tester.getRect(find.byGlyph(AppGlyphs.chevronDown));
      expect(current.left, greaterThanOrEqualTo(0));
      expect(current.right, lessThan(more.left));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == name,
        ),
        findsOneWidget,
      );
      expect(find.text('Group 0'), findsNothing);
      expect(find.text('Group 199'), findsNothing);
    }
  });
}
