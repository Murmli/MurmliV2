import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Chip',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedChip(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Chip',
      child: SpecimenWrap(
        children: [
          StateCell(
            label: 'Enabled',
            child: _selectableChip(
              key: const ValueKey('themedChipEnabled'),
              label: context.t.settings.language.german,
            ),
          ),
          StateCell(
            label: 'With icon',
            child: _selectableChip(
              key: const ValueKey('themedChipWithIcon'),
              label: context.t.settings.language.english,
              icon: Symbols.language_rounded,
            ),
          ),
          StateCell(
            label: 'Disabled',
            child: ChoiceChip(
              label: Text(context.t.settings.language.german),
              selected: false,
              onSelected: null,
            ),
          ),
        ],
      ),
    ),
  ],
);

Widget _selectableChip({
  required Key key,
  required String label,
  IconData? icon,
}) => ValueDemo<bool>(
  key: key,
  initialValue: false,
  builder: (context, isSelected, onChanged) => ChoiceChip(
    avatar: icon == null ? null : Icon(icon),
    label: Text(label),
    selected: isSelected,
    onSelected: onChanged,
  ),
);
