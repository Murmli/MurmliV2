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
  name: 'Switch',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedSwitch(BuildContext context) {
  final label = context.t.settings.crashReporting.send;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Switch',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            StateCell(
              label: 'On',
              width: _cellWidth,
              child: _SwitchCell(label: label, initialValue: true),
            ),
            StateCell(
              label: 'Off',
              width: _cellWidth,
              child: _SwitchCell(label: label, initialValue: false),
            ),
            StateCell(
              label: 'On, disabled',
              width: _cellWidth,
              child: _SwitchCell(
                label: label,
                initialValue: true,
                enabled: false,
              ),
            ),
            StateCell(
              label: 'Off, disabled',
              width: _cellWidth,
              child: _SwitchCell(
                label: label,
                initialValue: false,
                enabled: false,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SwitchCell extends StatefulWidget {
  const _SwitchCell({
    required this.label,
    required this.initialValue,
    this.enabled = true,
  });

  final String label;
  final bool initialValue;
  final bool enabled;

  @override
  State<_SwitchCell> createState() => _SwitchCellState();
}

class _SwitchCellState extends State<_SwitchCell> {
  late bool _value = widget.initialValue;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: SwitchListTile(
      title: Text(widget.label),
      value: _value,
      onChanged: widget.enabled
          ? (value) => setState(() => _value = value)
          : null,
    ),
  );
}
