import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

ChipThemeData buildChipTheme(AppColors colors) {
  return ChipThemeData(
    backgroundColor: colors.primarySoft,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    labelStyle: AppTypography.label.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.primaryText,
    ),
    iconTheme: IconThemeData(
      size: AppIconSize.small,
      color: colors.primaryText,
    ),
    padding: const EdgeInsetsDirectional.only(
      start: AppSpacing.space12,
      end: AppSpacing.space16,
    ),
    // Chip height is 32 plus the vertical label padding, giving 36.
    labelPadding: const EdgeInsetsDirectional.fromSTEB(
      AppSpacing.space8,
      2,
      0,
      2,
    ),
    avatarBoxConstraints: BoxConstraints.tight(const Size.square(18)),
  );
}
