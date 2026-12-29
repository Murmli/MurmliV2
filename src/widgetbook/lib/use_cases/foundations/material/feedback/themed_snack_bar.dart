import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Snack bar',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedSnackBar(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Snack bar',
      child: SpecimenWrap(
        children: [
          StateCell(
            label: 'Default',
            width: stateCellWidth,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: SnackBar(
                animation: kAlwaysCompleteAnimation,
                content: Text(context.t.home.comingSoon),
              ),
            ),
          ),
        ],
      ),
    ),
  ],
);
