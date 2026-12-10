import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

@widgetbook.UseCase(
  name: 'App bar',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedAppBar(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'App bar',
      child: Wrap(
        spacing: AppSpacing.space16,
        runSpacing: AppSpacing.space16,
        children: [
          StateCell(
            label: 'Default',
            width: _cellWidth,
            child: AppBar(
              primary: false,
              title: Text(context.t.settings.title),
            ),
          ),
        ],
      ),
    ),
  ],
);
