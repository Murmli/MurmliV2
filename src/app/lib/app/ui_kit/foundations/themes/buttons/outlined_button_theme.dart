import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import '../../app_typography.dart';

OutlinedButtonThemeData buildOutlinedButtonTheme(AppColors colors) {
  return OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      shape: const StadiumBorder(),
      textStyle: AppTypography.button,
      foregroundColor: colors.ink,
      backgroundColor: colors.surface,
      side: BorderSide(color: colors.line),
    ),
  );
}
