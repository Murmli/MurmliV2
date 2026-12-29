import 'package:app/app/ui_kit/components/lists/switch_entry.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SwitchEntry,
  path: '[Components]/Lists',
)
Widget defaultSwitchEntry(BuildContext context) {
  final translations = context.t.settings.crashReporting;
  return Center(
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: _switchEntryCell(
        key: const ValueKey('defaultSwitchEntry'),
        title: context.knobs.string(
          label: 'Title',
          initialValue: translations.send,
        ),
        subtitle: context.knobs.string(
          label: 'Subtitle',
          initialValue: translations.description,
        ),
        initialValue: true,
      ),
    ),
  );
}

@widgetbook.UseCase(
  name: 'States',
  type: SwitchEntry,
  path: '[Components]/Lists',
)
Widget statesSwitchEntry(BuildContext context) {
  final translations = context.t.settings.crashReporting;
  Widget cell(String label, {required bool isOn, bool isEnabled = true}) =>
      StateCell(
        label: label,
        width: stateCellWidth,
        child: _switchEntryCell(
          key: ValueKey('statesSwitchEntry $isOn $isEnabled'),
          title: translations.send,
          subtitle: translations.description,
          initialValue: isOn,
          isEnabled: isEnabled,
        ),
      );
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'SwitchEntry',
        child: SpecimenWrap(
          children: [
            cell('On', isOn: true),
            cell('Off', isOn: false),
            cell('On, disabled', isOn: true, isEnabled: false),
            cell('Off, disabled', isOn: false, isEnabled: false),
          ],
        ),
      ),
    ],
  );
}

Widget _switchEntryCell({
  required Key key,
  required String title,
  required String subtitle,
  required bool initialValue,
  bool isEnabled = true,
}) => ValueDemo<bool>(
  key: key,
  initialValue: initialValue,
  builder: (context, value, onChanged) => Material(
    type: MaterialType.transparency,
    child: SwitchEntry(
      icon: Symbols.bug_report_rounded,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: isEnabled ? onChanged : null,
    ),
  ),
);
