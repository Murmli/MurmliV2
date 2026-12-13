import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

@widgetbook.UseCase(
  name: 'List tile',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedListTile(BuildContext context) {
  final title = Text(context.t.settings.crashReporting.send);
  final subtitle = Text(context.t.settings.crashReporting.description);
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'List tile',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            StateCell(
              label: 'Default',
              width: _cellWidth,
              child: _Tile(ListTile(title: title, onTap: () {})),
            ),
            StateCell(
              label: 'With subtitle',
              width: _cellWidth,
              child: _Tile(
                ListTile(title: title, subtitle: subtitle, onTap: () {}),
              ),
            ),
            StateCell(
              label: 'Selected (check from ListEntry)',
              width: _cellWidth,
              child: _Tile(
                ListTile(
                  title: title,
                  subtitle: subtitle,
                  trailing: Icon(
                    Symbols.check_rounded,
                    size: ListEntryVariant.standard.checkIconSize,
                    color: context.colors.primaryText,
                  ),
                  selected: true,
                  onTap: () {},
                ),
              ),
            ),
            StateCell(
              label: 'Disabled',
              width: _cellWidth,
              child: _Tile(
                ListTile(
                  title: title,
                  subtitle: subtitle,
                  enabled: false,
                  onTap: () {},
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.tile);

  final ListTile tile;

  @override
  Widget build(BuildContext context) =>
      Material(type: MaterialType.transparency, child: tile);
}
