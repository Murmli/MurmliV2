import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

SwitchThemeData buildSwitchTheme(AppColors colors) {
  return SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.selected) &&
              !states.contains(WidgetState.disabled)
          ? colors.surface
          : null,
    ),
  );
}
