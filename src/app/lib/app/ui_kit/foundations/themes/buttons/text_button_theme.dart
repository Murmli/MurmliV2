import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import '../../app_typography.dart';

TextButtonThemeData buildTextButtonTheme(AppColors colors) {
  return TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: colors.primaryText,
      textStyle: AppTypography.label.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}
