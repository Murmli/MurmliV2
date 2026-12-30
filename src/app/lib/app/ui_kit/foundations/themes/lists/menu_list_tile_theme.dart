import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import '../../app_spacing.dart';
import '../../app_typography.dart';

ListTileThemeData buildMenuListTileTheme(
  AppColors colors,
  ListTileThemeData base,
) {
  return base.copyWith(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.small),
    ),
    horizontalTitleGap: 14,
    minTileHeight: 56,
    minVerticalPadding: AppSpacing.space8,
    minLeadingWidth: 0,
    iconColor: colors.inkSecondary,
    selectedColor: colors.ink,
    titleTextStyle: AppTypography.body.copyWith(
      fontWeight: FontWeight.w600,
      color: colors.ink,
    ),
    subtitleTextStyle: AppTypography.smallLabel.copyWith(
      color: colors.inkSecondary,
    ),
    leadingAndTrailingTextStyle: AppTypography.smallLabel.copyWith(
      color: colors.inkSecondary,
    ),
  );
}
