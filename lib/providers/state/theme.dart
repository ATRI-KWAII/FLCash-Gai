part of '../state.dart';

typedef DynamicColorSeeds = ({
  Color? lightSeed,
  Color? darkSeed,
  Color accentColor,
});

extension DynamicColorSeedsExt on DynamicColorSeeds {
  Color seedOf(Brightness brightness) =>
      switch (brightness) {
        Brightness.light => lightSeed,
        Brightness.dark => darkSeed,
      } ??
      accentColor;
}

@Riverpod(keepAlive: true)
class DynamicColor extends _$DynamicColor {
  @override
  DynamicColorSeeds build() {
    return (
      lightSeed: null,
      darkSeed: null,
      accentColor: const Color(defaultPrimaryColor),
    );
  }

  void seed({Color? lightSeed, Color? darkSeed, required Color accentColor}) {
    state = (
      lightSeed: lightSeed,
      darkSeed: darkSeed,
      accentColor: accentColor,
    );
  }
}

const _terracotta = 0xFFAE472D;
const _paper = Color(0xFFF8F7F2);

extension DesktopNavigationColors on ColorScheme {
  Color get desktopNavigationSurface =>
      surface == _paper ? _paper : chromeSurface;
}

extension DesktopTheme on ThemeProps {
  // Existing installs store the stock blue explicitly. Keep it selectable
  // alongside terracotta without rewriting the saved palette on startup.
  ThemeProps get displayPalette {
    if (!isDesktopPlatform ||
        colorStyle != ColorStyle.vivid ||
        !intListEquality.equals(primaryColors, defaultPrimaryColors)) {
      return this;
    }
    return copyWith(
      primaryColor: primaryColor == defaultPrimaryColor
          ? _terracotta
          : primaryColor,
      primaryColors: const [_terracotta, ...defaultPrimaryColors],
    );
  }
}

@riverpod
ColorScheme genColorScheme(
  Ref ref,
  Brightness brightness, {
  Color? color,
  bool ignoreConfig = false,
  bool? pureBlack,
}) {
  final themeSetting = ref.watch(
    themeSettingProvider.select(
      (state) => (
        primaryColor: state.displayPalette.primaryColor,
        colorStyle: state.colorStyle,
        pureBlack: state.pureBlack,
      ),
    ),
  );
  final dynamicColor = ref.watch(dynamicColorProvider);
  final Color seedColor;
  if (color == null &&
      (ignoreConfig == true || themeSetting.primaryColor == null)) {
    seedColor = dynamicColor.seedOf(brightness);
  } else {
    seedColor = color ?? Color(themeSetting.primaryColor!);
  }
  final scheme = _cachedColorScheme(
    seedColor,
    brightness,
    themeSetting.colorStyle,
    pureBlack ?? themeSetting.pureBlack,
  );
  if (!isDesktopPlatform ||
      brightness != Brightness.light ||
      themeSetting.colorStyle != ColorStyle.vivid ||
      seedColor != const Color(_terracotta) ||
      (color == null && (ignoreConfig || themeSetting.primaryColor == null))) {
    return scheme;
  }
  return scheme.copyWith(
    surface: _paper,
    surfaceContainer: _paper,
    surfaceBright: const Color(0xFFFFFEFA),
    surfaceContainerLow: const Color(0xFFFAF9F5),
    surfaceContainerHigh: const Color(0xFFF0EFE8),
    surfaceContainerHighest: const Color(0xFFE9E7DE),
    onSurface: const Color(0xFF242420),
    onSurfaceVariant: const Color(0xFF68675E),
    outlineVariant: const Color(0xFFD6D4CA),
    secondary: const Color(0xFF32664C),
  );
}

const _maxCachedColorSchemes = 64;

final _colorSchemes = <(Color, Brightness, ColorStyle, bool), ColorScheme>{};

ColorScheme _cachedColorScheme(
  Color seedColor,
  Brightness brightness,
  ColorStyle style,
  bool pureBlack,
) {
  final key = (seedColor, brightness, style, pureBlack);
  final colorScheme =
      _colorSchemes.remove(key) ??
      seededColorScheme(
        seedColor: seedColor,
        brightness: brightness,
        style: style,
      ).toPureBlack(pureBlack);
  _colorSchemes[key] = colorScheme;
  if (_colorSchemes.length > _maxCachedColorSchemes) {
    _colorSchemes.remove(_colorSchemes.keys.first);
  }
  return colorScheme;
}

typedef WindowBlurRequest = ({bool enabled, Brightness brightness, Color tint});

@riverpod
WindowBlurRequest windowBlurRequest(Ref ref) {
  final enabled = ref.watch(
    themeSettingProvider.select((state) => state.sidebarBlur),
  );
  final brightness = ref.watch(currentBrightnessProvider);
  final colorScheme = ref.watch(genColorSchemeProvider(brightness));
  return (
    enabled: enabled,
    brightness: brightness,
    tint: colorScheme.surfaceContainer,
  );
}

@riverpod
Brightness currentBrightness(Ref ref) {
  final themeMode = ref.watch(
    themeSettingProvider.select((state) => state.themeMode),
  );
  final systemBrightness = ref.watch(systemBrightnessProvider);
  return switch (themeMode) {
    ThemeMode.system => systemBrightness,
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
  };
}
