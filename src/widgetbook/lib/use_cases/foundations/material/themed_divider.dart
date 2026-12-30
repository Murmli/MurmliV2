import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Divider',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedDivider(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Divider',
      child: SpecimenWrap(
        children: [
          StateCell(
            label: 'Divider',
            width: stateCellWidth,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(title: Text(context.t.settings.language.german)),
                  const Divider(),
                  ListTile(title: Text(context.t.settings.language.english)),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  ],
);
