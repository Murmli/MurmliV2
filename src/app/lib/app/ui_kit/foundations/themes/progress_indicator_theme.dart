import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

ProgressIndicatorThemeData buildProgressIndicatorTheme(AppColors colors) {
  return ProgressIndicatorThemeData(color: colors.inkTertiary, strokeWidth: 2);
}
