import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';
import 'compact_filled_button_theme.dart';

TextButtonThemeData buildCompactTextButtonTheme(BuildContext context) =>
    TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: compactButtonMinimumSize,
        textStyle: compactButtonTextStyle(context),
        foregroundColor: context.colors.inkSecondary,
      ),
    );
