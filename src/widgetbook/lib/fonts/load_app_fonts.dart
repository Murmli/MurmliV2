import 'package:app/app/ui_kit/foundations/app_typography.dart';
import 'package:flutter/services.dart';

const _fontAssets = {
  AppTypography.displayFontFamily:
      'packages/app/assets/fonts/BricolageGrotesque.ttf',
  AppTypography.bodyFontFamily: 'packages/app/assets/fonts/PlusJakartaSans.ttf',
};

Future<void> loadAppFonts() async {
  for (final entry in _fontAssets.entries) {
    final loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
    await loader.load();
  }
}
