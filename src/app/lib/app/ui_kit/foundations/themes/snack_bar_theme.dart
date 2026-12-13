import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

SnackBarThemeData buildSnackBarTheme(AppColors colors) {
  return SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: colors.ink,
    contentTextStyle: AppTypography.body.copyWith(color: colors.background),
    actionTextColor: colors.primaryOnInk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.medium)),
    ),
    insetPadding: const EdgeInsets.fromLTRB(
      AppSpacing.screenMargin,
      0,
      AppSpacing.screenMargin,
      AppSpacing.space12,
    ),
  );
}
