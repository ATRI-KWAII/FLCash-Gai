import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// The fonts FlClash bundles, declared in its `pubspec.yaml`.
enum FontFamily {
  twEmoji('Twemoji'),
  jetBrainsMono('JetBrainsMono');

  final String value;

  const FontFamily(this.value);
}

extension FontFamilyTextStyle on TextStyle {
  TextStyle asPageTitle(BuildContext context) {
    if (!isDesktopPlatform || Theme.of(context).fontFamily != null) {
      return this;
    }
    final locale = Localizations.maybeLocaleOf(context);
    final traditional =
        locale?.scriptCode == 'Hant' ||
        const {'TW', 'HK', 'MO'}.contains(locale?.countryCode);
    return copyWith(
      fontFamily: 'Georgia',
      fontFamilyFallback: [
        'Noto Serif',
        'Liberation Serif',
        if (locale?.languageCode == 'zh')
          if (traditional) ...[
            'PMingLiU',
            'Songti TC',
            'Noto Serif CJK TC',
          ] else ...[
            'SimSun',
            'Songti SC',
            'Noto Serif CJK SC',
          ],
        ?fontFamily,
        ...?fontFamilyFallback,
      ],
    );
  }

  TextStyle get toJetBrainsMono =>
      copyWith(fontFamily: FontFamily.jetBrainsMono.value);
}
