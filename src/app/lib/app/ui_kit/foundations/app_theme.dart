import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_typography.dart';
import 'themes/app_bar_theme.dart';
import 'themes/bottom_sheet_theme.dart';
import 'themes/buttons/filled_button_theme.dart';
import 'themes/buttons/outlined_button_theme.dart';
import 'themes/buttons/text_button_theme.dart';
import 'themes/chip_theme.dart';
import 'themes/dialog_theme.dart';
import 'themes/divider_theme.dart';
import 'themes/input_decoration_theme.dart';
import 'themes/lists/list_tile_theme.dart';
import 'themes/progress_indicator_theme.dart';
import 'themes/snack_bar_theme.dart';
import 'themes/switch_theme.dart';
import 'themes/text_selection_theme.dart';

abstract final class AppTheme {
  static final light = _build(AppColors.light, Brightness.light);
  static final dark = _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors colors, Brightness brightness) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      primaryContainer: colors.primarySoft,
      onPrimaryContainer: colors.primaryText,
      secondary: colors.primaryText,
      onSecondary: colors.surface,
      secondaryContainer: colors.primarySoft,
      onSecondaryContainer: colors.primaryText,
      error: colors.categoryRed,
      onError: colors.surface,
      errorContainer: colors.categoryRedSoft,
      onErrorContainer: colors.categoryRed,
      surface: colors.surface,
      onSurface: colors.ink,
      onSurfaceVariant: colors.inkSecondary,
      surfaceContainerLowest: colors.background,
      surfaceContainerLow: colors.background,
      surfaceContainer: colors.surface,
      surfaceContainerHigh: colors.surfaceSecondary,
      surfaceContainerHighest: colors.surfaceSecondary,
      outline: colors.inkTertiary,
      outlineVariant: colors.line,
      shadow: Colors.black,
      inverseSurface: colors.ink,
      onInverseSurface: colors.background,
      inversePrimary: colors.primarySoft,
    );
    final textTheme = TextTheme(
      displayMedium: AppTypography.hero,
      displaySmall: AppTypography.display,
      headlineSmall: AppTypography.title,
      titleLarge: AppTypography.title,
      titleMedium: AppTypography.heading,
      titleSmall: AppTypography.label,
      bodyLarge: AppTypography.bodyLarge,
      bodyMedium: AppTypography.body,
      bodySmall: AppTypography.smallLabel.copyWith(fontWeight: FontWeight.w500),
      labelLarge: AppTypography.label,
      labelMedium: AppTypography.label,
      labelSmall: AppTypography.smallLabel,
    ).apply(bodyColor: colors.ink, displayColor: colors.ink);

    return ThemeData(
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      fontFamily: AppTypography.bodyFontFamily,
      textTheme: textTheme,
      dividerColor: colors.line,
      appBarTheme: buildAppBarTheme(colors),
      filledButtonTheme: buildFilledButtonTheme(),
      outlinedButtonTheme: buildOutlinedButtonTheme(colors),
      textButtonTheme: buildTextButtonTheme(colors),
      dividerTheme: buildDividerTheme(colors),
      listTileTheme: buildListTileTheme(colors),
      chipTheme: buildChipTheme(colors),
      dialogTheme: buildDialogTheme(colors),
      bottomSheetTheme: buildBottomSheetTheme(colors),
      progressIndicatorTheme: buildProgressIndicatorTheme(colors),
      switchTheme: buildSwitchTheme(colors),
      snackBarTheme: buildSnackBarTheme(colors),
      inputDecorationTheme: buildInputDecorationTheme(colors),
      textSelectionTheme: buildTextSelectionTheme(colors),
      extensions: [colors],
    );
  }
}
