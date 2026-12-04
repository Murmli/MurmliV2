import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_spacing.dart';

DialogThemeData buildDialogTheme(AppColors colors) {
  return DialogThemeData(
    backgroundColor: colors.surface,
    surfaceTintColor: Colors.transparent,
    barrierColor: AppColors.scrim,
    insetPadding: const EdgeInsets.all(AppSpacing.space24),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.featureCard)),
    ),
  );
}
