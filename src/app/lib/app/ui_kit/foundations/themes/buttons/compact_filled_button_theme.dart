import 'package:material_ui/material_ui.dart';

import '../../app_colors.dart';

const compactButtonMinimumSize = Size.fromHeight(48);

TextStyle compactButtonTextStyle(BuildContext context) =>
    TextTheme.of(context).bodyMedium!.copyWith(fontWeight: FontWeight.w700);

FilledButtonThemeData buildCompactFilledButtonTheme(
  BuildContext context, {
  bool isDestructive = false,
}) {
  final colors = context.colors;
  return FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: compactButtonMinimumSize,
      textStyle: compactButtonTextStyle(context),
      backgroundColor: isDestructive ? colors.categoryRed : null,
      foregroundColor: isDestructive ? colors.surface : null,
    ).merge(Theme.of(context).filledButtonTheme.style),
  );
}
