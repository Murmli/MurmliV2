import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_typography.dart';

AppBarThemeData buildAppBarTheme(AppColors colors) {
  return AppBarThemeData(
    backgroundColor: colors.background,
    foregroundColor: colors.ink,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleTextStyle: AppTypography.title.copyWith(color: colors.ink),
  );
}
