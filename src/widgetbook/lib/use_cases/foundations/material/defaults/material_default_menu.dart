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
  name: 'Menu (Material default)',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget materialDefaultMenu(BuildContext context) {
  final strings = context.t.settings.theme;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Menu',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            StateCell(
              label: 'Material default, not themed yet',
              width: _cellWidth,
              child: Material(
                elevation: 3,
                borderRadius: const BorderRadius.all(Radius.circular(4)),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MenuItemButton(
                      onPressed: () {},
                      child: Text(strings.system),
                    ),
                    MenuItemButton(
                      onPressed: () {},
                      child: Text(strings.light),
                    ),
                    MenuItemButton(onPressed: () {}, child: Text(strings.dark)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
