import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'States',
  type: CheckCircle,
  path: '[Components]/Tiles',
)
Widget statesCheckCircle(BuildContext context) => const SingleChildScrollView(
  padding: EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: [
      StateCell(label: 'Unchecked', child: CheckCircle(isChecked: false)),
      StateCell(label: 'Checked', child: CheckCircle(isChecked: true)),
      StateCell(label: 'Toggle by tap', child: _TogglingCheckCircle()),
    ],
  ),
);

class _TogglingCheckCircle extends StatefulWidget {
  const _TogglingCheckCircle();

  @override
  State<_TogglingCheckCircle> createState() => _TogglingCheckCircleState();
}

class _TogglingCheckCircleState extends State<_TogglingCheckCircle> {
  bool _isChecked = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _isChecked = !_isChecked),
    child: CheckCircle(isChecked: _isChecked),
  );
}
