import 'package:app/app/ui_kit/components/lists/placeholder_rows.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _rowCount = 6;

@widgetbook.UseCase(
  name: 'Animated',
  type: PlaceholderRows,
  path: '[Components]/Lists',
)
Widget animatedPlaceholderRows(BuildContext context) =>
    const SingleChildScrollView(
      padding: EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: PlaceholderRows(count: _rowCount),
    );

@widgetbook.UseCase(
  name: 'Static',
  type: PlaceholderRows,
  path: '[Components]/Lists',
)
Widget staticPlaceholderRows(BuildContext context) =>
    const SingleChildScrollView(
      padding: EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: PlaceholderRows(count: _rowCount, isAnimated: false),
    );
