import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Progress',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedProgress(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Progress',
      child: SpecimenWrap(
        children: const [
          StateCell(
            label: 'Circular, indeterminate',
            child: CircularProgressIndicator(),
          ),
          StateCell(
            label: 'Linear, determinate',
            width: stateCellWidth,
            child: LinearProgressIndicator(value: 0.6),
          ),
        ],
      ),
    ),
  ],
);
