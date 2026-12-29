import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'States',
  type: CheckCircle,
  path: '[Components]/Tiles',
)
Widget statesCheckCircle(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      const StateCell(label: 'Unchecked', child: CheckCircle(isChecked: false)),
      const StateCell(label: 'Checked', child: CheckCircle(isChecked: true)),
      StateCell(
        label: 'Toggle by tap',
        child: ValueDemo<bool>(
          key: const ValueKey('statesCheckCircle'),
          initialValue: false,
          builder: (context, isChecked, onChanged) => GestureDetector(
            onTap: () => onChanged(!isChecked),
            child: CheckCircle(isChecked: isChecked),
          ),
        ),
      ),
    ],
  ),
);
