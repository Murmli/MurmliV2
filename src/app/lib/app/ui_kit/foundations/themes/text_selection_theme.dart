import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

const _selectionAlpha = 0.3;

TextSelectionThemeData buildTextSelectionTheme(AppColors colors) {
  return TextSelectionThemeData(
    cursorColor: colors.primary,
    selectionColor: colors.primary.withValues(alpha: _selectionAlpha),
    selectionHandleColor: colors.primary,
  );
}
