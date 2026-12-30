import 'package:material_ui/material_ui.dart';

abstract final class AppTypography {
  static const displayFontFamily = 'BricolageGrotesque';
  static const bodyFontFamily = 'PlusJakartaSans';

  /// From this text scale on, a row puts what it shows at its end below its
  /// title, because large text needs that width.
  static const double stackedRowTextScale = 1.5;

  // Bricolage Grotesque is variable with defaults wght 800 / opsz 96, so every
  // style pins its weight and matches the optical size to the font size.
  static const display = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 34,
    height: 38 / 34,
    letterSpacing: -0.34,
    fontVariations: [FontVariation.opticalSize(34)],
  );

  static const hero = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 36,
    height: 40 / 36,
    letterSpacing: -0.72,
    fontVariations: [FontVariation.opticalSize(36)],
  );

  static const brand = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 26,
    height: 1,
    fontVariations: [FontVariation.opticalSize(26)],
  );

  static const wordmark = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 26,
    height: 1,
    letterSpacing: -0.52,
    fontVariations: [FontVariation.opticalSize(26)],
  );

  static const title = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 24,
    height: 30 / 24,
    fontVariations: [FontVariation.opticalSize(24)],
  );

  static const dialogTitle = TextStyle(
    fontFamily: displayFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 22,
    height: 28 / 22,
    letterSpacing: 0,
    fontVariations: [FontVariation.opticalSize(22)],
  );

  static const heading = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 17,
    height: 24 / 17,
  );

  static const bodyLarge = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 24 / 16,
  );

  static const button = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    height: 24 / 16,
  );

  static const body = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 22 / 15,
  );

  static const label = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    height: 18 / 13,
  );

  static const smallLabel = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w600,
    fontSize: 12,
    height: 16 / 12,
  );

  // Views use these directly instead of through TextTheme, so they pin the
  // letter spacing Material adds to the theme roles.
  static const rowTitle = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w600,
    fontSize: 15,
    height: 20 / 15,
    letterSpacing: 0.25,
  );

  static const sectionTitle = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 13,
    height: 20 / 13,
    letterSpacing: 0.1,
  );

  static const rowDetail = TextStyle(
    fontFamily: bodyFontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.5,
  );
}
