import 'package:material_ui/material_ui.dart';

import '../../app_typography.dart';

FilledButtonThemeData buildFilledButtonTheme() {
  return FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      shape: const StadiumBorder(),
      textStyle: AppTypography.button,
    ),
  );
}
