import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

@widgetbook.UseCase(
  name: 'Progress',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedProgress(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Progress',
      child: Wrap(
        spacing: AppSpacing.space16,
        runSpacing: AppSpacing.space16,
        children: const [
          StateCell(
            label: 'Circular, indeterminate',
            child: CircularProgressIndicator(),
          ),
          StateCell(
            label: 'Linear, determinate',
            width: _cellWidth,
            child: LinearProgressIndicator(value: 0.6),
          ),
        ],
      ),
    ),
  ],
);
