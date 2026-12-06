import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import '../../app_spacing.dart';
import '../../app_typography.dart';

ListTileThemeData buildListTileTheme(AppColors colors) {
  return ListTileThemeData(
    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.space16),
    horizontalTitleGap: AppSpacing.space12,
    minTileHeight: 58,
    minVerticalPadding: 9,
    minLeadingWidth: 0,
    iconColor: colors.inkTertiary,
    selectedColor: colors.ink,
    titleTextStyle: AppTypography.body.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.ink,
    ),
    subtitleTextStyle: AppTypography.label.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.inkSecondary,
    ),
    leadingAndTrailingTextStyle: AppTypography.label.copyWith(
      color: colors.inkSecondary,
    ),
  );
}
