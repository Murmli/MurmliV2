import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/ui_kit/components/inputs/field_label.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _demo(BuildContext context, {required String initialLabel}) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: Align(
    alignment: AlignmentDirectional.topCenter,
    child: FieldLabel(
      label: context.knobs.string(label: 'Label', initialValue: initialLabel),
      child: const TextField(),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: FieldLabel,
  path: '[Components]/Inputs',
)
Widget defaultFieldLabel(BuildContext context) =>
    _demo(context, initialLabel: context.t.shoppingList.editor.name);

@widgetbook.UseCase(
  name: 'Long label',
  type: FieldLabel,
  path: '[Components]/Inputs',
)
Widget longLabelFieldLabel(BuildContext context) => _demo(
  context,
  initialLabel: context.t.shoppingList.editor.invalidQuantity(max: maxQuantity),
);
