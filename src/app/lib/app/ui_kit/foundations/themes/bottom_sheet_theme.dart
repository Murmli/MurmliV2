import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_spacing.dart';

BottomSheetThemeData buildBottomSheetTheme(AppColors colors) {
  return BottomSheetThemeData(
    backgroundColor: colors.surface,
    surfaceTintColor: Colors.transparent,
    showDragHandle: true,
    dragHandleColor: colors.line,
    dragHandleSize: const Size(36, 4),
    modalBarrierColor: AppColors.scrim,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.featureCard),
      ),
    ),
  );
}
