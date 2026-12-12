import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

const _fieldHeight = 56.0;

InputDecorationThemeData buildInputDecorationTheme(AppColors colors) {
  final labelStyle = AppTypography.label.copyWith(
    fontWeight: FontWeight.w700,
    height: 20 / 13,
    color: colors.inkSecondary,
  );
  final helperStyle = AppTypography.smallLabel.copyWith(
    height: 17 / 12,
    color: colors.inkSecondary,
  );
  OutlineInputBorder fieldBorder(BorderSide side) => OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(_fieldHeight / 2)),
    borderSide: side,
  );
  return InputDecorationThemeData(
    filled: true,
    fillColor: colors.surface,
    border: fieldBorder(BorderSide(color: colors.line)),
    enabledBorder: fieldBorder(BorderSide(color: colors.line)),
    focusedBorder: fieldBorder(BorderSide(color: colors.primaryText, width: 2)),
    errorBorder: fieldBorder(BorderSide(color: colors.categoryRed)),
    focusedErrorBorder: fieldBorder(
      BorderSide(color: colors.categoryRed, width: 2),
    ),
    disabledBorder: fieldBorder(BorderSide(color: colors.line)),
    constraints: const BoxConstraints(minHeight: _fieldHeight),
    contentPadding: const EdgeInsetsDirectional.symmetric(
      horizontal: AppSpacing.space20,
      vertical: 9,
    ),
    labelStyle: labelStyle,
    floatingLabelStyle: labelStyle,
    helperStyle: helperStyle,
    errorStyle: helperStyle.copyWith(color: colors.categoryRed),
    counterStyle: helperStyle.copyWith(color: colors.inkTertiary),
  );
}
