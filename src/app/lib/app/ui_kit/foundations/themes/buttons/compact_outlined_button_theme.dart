import 'package:material_ui/material_ui.dart';

import 'compact_filled_button_theme.dart';

OutlinedButtonThemeData buildCompactOutlinedButtonTheme(BuildContext context) =>
    OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: compactButtonMinimumSize,
        textStyle: compactButtonTextStyle(context),
      ),
    );
