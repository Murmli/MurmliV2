import 'package:app/app/ui_kit/components/lists/switch_entry.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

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
      child: _SwitchEntryCell(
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
        width: _cellWidth,
        child: _SwitchEntryCell(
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
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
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

class _SwitchEntryCell extends StatefulWidget {
  const _SwitchEntryCell({
    required this.title,
    required this.subtitle,
    required this.initialValue,
    this.isEnabled = true,
  });

  final String title;
  final String subtitle;
  final bool initialValue;
  final bool isEnabled;

  @override
  State<_SwitchEntryCell> createState() => _SwitchEntryCellState();
}

class _SwitchEntryCellState extends State<_SwitchEntryCell> {
  late bool _value = widget.initialValue;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: SwitchEntry(
      icon: Symbols.bug_report_rounded,
      title: widget.title,
      subtitle: widget.subtitle,
      value: _value,
      onChanged: widget.isEnabled
          ? (value) => setState(() => _value = value)
          : null,
    ),
  );
}
