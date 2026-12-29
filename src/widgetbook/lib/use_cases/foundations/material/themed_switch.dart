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
        child: SpecimenWrap(
          children: [
            StateCell(
              label: 'On',
              width: stateCellWidth,
              child: _switchCell(label, initialValue: true),
            ),
            StateCell(
              label: 'Off',
              width: stateCellWidth,
              child: _switchCell(label, initialValue: false),
            ),
            StateCell(
              label: 'On, disabled',
              width: stateCellWidth,
              child: _switchCell(label, initialValue: true, enabled: false),
            ),
            StateCell(
              label: 'Off, disabled',
              width: stateCellWidth,
              child: _switchCell(label, initialValue: false, enabled: false),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _switchCell(
  String label, {
  required bool initialValue,
  bool enabled = true,
}) => ValueDemo<bool>(
  key: ValueKey('themedSwitch $initialValue $enabled'),
  initialValue: initialValue,
  builder: (context, value, onChanged) => Material(
    type: MaterialType.transparency,
    child: SwitchListTile(
      title: Text(label),
      value: value,
      onChanged: enabled ? onChanged : null,
    ),
  ),
);
