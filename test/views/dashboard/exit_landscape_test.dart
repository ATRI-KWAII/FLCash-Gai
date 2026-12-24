import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/dashboard/widgets/exit_landscape.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';

const _folder = 'assets/images/shanlan';

class _MissingPrints extends CachingAssetBundle {
  final requests = <String>[];

  @override
  Future<ByteData> load(String key) async {
    if (!key.startsWith('$_folder/')) return rootBundle.load(key);
    requests.add(key);
    throw FlutterError('Missing $key');
  }
}

Widget _landscape(
  String? country, {
  bool running = true,
  bool reducedMotion = false,
  bool dark = false,
  double width = 435,
  double pixelRatio = 1,
  AssetBundle? bundle,
  VoidCallback? onTap,
}) => TestApp(
  theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
  child: Center(
    child: SizedBox(
      width: width,
      child: DefaultAssetBundle(
        bundle: bundle ?? rootBundle,
        child: MediaQuery(
          data: MediaQueryData(
            disableAnimations: reducedMotion,
            devicePixelRatio: pixelRatio,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                ),
              ),
              ExitLandscape(countryCode: country, running: running),
            ],
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('only the active scene resolves at the display density', (
    tester,
  ) async {
    await tester.pumpWidget(_landscape('JP'));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.excludeFromSemantics, isTrue);
    final source = image.image as ResizeImage;
    expect(source.imageProvider, const AssetImage('$_folder/jp.webp'));
    expect(source.width, inInclusiveRange(435, 482));
    expect(tester.getSize(find.byType(ExitLandscape)), const Size(435, 145));
    final state = tester.state(find.byType(Image));
    await tester.pumpWidget(_landscape('jp'));
    expect(tester.state(find.byType(Image)), same(state));
    expect(tester.widget<Image>(find.byType(Image)).image, source);
    await tester.pumpWidget(_landscape('JP', width: 645, pixelRatio: 2.5));
    final retina =
        tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(retina.width, 1290);
  });

  testWidgets('crossfades regions and drops pending images on invalidation', (
    tester,
  ) async {
    await tester.pumpWidget(_landscape('JP'));
    await tester.pumpWidget(_landscape('HK'));
    await tester.pump(const Duration(milliseconds: 90));
    for (final scene in ['jp', 'hk']) {
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(ValueKey('$_folder/$scene.webp')),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, allOf(greaterThan(0), lessThan(1)));
    }
    await tester.pumpWidget(_landscape('SG'));
    await tester.pumpWidget(_landscape(null));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('$_folder/default.webp')), findsOneWidget);
    await tester.pumpWidget(_landscape('SG'));
    await tester.pumpWidget(_landscape('HK', reducedMotion: true));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('$_folder/hk.webp')), findsOneWidget);
    await tester.pumpWidget(_landscape('HK', running: false));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('$_folder/offline.webp')), findsOneWidget);
  });

  testWidgets('rapid returns never resurrect an older print', (tester) async {
    await tester.pumpWidget(_landscape('JP'));
    for (final code in ['HK', 'US', 'JP', 'US', 'JP', 'SG']) {
      await tester.pumpWidget(_landscape(code));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(Image).evaluate().length, lessThanOrEqualTo(2));
      expect(
        find.byKey(ValueKey('$_folder/${code.toLowerCase()}.webp')),
        findsOneWidget,
      );
    }
    await tester.pump(commonDuration);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('$_folder/sg.webp')), findsOneWidget);
    await tester.pumpWidget(_landscape('JP'));
    await tester.pumpWidget(_landscape('SG', running: false));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('$_folder/offline.webp')), findsOneWidget);
  });

  testWidgets('missing regional and generic prints leave controls usable', (
    tester,
  ) async {
    final bundle = _MissingPrints();
    var taps = 0;
    await tester.pumpWidget(
      _landscape('GB', bundle: bundle, dark: true, onTap: () => taps++),
    );
    await tester.pumpAndSettle();
    expect(bundle.requests, ['$_folder/gb.webp', '$_folder/default.webp']);
    expect(find.byType(RawImage), findsNothing);
    expect(find.byType(ColorFiltered), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(ExitLandscape)));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the night moon is bright without filling the paper edge', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(_landscape('GB', dark: true));
    await tester.runAsync(
      () => precacheImage(
        const ResizeImage(AssetImage('$_folder/offline.webp'), width: 480),
        tester.element(find.byType(ExitLandscape)),
      ),
    );
    await tester.pumpWidget(
      _landscape(
        'GB',
        running: false,
        dark: true,
        width: 480,
        onTap: () => taps++,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(ExitLandscape)));
    expect(taps, 1);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.descendant(
        of: find.byType(ExitLandscape),
        matching: find.byType(RepaintBoundary),
      ),
    );
    await tester.runAsync(() async {
      final frame = await boundary.toImage();
      try {
        final pixels = (await frame.toByteData())!;
        final x = (frame.width * 0.77).floor();
        final y = (frame.height * 0.222).floor();
        final moon = 4 * (y * frame.width + x);
        expect(pixels.getUint8(moon), greaterThan(160));
        expect(pixels.getUint8(3), 0);
      } finally {
        frame.dispose();
      }
    });
  });
}
