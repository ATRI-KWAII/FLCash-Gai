import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

const _regions = {'jp', 'hk', 'sg', 'kr', 'au', 'gb', 'fr', 'de', 'us'};

// The preview's invert(1) hue-rotate(180deg) in one pass, preserving alpha.
// dart format off
const _nightInk = ColorFilter.matrix([
   0.574, -1.430, -0.144, 0, 255,
  -0.426, -0.430, -0.144, 0, 255,
  -0.426, -1.430,  0.856, 0, 255,
       0,      0,      0, 1,   0,
]);
// dart format on

const _moon = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment(0.54, -0.556),
    radius: 0.0744,
    colors: [Color(0xff2b2319), Color(0x002b2319)],
    stops: [0.91, 1],
  ),
);

class ExitLandscape extends StatelessWidget {
  const ExitLandscape({
    super.key,
    required this.countryCode,
    required this.running,
  });

  final String? countryCode;
  final bool running;

  String get _scene {
    if (!running) return 'offline';
    final code = countryCode?.toLowerCase();
    return code != null && _regions.contains(code) ? code : 'default';
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AspectRatio(
        aspectRatio: 3,
        child: RepaintBoundary(child: WidthBuilder(builder: _buildArtwork)),
      ),
    );
  }

  Widget _buildArtwork(BuildContext context, double width) {
    final pixels = width * MediaQuery.devicePixelRatioOf(context);
    // Share a decode across small steps of a window resize.
    final cacheWidth = ((pixels / 48).ceil() * 48).clamp(1, 1290);
    final dark = context.colorScheme.brightness == Brightness.dark;
    final image = _image(_scene, cacheWidth, dark);
    final animate =
        running && countryCode != null && !context.disableAnimations;
    final artwork = animate ? _PrintFade(image) : image;
    return dark
        ? ColorFiltered(colorFilter: _nightInk, child: artwork)
        : artwork;
  }

  static Image _image(String scene, int cacheWidth, bool dark) {
    final asset = 'assets/images/shanlan/$scene.webp';
    return Image.asset(
      asset,
      key: ValueKey(asset),
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      frameBuilder: dark && scene == 'offline'
          ? (_, child, frame, _) => frame == null
                ? child
                : DecoratedBox(decoration: _moon, child: child)
          : null,
      errorBuilder: (_, _, _) => scene == 'default'
          ? const SizedBox.shrink()
          : _image('default', cacheWidth, dark),
    );
  }
}

class _PrintFade extends StatefulWidget {
  const _PrintFade(this.image);

  final Image image;

  @override
  State<_PrintFade> createState() => _PrintFadeState();
}

class _PrintFadeState extends State<_PrintFade>
    with SingleTickerProviderStateMixin {
  Image? _outgoing;
  late final _controller =
      AnimationController(duration: commonDuration, vsync: this, value: 1)
        ..addStatusListener((status) {
          if (status.isCompleted) setState(() => _outgoing = null);
        });
  late final _opacity = _controller.drive(CurveTween(curve: Curves.easeInOut));

  @override
  void didUpdateWidget(_PrintFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.image.key == oldWidget.image.key) return;
    final reversing = widget.image.key == _outgoing?.key;
    _outgoing = oldWidget.image;
    _controller.forward(from: reversing ? 1 - _controller.value : 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_outgoing case final previous?)
          FadeTransition(
            key: ValueKey(previous.key),
            opacity: ReverseAnimation(_opacity),
            child: previous,
          ),
        FadeTransition(
          key: ValueKey(widget.image.key),
          opacity: _opacity,
          child: widget.image,
        ),
      ],
    );
  }
}
