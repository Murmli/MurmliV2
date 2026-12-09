import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import '../../app_spacing.dart';
import 'text_button_theme.dart';

TextButtonThemeData buildInlineTextButtonTheme(AppColors colors) {
  return TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, kMinInteractiveDimension),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.space4,
      ),
    ).merge(buildTextButtonTheme(colors).style),
  );
}
