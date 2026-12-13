import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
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
      child: Wrap(
        spacing: AppSpacing.space16,
        runSpacing: AppSpacing.space16,
        children: [
          StateCell(
            label: 'Enabled',
            child: _SelectableChip(label: context.t.settings.language.german),
          ),
          StateCell(
            label: 'With icon',
            child: _SelectableChip(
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

class _SelectableChip extends StatefulWidget {
  const _SelectableChip({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  State<_SelectableChip> createState() => _SelectableChipState();
}

class _SelectableChipState extends State<_SelectableChip> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    avatar: widget.icon == null ? null : Icon(widget.icon),
    label: Text(widget.label),
    selected: _selected,
    onSelected: (selected) => setState(() => _selected = selected),
  );
}
